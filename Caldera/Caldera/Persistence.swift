import Foundation

enum CalderaPersistence {
    static var directory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("Caldera", isDirectory: true)
    }

    static var fileURL: URL { directory.appendingPathComponent("Library.json") }

    static func load() -> AppSnapshot {
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            return AppSnapshot(services: defaults())
        }
        do {
            let data = try Data(contentsOf: fileURL)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            return try decoder.decode(AppSnapshot.self, from: data)
        } catch {
            let stamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-")
            let backup = directory.appendingPathComponent("Library.corrupt-\(stamp).json")
            try? FileManager.default.copyItem(at: fileURL, to: backup)
            return AppSnapshot(services: defaults())
        }
    }

    static func save(_ snapshot: AppSnapshot) {
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            encoder.dateEncodingStrategy = .iso8601
            let data = try encoder.encode(snapshot)
            try data.write(to: fileURL, options: .atomic)
        } catch {
            NSLog("Caldera could not save its library: %@", error.localizedDescription)
        }
    }

    static func defaults() -> [StreamingService] {
        [
            StreamingService(name: "YouTube", domains: ["youtube.com"], isFavorite: true,
                             backupSymbol: "play.rectangle.fill", accentHex: "E62117"),
            StreamingService(name: "Netflix", domains: ["netflix.com"], isFavorite: true,
                             backupSymbol: "n.circle.fill", accentHex: "E50914"),
            StreamingService(name: "Hulu", domains: ["hulu.com"], backupSymbol: "h.circle.fill", accentHex: "1CE783"),
            StreamingService(name: "Disney+", domains: ["disneyplus.com"], backupSymbol: "sparkles", accentHex: "123B72"),
            StreamingService(name: "HBO Max", domains: ["max.com", "hbomax.com"], backupSymbol: "m.square.fill", accentHex: "6A38B8"),
            StreamingService(name: "Prime Video", domains: ["primevideo.com", "amazon.com"], backupSymbol: "play.tv.fill", accentHex: "00A8E0"),
            StreamingService(name: "Twitch", domains: ["twitch.tv"], backupSymbol: "twitch", accentHex: "9146FF")
        ]
    }
}
