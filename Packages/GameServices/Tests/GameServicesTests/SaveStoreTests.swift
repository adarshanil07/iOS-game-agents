// Owner: platform-ui-engineer (tests for own code). ARCHITECTURE section 9.
import CoreContracts
import Foundation
import Testing
@testable import GameServices

/// Fake key store: lets tests choose what the Keychain answers and counts key creations.
final class FakeKeys: SaveKeyStoring, @unchecked Sendable { // @unchecked: all access is lock-protected
    private let lock = NSLock()
    private var key: Data?
    private var failReads: Bool
    private var created = 0
    init(key: Data? = Data(repeating: 7, count: 32), failReads: Bool = false) { self.key = key; self.failReads = failReads }
    var createCount: Int { lock.withLock { created } }
    func setFailReads(_ value: Bool) { lock.withLock { failReads = value } }
    func lookup() -> KeyLookup {
        lock.withLock { failReads ? .unavailable : (key.map { .found($0) } ?? .notFound) }
    }
    func create() -> KeyLookup {
        lock.withLock {
            if failReads { return .unavailable }
            created += 1; key = Data(repeating: 9, count: 32); return .found(key!)
        }
    }
}

@Suite struct SaveStoreTests {
    static let starter: CarID = "nippy"
    static let limits = SaveLimits(maxCoins: 1_000_000, maxXP: 1_000_000, knownCars: ["nippy", "brute"],
                                   minimumSecondsBySection: ["r1s1": 60], controlScale: 0.8...1.4, colourBlindModes: ["off", "protanopia"])

    func tempDir() -> URL {
        FileManager.default.temporaryDirectory.appending(path: "savetests-\(UUID().uuidString)", directoryHint: .isDirectory)
    }

    func store(_ dir: URL, keys: FakeKeys = FakeKeys(), migrator: SaveMigrator = .standard) -> FileSaveStore {
        FileSaveStore(directory: dir, keys: keys, limits: Self.limits, migrator: migrator)
    }

    func sample() -> SaveGame {
        var s = SaveGame.fresh(starterCar: Self.starter)
        s.coins = 1_250; s.xp = 40; s.ownedCars = ["nippy", "brute"]; s.selectedCar = "brute"
        s.bests = [SectionBest(section: "r1s1", mode: .timeTrial, ranked: false, bestFinalSeconds: 143.5,
                               bestPoints: nil, bestMedal: .silver, ghostFile: nil)]
        return s
    }

    @Test func missingFileGivesFreshSave() async {
        let result = await store(tempDir()).load(starterCar: Self.starter)
        #expect(result.wasFresh)
        #expect(result.repairedFields.isEmpty)
        #expect(result.save == SaveGame.fresh(starterCar: Self.starter))
    }

    @Test func roundTripAndBackupAreWritten() async throws {
        let dir = tempDir()
        let s = store(dir)
        try await s.save(sample())
        var second = sample(); second.coins = 2_000
        try await s.save(second)
        let loaded = await store(dir).load(starterCar: Self.starter)
        #expect(loaded.save == second)
        #expect(loaded.repairedFields.isEmpty)
        #expect(!loaded.wasFresh)
        #expect(FileManager.default.fileExists(atPath: dir.appending(path: "save.backup.json").path(percentEncoded: false)))
        #expect(!FileManager.default.fileExists(atPath: dir.appending(path: "save.json.tmp").path(percentEncoded: false)))
    }

    @Test func outOfRangeCoinsResetAloneAndAreReported() async throws {
        let dir = tempDir()
        var bad = sample(); bad.coins = Self.limits.maxCoins + 1
        try await store(dir).save(bad)
        let loaded = await store(dir).load(starterCar: Self.starter)
        #expect(loaded.repairedFields == ["coins"])
        #expect(loaded.save.coins == 0)
        #expect(loaded.save.xp == 40)
        #expect(loaded.save.ownedCars == ["nippy", "brute"])
        #expect(loaded.save.bests.first?.bestFinalSeconds == 143.5)
    }

    @Test func bestTimeForSectionWithoutMinimumIsRemoved() async throws {
        let dir = tempDir()
        var save = sample()
        save.bests.append(SectionBest(section: "r9s9", mode: .timeTrial, ranked: false, bestFinalSeconds: 500,
                                      bestPoints: nil, bestMedal: nil, ghostFile: nil))
        try await store(dir).save(save)
        let loaded = await store(dir).load(starterCar: Self.starter)
        #expect(loaded.save.bests.first { $0.section == "r1s1" }?.bestFinalSeconds == 143.5)
        #expect(loaded.save.bests.first { $0.section == "r9s9" }?.bestFinalSeconds == nil)
        #expect(loaded.repairedFields == ["bests.r9s9.timeTrial.bestFinalSeconds"])
    }

