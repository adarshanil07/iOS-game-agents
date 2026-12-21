// Owner: platform-ui-engineer. Driving assists, steering and graphics rows for the Settings form (T-104).
import CoreContracts
import SwiftUI

/// Form sections; every change writes `settings.values`, which the model saves through the one `SaveOwner`.
/// `onGraphicsChange` lets the host push the new quality to a live session (QualityApplier).
struct GameplaySettingsSections: View {
    @Bindable var settings: SettingsModel
    var options: SteeringOptions = .fallback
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
        Section("Steering") {
            Picker("Steering style", selection: $settings.values.steeringPreset.scheme) {
                ForEach(options.schemes, id: \.self) { Text(SteeringOptions.schemeName($0)).tag($0) }
            }
            .accessibilityLabel("Steering style")
            .accessibilityIdentifier("steeringSchemePicker")
            Picker("Steering sensitivity", selection: $settings.values.steeringPreset.sensitivity) {
                ForEach(options.sensitivities, id: \.self) { Text(SteeringOptions.sensitivityName($0)).tag($0) }
            }
            .accessibilityLabel("Steering sensitivity")
            .accessibilityHint("Higher turns the wheel further for the same drag or tilt.")
            .accessibilityIdentifier("steeringSensitivityPicker")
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

    private var assistsBinding: Binding<DrivingAssists.Preset?> {
        Binding(get: { settings.values.assists.preset },
                set: { if let preset = $0 { settings.values.assists = preset.assists } })
    }

    private var graphicsBinding: Binding<GraphicsQuality> {
        Binding(get: { settings.values.graphicsQuality },
                set: { settings.values.graphicsQuality = $0; onGraphicsChange($0) })
    }
}
