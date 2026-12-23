// Owner: platform-ui-engineer. Save format: docs/ARCHITECTURE.md section 9, docs/SECURITY.md section 6.
import CoreContracts
import CryptoKit
import Foundation
import Security

// MARK: Limits

/// Range-check inputs for a loaded save. Every number comes from data files (`economy.json`, `cars.json`,
/// the section minimum times, `hud.json`, `controls.json`); the App target builds this from tuning.
public struct SaveLimits: Sendable, Hashable {
    public var maxCoins: Int
    public var maxXP: Int
    public var knownCars: Set<CarID>
    /// A best time faster than the section's minimum is physically impossible, so it is removed. A section that is
    /// not in the map has no known minimum, so its best time is removed too (fail closed).
    public var minimumSecondsBySection: [SectionID: Double]
    public var controlScale: ClosedRange<Double>
    public var colourBlindModes: Set<String>
    /// `controls.json: schemes`. A saved steering scheme outside this set is reset (T-104).
    public var steeringSchemes: Set<String>
    /// `controls.json: steeringM2.sensitivityOptions`. A saved sensitivity is snapped to one of these (T-104).
    public var sensitivityOptions: [Double]
    /// `controls.json: steeringM2.sensitivityRange`; the clamp used when no option is usable.
    public var sensitivityRange: SensitivityRange
    /// Defaults for the two steering fields equal `controls.json` so a caller that predates T-104 stays safe;
    /// the App target should pass the real tuning values (a test pins these defaults to the file).
    public static let defaultSteeringSchemes: Set<String> = ["dragSteer", "buttonSteer", "tilt"]
    public static let defaultSensitivityOptions: [Double] = [0.8, 1.0, 1.25]
    public init(maxCoins: Int, maxXP: Int, knownCars: Set<CarID>, minimumSecondsBySection: [SectionID: Double],
                controlScale: ClosedRange<Double>, colourBlindModes: Set<String>,
                steeringSchemes: Set<String> = SaveLimits.defaultSteeringSchemes,
                sensitivityOptions: [Double] = SaveLimits.defaultSensitivityOptions,
                sensitivityRange: SensitivityRange = .fallback) {
        self.sensitivityRange = sensitivityRange
        self.maxCoins = maxCoins; self.maxXP = maxXP; self.knownCars = knownCars
        self.minimumSecondsBySection = minimumSecondsBySection; self.controlScale = controlScale; self.colourBlindModes = colourBlindModes
        self.steeringSchemes = steeringSchemes; self.sensitivityOptions = sensitivityOptions
    }
}

/// `controls.json: steeringM2.sensitivityRange`: the hard safety clamp for steering sensitivity. One source shared by
/// GameUI's `InputProcessor` and `SaveRepair` (T-129). `fallback` mirrors the shipped file; a test pins it.
public struct SensitivityRange: Decodable, Sendable, Hashable {
    public var min: Double
    public var max: Double
    public var `default`: Double
    public init(min: Double, max: Double, default standard: Double) { self.min = min; self.max = max; self.default = standard }
    public static let fallback = SensitivityRange(min: 0.5, max: 2.0, default: 1.0)
    public var standard: Double { self.default }
    /// False for a hand-edited file that is not finite, not positive, inverted, or whose default lies outside the range.
    public var isValid: Bool {
        min.isFinite && max.isFinite && self.default.isFinite && min > 0 && min <= max && (min...max).contains(self.default)
    }
    public var closedRange: ClosedRange<Double> { min...max }
    /// Non-finite or <= 0 becomes the default; anything else is clamped. An invalid range falls back to `fallback`.
    public func clamp(_ value: Double) -> Double {
        let r = isValid ? self : .fallback
        guard value.isFinite, value > 0 else { return r.default }
        return Swift.min(Swift.max(value, r.min), r.max)
    }
}

public enum SaveError: Error, Hashable, Sendable {
    /// The Keychain could not be read (for example before first unlock). Nothing was written.
    case keyUnavailable
    /// The file on disk was written by a newer app version; it is never overwritten.
    case unsupportedNewerFormat
    case encodingFailed
}

// MARK: Per-field repair

