import AppKit
import SwiftUI

struct MainView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var controller: BrowserController
    @EnvironmentObject private var iconStore: IconStore
    @StateObject private var windowManager = WindowManager()
    @State private var showAddSite = false
    @State private var showVideoControls = false
    @State private var confirmSignOut = false
    @State private var columnVisibility: NavigationSplitViewVisibility = .all

    var body: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            SidebarView().navigationSplitViewColumnWidth(min: 205, ideal: 245, max: 310)
        } detail: {
            ZStack {
                if model.activeSiteID == nil && !model.isMiniPlayer { HomeView() }
                WebBrowserView(model: model, controller: controller)
                    .opacity(model.activeSiteID == nil ? 0 : 1)
                    .allowsHitTesting(model.activeSiteID != nil)
                    .accessibilityHidden(model.activeSiteID == nil)
                if model.isMiniPlayer { MiniPlayerOverlay(windowManager: windowManager) }
            }
            .background(Color.black)
        }
        .navigationSplitViewStyle(.balanced)
        .toolbar {
            if !model.isMiniPlayer {
                if model.activeSiteID != nil {
                    ToolbarItemGroup(placement: .navigation) {
                        Button { controller.back() } label: { Image(systemName: "chevron.left") }
                            .disabled(!controller.canGoBack).help("Back")
                            .keyboardShortcut("[", modifiers: [.command])
                        Button { controller.forward() } label: { Image(systemName: "chevron.right") }
                            .disabled(!controller.canGoForward).help("Forward")
                            .keyboardShortcut("]", modifiers: [.command])
                        Button {
                            if controller.isLoading { controller.stop() } else { controller.reload() }
                        } label: { Image(systemName: controller.isLoading ? "xmark" : "arrow.clockwise") }
                            .help(controller.isLoading ? "Stop" : "Reload")
                            .keyboardShortcut("r", modifiers: [.command])
                        Button {
                            if let service = model.activeService { model.openSite(service) }
                        } label: { Image(systemName: "house") }.help("Site Home")
                    }
                    ToolbarItem(placement: .principal) {
                        HStack(spacing: 7) {
                            Image(systemName: "lock.fill").font(.caption2).foregroundStyle(.secondary)
                            TextField("Search or enter website address", text: $model.addressDraft)
                                .textFieldStyle(.plain).frame(minWidth: 210, idealWidth: 360, maxWidth: 520)
                                .onSubmit { model.navigateFromAddressBar() }
                                .accessibilityLabel("Website address or search")
                        }
                        .padding(.horizontal, 12).padding(.vertical, 7)
                        .background(.quaternary, in: Capsule())
                    }
                    ToolbarItemGroup(placement: .primaryAction) {
                        Button { showVideoControls.toggle() } label: { Image(systemName: "slider.horizontal.3") }
                            .help("Video Controls")
                            .popover(isPresented: $showVideoControls, arrowEdge: .bottom) {
                                VideoControlsView().environmentObject(model).environmentObject(controller)
                            }
                        Button {
                            guard let service = model.activeService else { return }
                            let enabled = !service.alwaysOnTop
                            model.setAlwaysOnTop(enabled, for: service.id)
                            windowManager.setAlwaysOnTop(enabled)
                        } label: {
                            Image(systemName: model.activeService?.alwaysOnTop == true ? "pin.fill" : "pin")
                        }.help("Always on Top").keyboardShortcut("t", modifiers: [.command])
                        Button { pictureInPicture() } label: { Image(systemName: "pip") }
                            .help("Picture in Picture").keyboardShortcut("p", modifiers: [.command])
                            .disabled(!controller.hasVideo)
                        Button { enterMiniPlayer() } label: { Image(systemName: "rectangle.inset.filled") }
                            .help("Mini Player").keyboardShortcut("m", modifiers: [.command])
                            .disabled(!controller.hasVideo)
                    }
                    ToolbarItem { siteMoreMenu }
                } else {
                    ToolbarItem(placement: .principal) { Text("Home").font(.headline) }
                    ToolbarItem {
                        Button { showAddSite = true } label: { Label("Add Site", systemImage: "plus") }
                            .help("Add Site")
                    }
                    ToolbarItem { homeMoreMenu }
                }
            }
        }
        .toolbar(model.isMiniPlayer ? .hidden : .visible, for: .windowToolbar)
        .background {
            WindowAccessor { window in
                windowManager.attach(window, model: model)
                if let service = model.activeService { windowManager.setAlwaysOnTop(service.alwaysOnTop) }
            }
            .frame(width: 0, height: 0)
        }
        .onChange(of: model.activeSiteID) { oldValue, newValue in
            if oldValue == nil, let newValue,
               let service = model.services.first(where: { $0.id == newValue }) {
                windowManager.setWindowTitle(service.name)
                windowManager.restoreFrame(service.windowFrame)
                windowManager.setAlwaysOnTop(service.alwaysOnTop)
            } else if newValue == nil {
                windowManager.setWindowTitle("Caldera")
                windowManager.setAlwaysOnTop(false)
                windowManager.restoreFrame(model.homeWindowFrame)
            } else if let service = model.activeService {
                windowManager.setWindowTitle(service.name)
                windowManager.setAlwaysOnTop(service.alwaysOnTop)
            }
        }
        .onChange(of: model.isMiniPlayer) { _, enabled in columnVisibility = enabled ? .detailOnly : .all }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
            windowManager.saveCurrentFrame(); model.save()
        }
        .onReceive(NotificationCenter.default.publisher(for: .calderaAddSite)) { _ in showAddSite = true }
        .onReceive(NotificationCenter.default.publisher(for: .calderaEnterMiniPlayer)) { _ in enterMiniPlayer() }
        .sheet(isPresented: $showAddSite) { AddEditSiteView { model.add($0) } }
        .confirmationDialog("Sign Out of All Sites?", isPresented: $confirmSignOut, titleVisibility: .visible) {
            Button("Sign Out of All Sites", role: .destructive) {
                controller.clearWebsiteData { model.clearResumeLinks(); model.openHome() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This removes saved website data and sign-ins from Caldera on this Mac. Your site tiles and preferences will remain.")
        }
        .preferredColorScheme(.dark)
    }

    private var homeMoreMenu: some View {
        Menu {
            Button("Restore Default Tiles", systemImage: "arrow.counterclockwise") { model.restoreDefaultTiles() }
            Button("Refresh Logos", systemImage: "arrow.clockwise") { Task { await iconStore.refresh(model.services) } }
            Divider()
            Button("Sign Out of All Sites", systemImage: "rectangle.portrait.and.arrow.right", role: .destructive) {
                confirmSignOut = true
            }
        } label: { Image(systemName: "ellipsis.circle") }.help("More")
    }

    private var siteMoreMenu: some View {
        Menu {
            Button("Copy Page Address", systemImage: "doc.on.doc") { controller.copyPageAddress() }
                .keyboardShortcut("c", modifiers: [.shift, .command])
            Divider()
            Button("Open in Default Browser", systemImage: "safari") { controller.externalURL(.system) }
                .keyboardShortcut("o", modifiers: [.shift, .command])
            Button("Open in Safari") { controller.externalURL(.safari) }
            if NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.google.Chrome") != nil {
                Button("Open in Chrome") { controller.externalURL(.chrome) }
            }
            Divider()
            Button("Refresh Logos") { Task { await iconStore.refresh(model.services) } }
            Button("Sign Out of All Sites", role: .destructive) { confirmSignOut = true }
        } label: { Image(systemName: "ellipsis.circle") }.help("More")
    }

    private func pictureInPicture() {
        guard controller.hasVideo else { return }
        controller.requestPictureInPicture { success in if !success { enterMiniPlayer() } }
    }

    private func enterMiniPlayer() {
        guard model.activeSiteID != nil, controller.hasVideo else { return }
        windowManager.enterMiniPlayer(model: model, controller: controller)
    }
}

