// Owner: platform-ui-engineer. Driving assists, steering and graphics rows for the Settings form (T-104).
import CoreContracts
import SwiftUI

/// Form sections; every change writes `settings.values`, which the model saves through the one `SaveOwner`.
/// `onGraphicsChange` lets the host push the new quality to a live session (QualityApplier).
struct GameplaySettingsSections: View {
    @Bindable var settings: SettingsModel
    @Environment(\.steeringOptions) private var options
    var onGraphicsChange: (GraphicsQuality) -> Void = { _ in }

    var body: some View {
        Section {
            Picker("Driving assists", selection: assistsBinding) {
                ForEach(DrivingAssists.Preset.allCases, id: \.self) { Text(SteeringOptions.assistsName($0)).tag(Optional($0)) }
                if settings.values.assists.preset == nil { Text("Custom").tag(Optional<DrivingAssists.Preset>.none) }
            }
            .accessibilityLabel("Driving assists")
            .accessibilityHint("Full helps the most, Off is raw physics. Ranked runs always use the standard set.")
            .accessibilityIdentifier("assistsPicker")
        } header: { Text("Driving") } footer: {
            Text("Ranked runs ignore this and use the same assists for everyone.")
        }
        Section {
            Picker("Steering style", selection: schemeBinding) {
                ForEach(schemeChoices, id: \.self) { Text(SteeringOptions.schemeName($0)).tag($0) }
            }
            .accessibilityLabel("Steering style")
            .accessibilityIdentifier("steeringSchemePicker")
            Picker("Steering sensitivity", selection: $settings.values.steeringPreset.sensitivity) {
                ForEach(sensitivityChoices, id: \.self) { Text(SteeringOptions.sensitivityName($0)).tag($0) }
            }
            .accessibilityLabel("Steering sensitivity")
            .accessibilityHint("Higher turns the wheel further for the same drag or tilt.")
            .accessibilityIdentifier("steeringSensitivityPicker")
        } header: { Text("Steering") } footer: {
            if !SteeringOptions.tiltAvailable { Text(SteeringOptions.tiltUnavailableNote) }
        }
        Section {
            Picker("Graphics quality", selection: graphicsBinding) {
                ForEach(GraphicsQuality.allCases, id: \.self) { Text(SteeringOptions.graphicsName($0)).tag($0) }
            }
            .accessibilityLabel("Graphics quality")
            .accessibilityHint("Automatic picks the best for this device and lowers it if the phone gets hot.")
            .accessibilityIdentifier("graphicsPicker")
        } header: { Text("Graphics") }
    }

    /// The tuning list, plus the saved value when it is not on it, so a Picker always has a matching row.
    private var schemeChoices: [String] {
        options.schemes.filter(SteeringOptions.supportedSchemes.contains)
    }
    /// Shows what the controls really use (a saved "tilt" reads as drag steering); only a change writes the save.
    private var schemeBinding: Binding<String> {
        Binding(get: { SteeringOptions.effectiveScheme(settings.values.steeringPreset.scheme) },
                set: { settings.values.steeringPreset.scheme = $0 })
    }
    private var sensitivityChoices: [Double] {
        Self.choices(options.sensitivities, including: settings.values.steeringPreset.sensitivity)
    }
    static func choices<T: Equatable>(_ list: [T], including value: T) -> [T] { list.contains(value) ? list : list + [value] }

    private var assistsBinding: Binding<DrivingAssists.Preset?> {
        Binding(get: { settings.values.assists.preset },
                set: { if let preset = $0 { settings.values.assists = preset.assists } })
    }

    private var graphicsBinding: Binding<GraphicsQuality> {
        Binding(get: { settings.values.graphicsQuality },
                set: { settings.values.graphicsQuality = $0; onGraphicsChange($0) })
    }
}