enum SaveRepair {
    /// Resets only the fields that are out of range, one by one. Returns the names of what was reset.
    static func repair(_ input: SaveGame, starterCar: CarID, limits: SaveLimits) -> (SaveGame, [String]) {
        var save = input
        var fixed: [String] = []
        if save.coins < 0 || save.coins > limits.maxCoins { save.coins = 0; fixed.append("coins") }
        if save.xp < 0 || save.xp > limits.maxXP { save.xp = 0; fixed.append("xp") }

        var seen = Set<CarID>()
        let owned = save.ownedCars.filter { limits.knownCars.contains($0) && seen.insert($0).inserted }
        if owned != save.ownedCars { fixed.append("ownedCars") }
        save.ownedCars = owned
        if !save.ownedCars.contains(starterCar) { save.ownedCars.insert(starterCar, at: 0); if !fixed.contains("ownedCars") { fixed.append("ownedCars") } }
        if !save.ownedCars.contains(save.selectedCar) { save.selectedCar = starterCar; fixed.append("selectedCar") }

        for index in save.bests.indices {
            let id = "\(save.bests[index].section.rawValue).\(save.bests[index].mode.rawValue)"
            if let t = save.bests[index].bestFinalSeconds,
               !t.isFinite || t < (limits.minimumSecondsBySection[save.bests[index].section] ?? .infinity) {
                save.bests[index].bestFinalSeconds = nil; fixed.append("bests.\(id).bestFinalSeconds")
            }
            if let p = save.bests[index].bestPoints, p < 0 {
                save.bests[index].bestPoints = nil; fixed.append("bests.\(id).bestPoints")
            }
        }

        let defaults = PlayerSettings.defaults
        if !save.settings.controlScale.isFinite || !limits.controlScale.contains(save.settings.controlScale) {
            save.settings.controlScale = defaults.controlScale; fixed.append("settings.controlScale")
        }
        if !(0.0...1.0).contains(save.settings.musicVolume) {
            save.settings.musicVolume = defaults.musicVolume; fixed.append("settings.musicVolume")
        }
        if !(0.0...1.0).contains(save.settings.effectsVolume) {
            save.settings.effectsVolume = defaults.effectsVolume; fixed.append("settings.effectsVolume")
        }
        if !limits.colourBlindModes.contains(save.settings.colourBlindMode) {
            save.settings.colourBlindMode = defaults.colourBlindMode; fixed.append("settings.colourBlindMode")
        }
        repairSteering(&save.settings.steeringPreset, limits: limits, fixed: &fixed)
        return (save, fixed)
    }
}

extension SaveRepair {
    /// Unknown scheme -> the default scheme. Sensitivity that is not finite or is <= 0 -> the default; a finite
    /// positive value that is not an option -> the nearest option (clamps a hand-edited 1000 to the largest).
    /// Input code can then divide by it and convert it without a trap (Int(nan) crashes; T-122 security).
    static func repairSteering(_ preset: inout SteeringPreset, limits: SaveLimits, fixed: inout [String]) {
        let standard = SteeringPreset.standard
        if !limits.steeringSchemes.contains(preset.scheme) {
            // Fail closed: if tuning lists no scheme at all, keep the contract default.
            preset.scheme = limits.steeringSchemes.contains(standard.scheme) ? standard.scheme
                : (limits.steeringSchemes.sorted().first ?? standard.scheme)
            fixed.append("settings.steeringPreset.scheme")
        }
        let options = limits.sensitivityOptions.filter { $0.isFinite && $0 > 0 }
        let fallback = options.contains(standard.sensitivity) ? standard.sensitivity : (options.first ?? standard.sensitivity)
        let s = preset.sensitivity
        if !s.isFinite || s <= 0 {
            preset.sensitivity = fallback; fixed.append("settings.steeringPreset.sensitivity")
        } else if options.isEmpty {
            // No usable options from tuning: still never let an out-of-range value through (T-126 security).
            let clamped = limits.sensitivityRange.clamp(s)
            if clamped != s { preset.sensitivity = clamped; fixed.append("settings.steeringPreset.sensitivity") }
        } else if !options.contains(s) {
            // Clamp first: at 1e308 every option is equally far away in floating point.
            let clamped = min(max(s, options.min() ?? s), options.max() ?? s)
            preset.sensitivity = options.min { abs($0 - clamped) < abs($1 - clamped) } ?? fallback
            fixed.append("settings.steeringPreset.sensitivity")
        }
    }
}

// MARK: Migration

/// Chain of `vN -> vN+1` steps over the payload JSON bytes. `standard` targets `SaveGame.currentVersion` with
/// `SaveGame.migrationSteps` (v2 since T-122 C10: one step, 1 -> 2); each future format change adds one step and
/// one test.
public struct SaveMigrator: Sendable {
    public typealias Step = @Sendable (Data) throws -> Data
    public let targetVersion: Int
    private let steps: [Int: Step]