struct SidebarView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var iconStore: IconStore
    @State private var query = ""
    @State private var showAddSite = false
    @State private var editingService: StreamingService?
    @State private var removingService: StreamingService?

    private var matches: [StreamingService] { model.filteredServices(query) }

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Text("CALDERA").font(.system(size: 12, weight: .bold, design: .rounded))
                    .tracking(1.6).foregroundStyle(.secondary)
                Spacer()
            }.padding(.horizontal, 14).padding(.top, 18)
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Search", text: $query).textFieldStyle(.plain).accessibilityLabel("Search sites")
            }
            .padding(9).background(.quaternary, in: RoundedRectangle(cornerRadius: 9)).padding(.horizontal, 10)

            ScrollView {
                VStack(alignment: .leading, spacing: 17) {
                    Button { model.openHome() } label: {
                        SidebarLine(icon: "house.fill", title: "Home", selected: model.activeSiteID == nil)
                    }.buttonStyle(.plain).padding(.horizontal, 8)

                    let visibleFavorites = model.favoriteServices.filter { favorite in
                        matches.contains(where: { $0.id == favorite.id })
                    }
                    if !visibleFavorites.isEmpty {
                        sidebarSection("FAVORITES")
                        ForEach(visibleFavorites) { service in siteButton(service) }
                    }

                    sidebarSection("SITES")
                    ForEach(matches) { service in siteButton(service) }
                    Button { showAddSite = true } label: {
                        SidebarLine(icon: "plus.circle", title: "Add Site", selected: false, secondary: true)
                    }.buttonStyle(.plain).padding(.horizontal, 8)

                    if query.isEmpty && !model.continueWatching.isEmpty {
                        sidebarSection("CONTINUE WATCHING")
                        ForEach(model.continueWatching) { service in
                            Button { model.openSite(service, resume: true) } label: {
                                HStack(spacing: 9) {
                                    IconBadge(service: service, size: 27)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(service.lastPageTitle ?? service.name).lineLimit(1)
                                        Text(service.name).font(.caption2).foregroundStyle(.secondary)
                                    }
                                    Spacer(minLength: 0)
                                }
                                .padding(.horizontal, 9).padding(.vertical, 5).contentShape(Rectangle())
                            }
                            .buttonStyle(.plain).help("Resume \(service.lastPageTitle ?? service.name)")
                        }
                    }
                }
                .padding(.vertical, 5)
            }
        }
        .background(.ultraThinMaterial)
        .sheet(isPresented: $showAddSite) { AddEditSiteView { model.add($0) } }
        .sheet(item: $editingService) { service in AddEditSiteView(existing: service) { model.update($0) } }
        .confirmationDialog("Remove \(removingService?.name ?? "site")?", isPresented: Binding(
            get: { removingService != nil }, set: { if !$0 { removingService = nil } }
        ), titleVisibility: .visible) {
            Button("Remove Site", role: .destructive) {
                if let service = removingService { model.remove(service) }
                removingService = nil
            }
            Button("Cancel", role: .cancel) { removingService = nil }
        } message: {
            Text("The tile will be removed. Your saved logins and website data stay on this Mac.")
        }
        .preferredColorScheme(.dark)
    }

    private func sidebarSection(_ title: String) -> some View {
        Text(title).font(.system(size: 10, weight: .bold)).tracking(1.1)
            .foregroundStyle(.tertiary).padding(.horizontal, 15).padding(.bottom, 1)
    }

    private func siteButton(_ service: StreamingService) -> some View {
        Button { model.openSite(service) } label: {
            HStack(spacing: 9) {
                IconBadge(service: service, size: 27)
                Text(service.name).lineLimit(1)
                    .font(.system(size: 13, weight: model.activeSiteID == service.id ? .semibold : .regular))
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 9).padding(.vertical, 5)
            .background(model.activeSiteID == service.id ? Color.accentColor.opacity(0.2) : .clear,
                        in: RoundedRectangle(cornerRadius: 7))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).padding(.horizontal, 8)
        .contextMenu {
            Button("Open") { model.openSite(service) }
            Button("Resume Last Watched") { model.openSite(service, resume: true) }.disabled(service.lastURL == nil)
            Divider()
            Button(service.isFavorite ? "Remove Favorite" : "Add Favorite") { model.toggleFavorite(service) }
            Button("Move Up") { model.move(service, by: -1) }
            Button("Move Down") { model.move(service, by: 1) }
            Divider()
            Button("Edit") { editingService = service }
            Button("Remove", role: .destructive) { removingService = service }
        }
        .task(id: service.iconCacheKey) { await iconStore.ensureIcon(for: service) }
    }
}