    @Test func impossibleTimeUnknownCarAndBadSettingRepairIndividually() async throws {
        let dir = tempDir()
        var bad = sample()
        bad.bests[0].bestFinalSeconds = 5
        bad.ownedCars = ["nippy", "ghostcar"]; bad.selectedCar = "ghostcar"
        bad.settings.controlScale = 9
        try await store(dir).save(bad)
        let loaded = await store(dir).load(starterCar: Self.starter)
        #expect(loaded.save.bests[0].bestFinalSeconds == nil)
        #expect(loaded.save.ownedCars == ["nippy"])
        #expect(loaded.save.selectedCar == Self.starter)
        #expect(loaded.save.settings.controlScale == PlayerSettings.defaults.controlScale)
        #expect(loaded.save.coins == 1_250)
        #expect(Set(loaded.repairedFields) == ["bests.r1s1.timeTrial.bestFinalSeconds", "ownedCars", "selectedCar", "settings.controlScale"])
    }

    @Test func tamperedMacWithDecodablePayloadIsARestoreNotTampering() async throws {
        let dir = tempDir()
        try await store(dir).save(sample())
        let file = dir.appending(path: "save.json")
        var envelope = try JSONDecoder().decode(SaveEnvelope.self, from: Data(contentsOf: file))
        envelope.mac = Data(repeating: 1, count: 32).base64EncodedString()
        try JSONEncoder().encode(envelope).write(to: file)
        let loaded = await store(dir).load(starterCar: Self.starter)
        #expect(loaded.save == sample())
        #expect(loaded.repairedFields.isEmpty)
        // Re-signed: a second load now verifies with the same key.
        let again = try JSONDecoder().decode(SaveEnvelope.self, from: Data(contentsOf: file))
        #expect(again.isValid(key: Data(repeating: 7, count: 32)))
    }

    @Test func validSaveLoadedWithDifferentKeyHasZeroRepairs() async throws {
        let dir = tempDir()
        try await store(dir, keys: FakeKeys(key: Data(repeating: 1, count: 32))).save(sample())
        let newDevice = FakeKeys(key: nil)
        let loaded = await store(dir, keys: newDevice).load(starterCar: Self.starter)
        #expect(loaded.save == sample())
        #expect(loaded.repairedFields.isEmpty)
        #expect(newDevice.createCount == 1)
        let envelope = try JSONDecoder().decode(SaveEnvelope.self, from: Data(contentsOf: dir.appending(path: "save.json")))
        #expect(envelope.isValid(key: Data(repeating: 9, count: 32)))
    }

    @Test func failedKeychainReadNeverCreatesKeyOrWrites() async throws {
        let dir = tempDir()
        try await store(dir).save(sample())
        let file = dir.appending(path: "save.json")
        let before = try Data(contentsOf: file)
        let keys = FakeKeys(failReads: true)
        let s = store(dir, keys: keys)
        let loaded = await s.load(starterCar: Self.starter)
        #expect(loaded.save == sample())          // read-only load still shows the progress
        #expect(keys.createCount == 0)
        await #expect(throws: SaveError.keyUnavailable) { try await s.save(sample()) }
        #expect(try Data(contentsOf: file) == before)
        keys.setFailReads(false)                    // Keychain available again: saving works
        var next = sample(); next.coins = 5_000
        try await s.save(next)
        #expect(await store(dir).load(starterCar: Self.starter).save.coins == 5_000)
    }

    @Test func corruptJSONFallsBackToBackup() async throws {
        let dir = tempDir()
        let s = store(dir)
        try await s.save(sample())
        var second = sample(); second.coins = 99
        try await s.save(second)
        try Data("{ not json".utf8).write(to: dir.appending(path: "save.json"))
        let loaded = await store(dir).load(starterCar: Self.starter)
        #expect(loaded.save == sample())             // the backup holds the previous good save
        #expect(!loaded.wasFresh)
    }

    @Test func corruptJSONWithNoBackupGivesFreshAndReports() async throws {
        let dir = tempDir()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try Data("garbage".utf8).write(to: dir.appending(path: "save.json"))
        let loaded = await store(dir).load(starterCar: Self.starter)
        #expect(loaded.save == SaveGame.fresh(starterCar: Self.starter))
        #expect(loaded.repairedFields == ["save"])
        #expect(!loaded.wasFresh)
    }