    public init(targetVersion: Int, steps: [Int: Step]) { self.targetVersion = targetVersion; self.steps = steps }
    public static let standard = SaveMigrator(targetVersion: SaveGame.currentVersion, steps: SaveGame.migrationSteps)

    enum Failure: Error { case newer, noStep, stuck }

    private struct VersionProbe: Decodable { var version: Int }

    func migrate(_ payload: Data) throws -> Data {
        var data = payload
        var version = try JSONDecoder().decode(VersionProbe.self, from: data).version
        while version != targetVersion {
            if version > targetVersion { throw Failure.newer }
            guard let step = steps[version] else { throw Failure.noStep }
            data = try step(data)
            let next = try JSONDecoder().decode(VersionProbe.self, from: data).version
            guard next > version else { throw Failure.stuck }
            version = next
        }
        return data
    }
}

// MARK: Envelope and MAC

struct SaveEnvelope: Codable, Sendable {
    static let currentFormat = 1
    var formatVersion: Int
    /// Canonical (sorted-key) JSON text of `SaveGame`. A string, so the MAC covers exactly these bytes.
    var payload: String
    /// Base64 HMAC-SHA256 of the payload's UTF-8 bytes.
    var mac: String

    static func make(_ save: SaveGame, key: Data) throws -> SaveEnvelope {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let text = String(data: try encoder.encode(save), encoding: .utf8) else { throw SaveError.encodingFailed }
        return SaveEnvelope(formatVersion: currentFormat, payload: text, mac: sign(text, key: key))
    }

    static func sign(_ payload: String, key: Data) -> String {
        Data(HMAC<SHA256>.authenticationCode(for: Data(payload.utf8), using: SymmetricKey(data: key))).base64EncodedString()
    }

    func isValid(key: Data) -> Bool {
        guard let given = Data(base64Encoded: mac) else { return false }
        return HMAC<SHA256>.isValidAuthenticationCode(given, authenticating: Data(payload.utf8), using: SymmetricKey(data: key))
    }
}

// MARK: Key storage

public enum KeyLookup: Sendable, Equatable {
    case found(Data)
    /// The Keychain answered and has no key (first launch, or a restore to a new device).
    case notFound
    /// The Keychain could not answer (for example `errSecInteractionNotAllowed` before first unlock).
    case unavailable
}

public protocol SaveKeyStoring: Sendable {
    func lookup() -> KeyLookup
    /// Creates and stores a new key. Never replaces an existing one. Returns `.found` or `.unavailable`.
    func create() -> KeyLookup
}

/// 32 random bytes, `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`.
public struct KeychainSaveKeyStore: SaveKeyStoring {
    private let service: String
    private let account = "save-hmac-key"
    public init(service: String) { self.service = service }

    private var query: [CFString: Any] {
        // Synchronizable is explicit so a later edit cannot make the key sync to iCloud Keychain.
        [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: account,
         kSecAttrSynchronizable: false]
    }

    /// Maps a Keychain answer to a lookup. A stored value that is not 32 bytes is unusable and would block saving
    /// forever, so it is deleted and reported as `.notFound` (the save then loads as a restore with zero repairs).
    static func interpret(status: OSStatus, data: Data?, deleteMalformed: () -> Void) -> KeyLookup {
        switch status {
        case errSecSuccess:
            if let data, data.count == 32 { return .found(data) }
            deleteMalformed()
            return .notFound
        case errSecItemNotFound: return .notFound
        default: return .unavailable
        }
    }

    public func lookup() -> KeyLookup {
        var request = query
        request[kSecReturnData] = true
        request[kSecMatchLimit] = kSecMatchLimitOne
        var out: CFTypeRef?
        let status = SecItemCopyMatching(request as CFDictionary, &out)
        return Self.interpret(status: status, data: out as? Data) { SecItemDelete(query as CFDictionary) }
    }

    public func create() -> KeyLookup {
        var bytes = [UInt8](repeating: 0, count: 32)
        guard SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) == errSecSuccess else { return .unavailable }
        var add = query
        add[kSecValueData] = Data(bytes)
        add[kSecAttrAccessible] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        // errSecDuplicateItem means a key appeared meanwhile: do not overwrite, report unavailable and retry later.
        return SecItemAdd(add as CFDictionary, nil) == errSecSuccess ? .found(Data(bytes)) : .unavailable
    }
}
