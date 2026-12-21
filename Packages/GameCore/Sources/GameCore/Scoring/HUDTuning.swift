// Owner: gameplay-engineer (T-103). The HUD rev counter needs the redline; the gearbox tuning is internal to GameCore.
extension CoreTuning {
    /// Engine redline in rpm for `HUDSnapshot(redlineRpm:)` (`cars.json: handling.gearbox.redlineRpm`, same for every car).
    public var redlineRpm: Double { cars.handling?.gearbox?.redlineRpm ?? 6500 }
}
