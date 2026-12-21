import AppKit
import Foundation
import SwiftUI

enum VideoAspect: String, CaseIterable, Codable, Identifiable {
    case fit = "Fit"
    case fill = "Fill"
    case widescreen = "16:9"
    case ultrawide = "21:9"
    var id: String { rawValue }
}

struct VideoSettings: Codable, Equatable {
    var playbackRate: Double = 1
    var brightness: Double = 100
    var contrast: Double = 100
    var saturation: Double = 100
    var aspect: VideoAspect = .fit
    var zoom: Double = 100

    static let defaults = VideoSettings()
    mutating func reset() { self = .defaults }

    private enum CodingKeys: String, CodingKey { case playbackRate, brightness, contrast, saturation, aspect, zoom }

    init(playbackRate: Double = 1, brightness: Double = 100, contrast: Double = 100,
         saturation: Double = 100, aspect: VideoAspect = .fit, zoom: Double = 100) {
        self.playbackRate = playbackRate
        self.brightness = brightness
        self.contrast = contrast
        self.saturation = saturation
        self.aspect = aspect
        self.zoom = zoom
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        playbackRate = try c.decodeIfPresent(Double.self, forKey: .playbackRate) ?? 1
        brightness = try c.decodeIfPresent(Double.self, forKey: .brightness) ?? 100
        contrast = try c.decodeIfPresent(Double.self, forKey: .contrast) ?? 100
        saturation = try c.decodeIfPresent(Double.self, forKey: .saturation) ?? 100
        aspect = try c.decodeIfPresent(VideoAspect.self, forKey: .aspect) ?? .fit
        zoom = try c.decodeIfPresent(Double.self, forKey: .zoom) ?? 100
    }

    var javascriptObject: [String: Any] {
        ["playbackRate": playbackRate, "brightness": brightness, "contrast": contrast,
         "saturation": saturation, "aspect": aspect.rawValue, "zoom": zoom]
    }
}

struct WindowFrame: Codable, Equatable {
    var x: Double
    var y: Double
    var width: Double
    var height: Double
    init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x; self.y = y; self.width = width; self.height = height
    }
}

struct StreamingService: Identifiable, Codable, Equatable {
    var id: UUID
    var name: String
    var domains: [String]
    var isFavorite: Bool
    var usesSiteLogo: Bool
    var backupSymbol: String
    var accentHex: String
    var lastURL: String?
    var lastPageTitle: String?
    var lastWatchedAt: Date?
    var videoSettings: VideoSettings
    var windowFrame: WindowFrame?
    var miniFrame: WindowFrame?
    var alwaysOnTop: Bool

    var primaryDomain: String { domains.first ?? "" }
    var homepageURL: URL? { URL(string: "https://" + primaryDomain) }
    var iconCacheKey: String? { domains.first?.lowercased() }

    init(id: UUID = UUID(), name: String, domains: [String], isFavorite: Bool = false,
         usesSiteLogo: Bool = true, backupSymbol: String = "play.rectangle.fill",
         accentHex: String = "3B82F6", lastURL: String? = nil, lastPageTitle: String? = nil,
         lastWatchedAt: Date? = nil, videoSettings: VideoSettings = .defaults,
         windowFrame: WindowFrame? = nil, miniFrame: WindowFrame? = nil, alwaysOnTop: Bool = false) {
        self.id = id; self.name = name; self.domains = domains; self.isFavorite = isFavorite
        self.usesSiteLogo = usesSiteLogo; self.backupSymbol = backupSymbol; self.accentHex = accentHex
        self.lastURL = lastURL; self.lastPageTitle = lastPageTitle; self.lastWatchedAt = lastWatchedAt
        self.videoSettings = videoSettings; self.windowFrame = windowFrame; self.miniFrame = miniFrame
        self.alwaysOnTop = alwaysOnTop
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, domains, isFavorite, usesSiteLogo, backupSymbol, accentHex
        case lastURL, lastPageTitle, lastWatchedAt, videoSettings, windowFrame, miniFrame, alwaysOnTop
        case domain, favorite
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? "Website"
        if let values = try c.decodeIfPresent([String].self, forKey: .domains) {
            domains = values
        } else {
            domains = [try c.decodeIfPresent(String.self, forKey: .domain) ?? ""]
        }
        isFavorite = try c.decodeIfPresent(Bool.self, forKey: .isFavorite)
            ?? c.decodeIfPresent(Bool.self, forKey: .favorite) ?? false
        usesSiteLogo = try c.decodeIfPresent(Bool.self, forKey: .usesSiteLogo) ?? true
        backupSymbol = try c.decodeIfPresent(String.self, forKey: .backupSymbol) ?? "play.rectangle.fill"
        accentHex = try c.decodeIfPresent(String.self, forKey: .accentHex) ?? "3B82F6"
        lastURL = try c.decodeIfPresent(String.self, forKey: .lastURL)
        lastPageTitle = try c.decodeIfPresent(String.self, forKey: .lastPageTitle)
        lastWatchedAt = try c.decodeIfPresent(Date.self, forKey: .lastWatchedAt)
        videoSettings = try c.decodeIfPresent(VideoSettings.self, forKey: .videoSettings) ?? .defaults
        windowFrame = try c.decodeIfPresent(WindowFrame.self, forKey: .windowFrame)
        miniFrame = try c.decodeIfPresent(WindowFrame.self, forKey: .miniFrame)
        alwaysOnTop = try c.decodeIfPresent(Bool.self, forKey: .alwaysOnTop) ?? false
    }
    
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(name, forKey: .name)
        try c.encode(domains, forKey: .domains)
        try c.encode(isFavorite, forKey: .isFavorite)
        try c.encode(usesSiteLogo, forKey: .usesSiteLogo)
        try c.encode(backupSymbol, forKey: .backupSymbol)
        try c.encode(accentHex, forKey: .accentHex)
        try c.encodeIfPresent(lastURL, forKey: .lastURL)
        try c.encodeIfPresent(lastPageTitle, forKey: .lastPageTitle)
        try c.encodeIfPresent(lastWatchedAt, forKey: .lastWatchedAt)
        try c.encode(videoSettings, forKey: .videoSettings)
        try c.encodeIfPresent(windowFrame, forKey: .windowFrame)
        try c.encodeIfPresent(miniFrame, forKey: .miniFrame)
        try c.encode(alwaysOnTop, forKey: .alwaysOnTop)
    }

}

