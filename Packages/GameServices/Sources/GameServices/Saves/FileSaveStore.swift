// Owner: platform-ui-engineer. docs/ARCHITECTURE.md section 9 (binding restore rules).
import CoreContracts
import Foundation

/// Application Support/Saves/save.json with an HMAC envelope, atomic write and one backup.
///
/// Binding rules (ARCHITECTURE section 9):
/// - A MAC failure with a decodable payload is a restore, not tampering: keep in-range values, reset only
///   out-of-range fields, re-sign with this device's key, report nothing for the MAC itself.
/// - A failed Keychain read never creates a key and never writes: the save is loaded read-only and a later
///   `load` or `save` retries.
public actor FileSaveStore: SaveStore {
    private let directory: URL
    private let keys: any SaveKeyStoring
    private let limits: SaveLimits
    private let migrator: SaveMigrator
    private var blocked: SaveError?

    public init(directory: URL, keys: any SaveKeyStoring, limits: SaveLimits, migrator: SaveMigrator = .standard) {
        self.directory = directory; self.keys = keys; self.limits = limits; self.migrator = migrator
    }

    public static func defaultDirectory() throws -> URL {
        try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appending(path: "Saves", directoryHint: .isDirectory)
    }

    private var primaryURL: URL { directory.appending(path: "save.json") }
    private var backupURL: URL { directory.appending(path: "save.backup.json") }
    private var tempURL: URL { directory.appending(path: "save.json.tmp") }

    // MARK: Load

    private enum Read {
        case missing
        case unreadable
        case newer
        case ok(SaveGame, envelope: SaveEnvelope)
    }

    private func read(_ url: URL) -> Read {
        guard FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) else { return .missing }
        guard let data = try? Data(contentsOf: url),
              let envelope = try? JSONDecoder().decode(SaveEnvelope.self, from: data) else { return .unreadable }
        if envelope.formatVersion > SaveEnvelope.currentFormat { return .newer }
        guard envelope.formatVersion == SaveEnvelope.currentFormat else { return .unreadable }
        do {
            let migrated = try migrator.migrate(Data(envelope.payload.utf8))
            return .ok(try JSONDecoder().decode(SaveGame.self, from: migrated), envelope: envelope)
        } catch SaveMigrator.Failure.newer {
            return .newer
        } catch {
            return .unreadable
        }
    }

    private func resolveKey() -> Data? {
        switch keys.lookup() {
        case .found(let key): return key
        case .unavailable: return nil
        case .notFound:
            if case .found(let key) = keys.create() { return key }
            return nil
        }
    }

    public func load(starterCar: CarID) async -> SaveLoadResult {
        blocked = nil
        let key = resolveKey()
        let primary = read(primaryURL)
        var chosen: (SaveGame, SaveEnvelope, fromPrimary: Bool)?
        var sawNewer = false
        var sawFile = false
        for (result, isPrimary) in [(primary, true), (read(backupURL), false)] {
            switch result {
            case .missing: continue
            case .unreadable: sawFile = true
            case .newer: sawFile = true; sawNewer = true
            case .ok(let save, let envelope):
                sawFile = true
                if chosen == nil { chosen = (save, envelope, isPrimary) }
            }
        }

        // A newer-format file in either slot means a newer app wrote it: never overwrite it, even if the other
        // slot gave us something readable to show.
        if sawNewer { blocked = .unsupportedNewerFormat }

        guard let (loaded, envelope, fromPrimary) = chosen else {
            if !sawNewer, key == nil { blocked = .keyUnavailable }
            let fresh = SaveGame.fresh(starterCar: starterCar)
            return SaveLoadResult(save: fresh, repairedFields: sawFile && !sawNewer ? ["save"] : [], wasFresh: !sawFile)
        }

        var current = loaded
        current.version = SaveGame.currentVersion
        let (repaired, fixed) = SaveRepair.repair(current, starterCar: starterCar, limits: limits)

        guard let key else {
            if !sawNewer { blocked = .keyUnavailable }   // read-only: nothing is created, signed or written
            return SaveLoadResult(save: repaired, repairedFields: fixed, wasFresh: false)
        }
        if fromPrimary, !sawNewer, !envelope.isValid(key: key) {
            // A restore (or a hand edit): keep the repaired values, re-sign with this device's key, no tamper report.
            try? write(repaired, key: key, rotateBackup: false)
        }
        return SaveLoadResult(save: repaired, repairedFields: fixed, wasFresh: false)
    }

    // MARK: Save

    public func save(_ save: SaveGame) async throws {
        if blocked == .unsupportedNewerFormat { throw SaveError.unsupportedNewerFormat }
        guard let key = resolveKey() else { blocked = .keyUnavailable; throw SaveError.keyUnavailable }
        if blocked == .keyUnavailable { blocked = nil }
        try write(save, key: key, rotateBackup: true)
    }

    private func write(_ save: SaveGame, key: Data, rotateBackup: Bool) throws {
        let fm = FileManager.default
        // Last line of defence, also covers `save` before any `load`: never replace a newer-format primary.
        if case .newer = read(primaryURL) { blocked = .unsupportedNewerFormat; throw SaveError.unsupportedNewerFormat }
        if rotateBackup, case .newer = read(backupURL) { blocked = .unsupportedNewerFormat; throw SaveError.unsupportedNewerFormat }
        let envelope = try SaveEnvelope.make(save, key: key)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(envelope)
        try fm.createDirectory(at: directory, withIntermediateDirectories: true)
        try data.write(to: tempURL, options: [.completeFileProtectionUntilFirstUserAuthentication])

        let hasPrimary = fm.fileExists(atPath: primaryURL.path(percentEncoded: false))
        if hasPrimary, rotateBackup, case .ok = read(primaryURL) {
            // Only a readable previous save becomes the backup; a corrupt one never replaces a good backup.
            try? fm.removeItem(at: backupURL)
            try? fm.copyItem(at: primaryURL, to: backupURL)
        }
        if hasPrimary {
            _ = try fm.replaceItemAt(primaryURL, withItemAt: tempURL)
        } else {
            try fm.moveItem(at: tempURL, to: primaryURL)
        }
    }
}