    @Test func migrationStepUpgradesAnOldPayload() async throws {
        // Pretend format 2 is current and v1 lacks tutorialCompleted: the step adds it.
        let step: SaveMigrator.Step = { data in
            var json = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
            json["version"] = 2
            json["tutorialCompleted"] = true
            return try JSONSerialization.data(withJSONObject: json)
        }
        let migrator = SaveMigrator(targetVersion: 2, steps: [1: step])
        var v1 = sample(); v1.version = 1   // T-122: sample() is now v2 (SaveGame.currentVersion)
        let old = try JSONEncoder().encode(v1)
        let migrated = try migrator.migrate(old)
        let decoded = try JSONDecoder().decode(SaveGame.self, from: migrated)
        #expect(decoded.version == 2)
        #expect(decoded.tutorialCompleted)
        #expect(decoded.coins == 1_250)
        #expect(throws: SaveMigrator.Failure.self) { try SaveMigrator(targetVersion: 3, steps: [:]).migrate(old) }
        #expect(throws: SaveMigrator.Failure.self) { try SaveMigrator(targetVersion: 0, steps: [:]).migrate(old) }
    }

    @Test func newerFormatIsNeverOverwritten() async throws {
        let dir = tempDir()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let newer = Data(#"{"formatVersion":99,"payload":"{}","mac":""}"#.utf8)
        try newer.write(to: dir.appending(path: "save.json"))
        let s = store(dir)
        let loaded = await s.load(starterCar: Self.starter)
        #expect(loaded.save == SaveGame.fresh(starterCar: Self.starter))
        await #expect(throws: SaveError.unsupportedNewerFormat) { try await s.save(sample()) }
        #expect(try Data(contentsOf: dir.appending(path: "save.json")) == newer)
    }

    @Test func newerPrimaryWithReadableBackupIsStillNeverOverwritten() async throws {
        let dir = tempDir()
        try await store(dir).save(sample())
        var second = sample(); second.coins = 2_000
        try await store(dir).save(second)   // rotates a readable backup
        let newer = Data(#"{"formatVersion":99,"payload":"{}","mac":""}"#.utf8)
        let primary = dir.appending(path: "save.json")
        try newer.write(to: primary)
        // After load: backup content is shown, but saving is blocked.
        let s = store(dir)
        let loaded = await s.load(starterCar: Self.starter)
        #expect(!loaded.wasFresh && loaded.save.coins == 1_250)
        await #expect(throws: SaveError.unsupportedNewerFormat) { try await s.save(sample()) }
        #expect(try Data(contentsOf: primary) == newer)
        // Save without any load first (fresh actor) is also refused.
        await #expect(throws: SaveError.unsupportedNewerFormat) { try await store(dir).save(sample()) }
        #expect(try Data(contentsOf: primary) == newer)
    }

    @Test func newerBackupIsNeverRotatedOver() async throws {
        let dir = tempDir()
        try await store(dir).save(sample())
        let newer = Data(#"{"formatVersion":99,"payload":"{}","mac":""}"#.utf8)
        let backup = dir.appending(path: "save.backup.json")
        try newer.write(to: backup)
        // Save before any load: the primary is readable, but rotating would destroy the newer backup.
        await #expect(throws: SaveError.unsupportedNewerFormat) { try await store(dir).save(sample()) }
        #expect(try Data(contentsOf: backup) == newer)
    }

    @Test func malformedKeychainItemIsDeletedAndReportedNotFound() {
        var deleted = 0
        #expect(KeychainSaveKeyStore.interpret(status: errSecSuccess, data: Data(repeating: 1, count: 5)) { deleted += 1 } == .notFound)
        #expect(deleted == 1)
        #expect(KeychainSaveKeyStore.interpret(status: errSecSuccess, data: nil) { deleted += 1 } == .notFound)
        #expect(deleted == 2)
        let key = Data(repeating: 3, count: 32)
        #expect(KeychainSaveKeyStore.interpret(status: errSecSuccess, data: key) { deleted += 1 } == .found(key))
        #expect(KeychainSaveKeyStore.interpret(status: errSecItemNotFound, data: nil) { deleted += 1 } == .notFound)
        #expect(KeychainSaveKeyStore.interpret(status: errSecInteractionNotAllowed, data: nil) { deleted += 1 } == .unavailable)
        #expect(deleted == 2)
    }

    @Test func tamperedBlobWithBadNumbersIsRepairedNotWiped() async throws {
        let dir = tempDir()
        try await store(dir).save(sample())
        let file = dir.appending(path: "save.json")
        var envelope = try JSONDecoder().decode(SaveEnvelope.self, from: Data(contentsOf: file))
        envelope.payload = envelope.payload.replacingOccurrences(of: "\"coins\":1250", with: "\"coins\":99999999999")
        try JSONEncoder().encode(envelope).write(to: file)
        let loaded = await store(dir).load(starterCar: Self.starter)
        #expect(loaded.repairedFields == ["coins"])
        #expect(loaded.save.coins == 0)
        #expect(loaded.save.xp == 40)
        #expect(loaded.save.selectedCar == "brute")
    }
}