struct AppSnapshot: Codable {
    var version: Int
    var services: [StreamingService]
    var homeWindowFrame: WindowFrame?
    var miniWindowFrame: WindowFrame?

    init(version: Int = 1, services: [StreamingService],
         homeWindowFrame: WindowFrame? = nil, miniWindowFrame: WindowFrame? = nil) {
        self.version = version; self.services = services
        self.homeWindowFrame = homeWindowFrame; self.miniWindowFrame = miniWindowFrame
    }

    private enum CodingKeys: String, CodingKey { case version, services, homeWindowFrame, miniWindowFrame }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = try c.decodeIfPresent(Int.self, forKey: .version) ?? 1
        services = try c.decodeIfPresent([StreamingService].self, forKey: .services) ?? []
        homeWindowFrame = try c.decodeIfPresent(WindowFrame.self, forKey: .homeWindowFrame)
        miniWindowFrame = try c.decodeIfPresent(WindowFrame.self, forKey: .miniWindowFrame)
    }
}

enum SiteAddress {
    static func normalizeDomain(_ input: String) -> String? {
        var value = input.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !value.isEmpty else { return nil }
        if value.hasPrefix("https://") { value = String(value.dropFirst(8)) }
        else if value.hasPrefix("http://") { value = String(value.dropFirst(7)) }
        value = value.split(separator: "/", maxSplits: 1).first.map(String.init) ?? value
        if value.hasPrefix("www.") { value = String(value.dropFirst(4)) }
        guard value.count <= 253,
              value.range(of: #"^(?=.{1,253}$)([a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,}$"#,
                          options: .regularExpression) != nil else { return nil }
        return value
    }

    static func destination(for input: String) -> URL? {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        if let components = URLComponents(string: trimmed),
           let scheme = components.scheme?.lowercased(),
           ["http", "https"].contains(scheme),
           let url = components.url, url.host != nil { return url }

        let candidate = URLComponents(string: "https://" + trimmed)
        if let host = candidate?.host, normalizeDomain(host) != nil, let url = candidate?.url {
            return url
        }

        guard let encoded = trimmed.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) else { return nil }
        return URL(string: "https://www.google.com/search?q=" + encoded)
    }
}

extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        let value = UInt64(cleaned, radix: 16) ?? 0x3B82F6
        self.init(.sRGB, red: Double((value >> 16) & 0xFF) / 255,
                  green: Double((value >> 8) & 0xFF) / 255,
                  blue: Double(value & 0xFF) / 255, opacity: 1)
    }

    var contrastingForeground: Color {
        let ns = NSColor(self).usingColorSpace(.deviceRGB) ?? .white
        let luminance = 0.2126 * ns.redComponent + 0.7152 * ns.greenComponent + 0.0722 * ns.blueComponent
        return luminance > 0.52 ? .black : .white
    }

    var hexRGB: String {
        let ns = NSColor(self).usingColorSpace(.deviceRGB) ?? .systemBlue
        return String(format: "%02X%02X%02X", Int(ns.redComponent * 255),
                      Int(ns.greenComponent * 255), Int(ns.blueComponent * 255))
    }
}