private struct SidebarLine: View {
    let icon: String
    let title: String
    let selected: Bool
    var secondary = false

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: icon).frame(width: 27).foregroundStyle(secondary ? .secondary : .primary)
            Text(title)
            Spacer(minLength: 0)
        }
        .font(.system(size: 13, weight: selected ? .semibold : .regular))
        .padding(.horizontal, 9).padding(.vertical, 7)
        .background(selected ? Color.accentColor.opacity(0.2) : .clear, in: RoundedRectangle(cornerRadius: 7))
        .contentShape(Rectangle())
    }
}

struct IconBadge: View {
    @EnvironmentObject private var iconStore: IconStore
    let service: StreamingService
    var size: CGFloat = 36

    var body: some View {
        Group {
            if service.usesSiteLogo, let image = iconStore.image(for: service) {
                Image(nsImage: image).resizable().scaledToFit()
                    .padding(iconStore.needsPlate(service) ? 5 : 2)
                    .background(iconStore.needsPlate(service) ? Color.white : .clear,
                                in: RoundedRectangle(cornerRadius: size * 0.24))
            } else if service.backupSymbol == "twitch" {
                Text("T").font(.system(size: size * 0.55, weight: .black))
                    .foregroundStyle(Color(hex: service.accentHex).contrastingForeground)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(hex: service.accentHex), in: RoundedRectangle(cornerRadius: size * 0.24))
            } else {
                Image(systemName: service.backupSymbol).font(.system(size: size * 0.48, weight: .semibold))
                    .foregroundStyle(Color(hex: service.accentHex).contrastingForeground)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(hex: service.accentHex), in: RoundedRectangle(cornerRadius: size * 0.24))
            }
        }
        .frame(width: size, height: size).clipShape(RoundedRectangle(cornerRadius: size * 0.24))
        .accessibilityLabel("\(service.name) logo")
        .task(id: service.iconCacheKey) {
            if service.primaryDomain != "example.com" { await iconStore.ensureIcon(for: service) }
        }
    }
}

