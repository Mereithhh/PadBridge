import Foundation

enum ProfileStore {
    static var storageDir: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/PadBridge")
    }

    static var profilesURL: URL {
        storageDir.appendingPathComponent("profiles.json")
    }

    static func load() -> [MappingProfile] {
        guard let data = try? Data(contentsOf: profilesURL),
              let decoded = try? JSONDecoder().decode([MappingProfile].self, from: data),
              !decoded.isEmpty else {
            return MappingProfile.presets
        }
        return decoded
    }

    static func save(_ profiles: [MappingProfile]) {
        do {
            try FileManager.default.createDirectory(at: storageDir, withIntermediateDirectories: true)
            let enc = JSONEncoder()
            enc.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try enc.encode(profiles)
            try data.write(to: profilesURL, options: .atomic)
        } catch {
            // Non-fatal persistence error
        }
    }
}
