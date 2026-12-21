import Foundation
import SwiftUI

struct BrowserRequest: Identifiable {
    let id = UUID()
    let url: URL
}

@MainActor
final class AppModel: ObservableObject {
    @Published private(set) var services: [StreamingService]
    @Published var activeSiteID: UUID?
    @Published var navigationRequest: BrowserRequest?
    @Published var addressDraft = ""
    @Published var currentPageTitle = "Home"
    @Published var currentPageURL: URL?
    @Published var isMiniPlayer = false
    @Published var isShowingDRMNotice = false
    @Published var homeWindowFrame: WindowFrame?
    @Published var miniWindowFrame: WindowFrame?

    private var snapshotVersion = 1

    init() {
        let snapshot = CalderaPersistence.load()
        services = snapshot.services
        homeWindowFrame = snapshot.homeWindowFrame
        miniWindowFrame = snapshot.miniWindowFrame
    }

    var activeService: StreamingService? {
        guard let id = activeSiteID else { return nil }
        return services.first { $0.id == id }
    }
    var favoriteServices: [StreamingService] { services.filter(\.isFavorite) }

    var continueWatching: [StreamingService] {
        Array(services.filter { $0.lastURL != nil && $0.lastWatchedAt != nil }
            .sorted { ($0.lastWatchedAt ?? .distantPast) > ($1.lastWatchedAt ?? .distantPast) }
            .prefix(5))
    }

    func filteredServices(_ query: String) -> [StreamingService] {
        guard !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return services }
        let q = query.lowercased()
        return services.filter { $0.name.lowercased().contains(q) || $0.domains.contains { $0.contains(q) } }
    }

    func openHome() {
        activeSiteID = nil; currentPageTitle = "Home"; currentPageURL = nil; isMiniPlayer = false
    }

    func openSite(_ service: StreamingService, resume: Bool = false) {
        activeSiteID = service.id; isMiniPlayer = false; isShowingDRMNotice = false
        let url = resume ? (service.lastURL.flatMap { URL(string: $0) } ?? service.homepageURL) : service.homepageURL
        guard let target = url else { return }
        addressDraft = target.host ?? target.absoluteString
        currentPageTitle = resume ? (service.lastPageTitle ?? service.name) : service.name
        navigationRequest = BrowserRequest(url: target)
    }

    func navigate(to url: URL) {
        guard activeSiteID != nil else { return }
        addressDraft = url.host ?? url.absoluteString
        isShowingDRMNotice = false
        navigationRequest = BrowserRequest(url: url)
    }

    func navigateFromAddressBar() {
        guard let url = SiteAddress.destination(for: addressDraft) else { return }
        navigate(to: url)
    }

    func add(_ service: StreamingService) { services.append(service); persist() }

    func update(_ service: StreamingService) {
        guard let index = services.firstIndex(where: { $0.id == service.id }) else { return }
        var updated = service
        if services[index].domains.first != updated.domains.first {
            updated.lastURL = nil; updated.lastPageTitle = nil; updated.lastWatchedAt = nil
        }
        services[index] = updated
        persist()
    }

    func remove(_ service: StreamingService) {
        services.removeAll { $0.id == service.id }
        if activeSiteID == service.id { openHome() }
        persist()
    }

    func toggleFavorite(_ service: StreamingService) {
        guard let index = services.firstIndex(where: { $0.id == service.id }) else { return }
        services[index].isFavorite.toggle()
        persist()
    }

    func move(_ service: StreamingService, by offset: Int) {
        guard let index = services.firstIndex(where: { $0.id == service.id }) else { return }
        let destination = index + offset
        guard services.indices.contains(destination) else { return }
        services.swapAt(index, destination)
        persist()
    }

    func move(_ source: StreamingService, to target: StreamingService) {
        guard let from = services.firstIndex(where: { $0.id == source.id }),
              let to = services.firstIndex(where: { $0.id == target.id }), from != to else { return }
        let item = services.remove(at: from)
        services.insert(item, at: min(to, services.count))
        persist()
    }

    func updateVideoSettings(for id: UUID, _ settings: VideoSettings) {
        guard let index = services.firstIndex(where: { $0.id == id }) else { return }
        services[index].videoSettings = settings
        persist()
    }

    func setAlwaysOnTop(_ enabled: Bool, for id: UUID) {
        guard let index = services.firstIndex(where: { $0.id == id }) else { return }
        services[index].alwaysOnTop = enabled
        persist()
    }

    func setWindowFrame(_ frame: WindowFrame, for id: UUID?) {
        if let id, let index = services.firstIndex(where: { $0.id == id }) { services[index].windowFrame = frame }
        else { homeWindowFrame = frame }
        persist()
    }

    func setMiniWindowFrame(_ frame: WindowFrame) {
        miniWindowFrame = frame
        if let id = activeSiteID, let index = services.firstIndex(where: { $0.id == id }) {
            services[index].miniFrame = frame
        }
        persist()
    }

    func navigationCommitted(siteID: UUID, url: URL, title: String?) {
        guard activeSiteID == siteID else { return }
        currentPageURL = url
        currentPageTitle = (title?.isEmpty == false ? title! : (url.host ?? "Website"))
        addressDraft = url.host ?? url.absoluteString
        isShowingDRMNotice = false
        guard let index = services.firstIndex(where: { $0.id == siteID }),
              isRealContentPage(url, for: services[index]) else { return }
        guard services[index].lastURL != url.absoluteString ||
              services[index].lastPageTitle != currentPageTitle else { return }
        services[index].lastURL = url.absoluteString
        services[index].lastPageTitle = currentPageTitle
        services[index].lastWatchedAt = Date()
        persist()
    }

    func showDRMNotice() { isShowingDRMNotice = true }
    func dismissDRMNotice() { isShowingDRMNotice = false }

    func clearResumeLinks() {
        for index in services.indices {
            services[index].lastURL = nil; services[index].lastPageTitle = nil; services[index].lastWatchedAt = nil
        }
        persist()
    }

    func restoreDefaultTiles() {
        let defaults = CalderaPersistence.defaults()
        var existingByDomain: [String: StreamingService] = [:]
        for service in services { existingByDomain[service.primaryDomain] = service }
        var restored: [StreamingService] = []
        for preset in defaults {
            if var existing = existingByDomain[preset.primaryDomain] {
                existing.isFavorite = preset.isFavorite
                restored.append(existing)
            } else { restored.append(preset) }
        }
        services = restored + services.filter { service in
            !defaults.contains { $0.domains.contains(service.primaryDomain) }
        }
        persist()
    }

    func save() { persist() }

    private func isRealContentPage(_ url: URL, for service: StreamingService) -> Bool {
        guard let host = url.host?.lowercased(),
              service.domains.contains(where: { host == $0 || host.hasSuffix("." + $0) }) else { return false }
        let path = url.path.lowercased()
        let ignored = ["/", "/browse", "/search", "/login", "/signin", "/sign-in",
                       "/account", "/home", "/genre", "/profiles"]
        if ignored.contains(path) { return false }
        if ["search", "browse", "login", "signin", "sign-in", "account", "genre"].contains(where: { path.contains($0) }) {
            return false
        }
        let query = (url.query ?? "").lowercased()
        return !query.contains("search=") && !query.contains("q=")
    }

    private func persist() {
        CalderaPersistence.save(AppSnapshot(version: snapshotVersion, services: services,
                                             homeWindowFrame: homeWindowFrame, miniWindowFrame: miniWindowFrame))
    }
}