struct HomeView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var iconStore: IconStore
    private let columns = [GridItem(.adaptive(minimum: 190, maximum: 250), spacing: 18)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 30) {
                Text("Home").font(.system(size: 34, weight: .bold, design: .rounded)).padding(.top, 24)
                if model.services.isEmpty {
                    ContentUnavailableView {
                        Label("Your streaming library is empty", systemImage: "play.tv")
                    } description: {
                        Text("Add your favorite streaming sites to keep them all in one place.")
                    } actions: {
                        Button("Add Site") { NotificationCenter.default.post(name: .calderaAddSite, object: nil) }
                            .buttonStyle(.borderedProminent)
                        Button("Restore Default Tiles") { model.restoreDefaultTiles() }
                    }
                    .frame(maxWidth: .infinity, minHeight: 300)
                } else {
                    if !model.continueWatching.isEmpty {
                        tileSection("Continue Watching", services: model.continueWatching, resume: true)
                    }
                    if !model.favoriteServices.isEmpty {
                        tileSection("Favorites", services: model.favoriteServices)
                    }
                    tileSection("All Sites", services: model.services)
                }
            }
            .padding(.horizontal, 30).padding(.bottom, 34)
            .frame(maxWidth: 1200, alignment: .leading).frame(maxWidth: .infinity)
        }
        .background(Color.black)
    }

    private func tileSection(_ title: String, services: [StreamingService], resume: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title).font(.title2.weight(.semibold))
            LazyVGrid(columns: columns, alignment: .leading, spacing: 22) {
                ForEach(services) { service in
                    SiteTileView(service: service, resume: resume)
                        .task(id: service.iconCacheKey) { await iconStore.ensureIcon(for: service) }
                }
            }
        }
    }
}

struct SiteTileView: View {
    @EnvironmentObject private var model: AppModel
    let service: StreamingService
    var resume = false
    @State private var hovering = false
    @FocusState private var focused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var accent: Color { Color(hex: service.accentHex) }

