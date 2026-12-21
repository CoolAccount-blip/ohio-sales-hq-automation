import AppKit
import Combine
import CryptoKit
import Foundation

/// Finds each site's own icon, caches it locally, and never contacts a third-party icon service.
@MainActor
final class IconStore: ObservableObject {
    @Published private(set) var images: [String: NSImage] = [:]
    @Published private(set) var platedKeys: Set<String> = []

    private struct Candidate {
        let url: URL
        let rank: Int
        let size: Int
    }

    private static let userAgent =
        "Mozilla/5.0 (Macintosh; Intel Mac OS X) AppleWebKit/605.1.15 Version/18.0 Safari/605.1.15"
    private static let minimumPixels = 64
    private static let linkTag = try! NSRegularExpression(pattern: #"(?is)<link\b[^>]*>"#)
    private static let attribute = try! NSRegularExpression(
        pattern: #"(?i)([a-zA-Z][a-zA-Z0-9_:-]*)\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s>]+))"#)

    private let folder: URL
    private let session: URLSession
    private var inFlight = Set<String>()
    private var failed = Set<String>()

    init(folder: URL? = nil) {
        self.folder = folder ?? CalderaPersistence.directory.appendingPathComponent("Logos", isDirectory: true)
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 10
        configuration.timeoutIntervalForResource = 20
        configuration.httpAdditionalHeaders = [
            "User-Agent": Self.userAgent,
            "Accept-Language": "en-US,en;q=0.9"
        ]
        session = URLSession(configuration: configuration)
    }

    func image(for service: StreamingService) -> NSImage? {
        guard service.usesSiteLogo, let key = service.iconCacheKey else { return nil }
        return images[key]
    }

    func needsPlate(_ service: StreamingService) -> Bool {
        guard let key = service.iconCacheKey else { return false }
        return platedKeys.contains(key)
    }

    func ensureIcon(for service: StreamingService) async {
        guard service.usesSiteLogo, let key = service.iconCacheKey,
              let pageURL = service.homepageURL,
              images[key] == nil, !inFlight.contains(key), !failed.contains(key) else { return }

        if let cached = NSImage(contentsOf: cacheURL(for: key)),
           Self.largestPixelEdge(of: cached) >= Self.minimumPixels {
            adopt(cached, key: key)
            return
        }

        inFlight.insert(key)
        defer { inFlight.remove(key) }
        guard let image = await fetchIcon(for: pageURL), !Task.isCancelled else {
            failed.insert(key)
            return
        }
        if let data = Self.pngData(from: image) {
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try? data.write(to: cacheURL(for: key), options: .atomic)
        }
        adopt(image, key: key)
    }

    func refresh(_ services: [StreamingService]) async {
        for service in services {
            guard let key = service.iconCacheKey else { continue }
            images[key] = nil
            platedKeys.remove(key)
            failed.remove(key)
            try? FileManager.default.removeItem(at: cacheURL(for: key))
        }
        for service in services { await ensureIcon(for: service) }
    }

    private func adopt(_ image: NSImage, key: String) {
        if Self.hasTransparentCorners(image) { platedKeys.insert(key) }
        else { platedKeys.remove(key) }
        images[key] = image
    }

    private func cacheURL(for key: String) -> URL {
        let digest = SHA256.hash(data: Data(key.utf8)).map { String(format: "%02x", $0) }.joined()
        return folder.appendingPathComponent(digest + ".png")
    }

    private func fetchIcon(for pageURL: URL) async -> NSImage? {
        var base = pageURL
        var candidates: [Candidate] = []
        if let page = await fetchPage(pageURL) {
            base = page.finalURL
            candidates = Self.iconLinks(in: page.html, base: base)
        }

        let names = ["apple-touch-icon.png", "apple-touch-icon-precomposed.png", "favicon.ico"]
        if let origin = URL(string: "/", relativeTo: base)?.absoluteURL {
            for (index, name) in names.enumerated() {
                if let url = URL(string: name, relativeTo: origin)?.absoluteURL {
                    candidates.append(Candidate(url: url, rank: 2 + index, size: 0))
                }
            }
        }

        let ordered = candidates.sorted { ($0.rank, -$0.size) < ($1.rank, -$1.size) }
        var tried = Set<URL>()
        for candidate in ordered.prefix(10) {
            guard tried.insert(candidate.url).inserted, !Task.isCancelled else { continue }
            if let image = await download(candidate.url) { return image }
        }
        return nil
    }

    private func fetchPage(_ url: URL) async -> (html: String, finalURL: URL)? {
        do {
            let (data, response) = try await session.data(from: url)
            if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) { return nil }
            return (String(decoding: data.prefix(600_000), as: UTF8.self), response.url ?? url)
        } catch { return nil }
    }

    private func download(_ url: URL) async -> NSImage? {
        guard let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme) else { return nil }
        do {
            let (data, response) = try await session.data(from: url)
            if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) { return nil }
            guard !data.isEmpty, data.count <= 3_000_000,
                  let image = NSImage(data: data),
                  Self.largestPixelEdge(of: image) >= Self.minimumPixels else { return nil }
            return image
        } catch { return nil }
    }

    private static func iconLinks(in html: String, base: URL) -> [Candidate] {
        let text = html as NSString
        var result: [Candidate] = []
        for match in linkTag.matches(in: html, range: NSRange(location: 0, length: text.length)) {
            let tag = text.substring(with: match.range)
            let values = attributes(in: tag)
            guard let rel = values["rel"]?.lowercased(), rel.contains("icon"), !rel.contains("mask"),
                  let raw = values["href"], !raw.isEmpty,
                  let url = URL(string: raw.replacingOccurrences(of: "&amp;", with: "&"), relativeTo: base)?.absoluteURL else {
                continue
            }
            let type = values["type"]?.lowercased() ?? ""
            if type.contains("svg") || url.pathExtension.lowercased() == "svg" { continue }
            let sizeText = values["sizes"] ?? ""
            let size = Int(sizeText.split(whereSeparator: { $0 == "x" || $0 == "X" || $0 == " " }).first ?? "") ?? 0
            result.append(Candidate(url: url, rank: rel.contains("apple-touch-icon") ? 0 : 1, size: size))
        }
        return result
    }

    private static func attributes(in tag: String) -> [String: String] {
        let text = tag as NSString
        var result: [String: String] = [:]
        for match in attribute.matches(in: tag, range: NSRange(location: 0, length: text.length)) {
            let name = text.substring(with: match.range(at: 1)).lowercased()
            for index in 2...4 where match.range(at: index).location != NSNotFound {
                result[name] = text.substring(with: match.range(at: index))
                break
            }
        }
        return result
    }

    private static func largestPixelEdge(of image: NSImage) -> Int {
        image.representations.map { max($0.pixelsWide, $0.pixelsHigh) }.max() ?? 0
    }

    private static func largestBitmap(of image: NSImage) -> NSBitmapImageRep? {
        image.representations.compactMap { $0 as? NSBitmapImageRep }
            .max { $0.pixelsWide < $1.pixelsWide }
    }

    private static func pngData(from image: NSImage) -> Data? {
        if let best = largestBitmap(of: image),
           let data = best.representation(using: .png, properties: [:]) { return data }
        guard let tiff = image.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff) else { return nil }
        return rep.representation(using: .png, properties: [:])
    }

    private static func hasTransparentCorners(_ image: NSImage) -> Bool {
        guard let rep = largestBitmap(of: image) else { return false }
        let width = rep.pixelsWide, height = rep.pixelsHigh
        guard width > 1, height > 1 else { return false }
        let corners = [(0, 0), (width - 1, 0), (0, height - 1), (width - 1, height - 1)]
        return corners.contains {
            (rep.colorAt(x: $0.0, y: $0.1)?.alphaComponent ?? 1) < 0.9
        }
    }
}