    var body: some View {
        Button { model.openSite(service, resume: resume) } label: {
            VStack(alignment: .leading, spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 13).fill(
                        LinearGradient(colors: [accent, accent.opacity(0.65)], startPoint: .topLeading, endPoint: .bottomTrailing)
                    )
                    RoundedRectangle(cornerRadius: 13).stroke(.white.opacity(0.12), lineWidth: 1)
                    IconBadge(service: service, size: 66).shadow(color: .black.opacity(0.22), radius: 12, y: 5)
                    if resume {
                        Image(systemName: "play.fill").font(.system(size: 13, weight: .bold))
                            .foregroundStyle(.white).padding(9).background(.black.opacity(0.55), in: Circle())
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing).padding(10)
                    }
                }
                .aspectRatio(16 / 9, contentMode: .fit)
                .overlay(RoundedRectangle(cornerRadius: 13).stroke(focused ? Color.accentColor : .clear, lineWidth: 3))
                Text(resume ? (service.lastPageTitle ?? service.name) : service.name)
                    .font(.system(size: 14, weight: .semibold)).foregroundStyle(.primary).lineLimit(1)
                if resume {
                    Text("\(service.name) · \(service.lastWatchedAt?.formatted(.relative(presentation: .named)) ?? "Recently")")
                        .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                } else {
                    Text(service.primaryDomain).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).focusable().focused($focused).onHover { hovering = $0 }
        .scaleEffect(!reduceMotion && (hovering || focused) ? 1.035 : 1)
        .shadow(color: .black.opacity(hovering ? 0.35 : 0.12), radius: hovering ? 16 : 4, y: hovering ? 8 : 2)
        .animation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.72), value: hovering || focused)
        .draggable(service.id.uuidString)
        .dropDestination(for: String.self) { items, _ in
            guard let raw = items.first, let id = UUID(uuidString: raw),
                  let source = model.services.first(where: { $0.id == id }) else { return false }
            var updated = source
            updated.isFavorite = service.isFavorite
            model.update(updated)
            model.move(source, to: service)
            return true
        }
        .accessibilityLabel("\(service.name), \(service.primaryDomain)\(resume ? ", continue watching" : "")")
    }
}

struct MiniPlayerOverlay: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var controller: BrowserController
    let windowManager: WindowManager
    @State private var controlsVisible = true
    @State private var hideTask: Task<Void, Never>?

    var body: some View {
        VStack {
            Spacer()
            if controlsVisible {
                HStack(spacing: 18) {
                    Button { controller.togglePlayback() } label: {
                        Image(systemName: controller.isVideoPlaying ? "pause.fill" : "play.fill")
                    }.help("Play or Pause")
                    Button { windowManager.restore(model: model, controller: controller) } label: {
                        Image(systemName: "arrow.up.left.and.arrow.down.right")
                    }.help("Restore Window")
                    Button {
                        windowManager.restore(model: model, controller: controller)
                        model.openHome()
                    } label: { Image(systemName: "house.fill") }.help("Home")
                }
                .buttonStyle(.plain).font(.system(size: 14, weight: .semibold))
                .padding(.horizontal, 18).padding(.vertical, 11)
                .background {
                    if #available(macOS 26.0, *) {
                        Capsule().fill(.clear).glassEffect(.regular, in: Capsule())
                    } else {
                        Capsule().fill(.regularMaterial)
                    }
                }
                .overlay(Capsule().stroke(.white.opacity(0.15), lineWidth: 1))
                .padding(.bottom, 12).transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onContinuousHover { phase in
            switch phase {
            case .active(_): revealControls()
            case .ended: scheduleHide()
            }
        }
        .onAppear { scheduleHide() }
        .onDisappear { hideTask?.cancel() }
    }

    private func revealControls() {
        hideTask?.cancel()
        withAnimation(.easeInOut(duration: 0.15)) { controlsVisible = true }
        scheduleHide()
    }

    private func scheduleHide() {
        hideTask?.cancel()
        hideTask = Task {
            try? await Task.sleep(for: .seconds(2.5))
            if !Task.isCancelled && controller.isVideoPlaying {
                withAnimation(.easeInOut(duration: 0.25)) { controlsVisible = false }
            }
        }
    }
}

extension Notification.Name {
    static let calderaAddSite = Notification.Name("CalderaAddSite")
    static let calderaEnterMiniPlayer = Notification.Name("CalderaEnterMiniPlayer")
}
