// Owner: platform-ui-engineer. Countdown, pause, settings, results and the temporary menu (GDD 4.8, 9.1).
import CoreContracts
import GameServices
import SwiftUI

struct CountdownView: View {
    let model: RunViewModel
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    var body: some View {
        let reduce = model.settings.reduceMotion(system: systemReduceMotion)
        Group {
            if let n = model.countdownNumber {
                Text("\(n)").id(n)
                    .accessibilityLabel("Countdown \(n)")
            } else if model.showsGo {
                Text("GO!").accessibilityLabel("Go")
            }
        }
        .font(.system(size: 120, weight: .black, design: .rounded))
        .foregroundStyle(.white)
        .shadow(color: .black, radius: 0, x: 3, y: 3)
        .transition(reduce ? .opacity : .scale.combined(with: .opacity))
        .animation(reduce ? nil : .bouncy, value: model.countdownNumber)
        .allowsHitTesting(false)
        .accessibilityIdentifier("countdown")
    }
}

struct PauseView: View {
    let model: RunViewModel
    var onRestart: () -> Void
    @State private var confirmQuit = false
    private var buttons: [AnyView] {
        [AnyView(PanelButton("Resume", icon: "play.fill", id: "resume") { model.resume() }),
         AnyView(PanelButton("Restart", icon: "arrow.clockwise", id: "restart") { onRestart() }),
         AnyView(PanelButton("Reset car", icon: "arrow.counterclockwise", id: "resetCar") { model.resume(); model.tapReset() }),
         AnyView(PanelButton("Settings", icon: "gearshape.fill", id: "settings") { model.showSettings = true }),
         AnyView(PanelButton("Quit", icon: "xmark.circle.fill", id: "quit", role: .destructive) { confirmQuit = true })]
    }
    private func panel(columns: Int) -> some View {
        VStack(spacing: 8) {
            Text("Paused").font(.title.bold()).foregroundStyle(.white)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: columns), spacing: 8) {
                ForEach(buttons.indices, id: \.self) { buttons[$0] }
            }
        }
        .padding(16)
        .frame(maxWidth: columns == 1 ? 360 : 640)
        .background(.regularMaterial, in: .rect(cornerRadius: 24))
    }
    var body: some View {
        ZStack {
            Color.black.opacity(0.6).ignoresSafeArea()
            // Landscape phones are short: the panel scrolls when it does not fit (or at large text sizes).
            // One column when tall, two when short, scrolling when even that does not fit.
            ViewThatFits(in: .vertical) {
                panel(columns: 1)
                panel(columns: 2)
                ScrollView { panel(columns: 2) }.scrollBounceBehavior(.basedOnSize)
            }
            .padding(.vertical, 8)
        }
        .confirmationDialog("Quit this run? Nothing is paid.", isPresented: $confirmQuit, titleVisibility: .visible) {
            Button("Quit run", role: .destructive) { model.quit() }
            Button("Keep driving", role: .cancel) {}
        }
        .sheet(isPresented: Bindable(model).showSettings) { SettingsView(settings: model.settings, tuning: model.tuning) }
        .accessibilityIdentifier("pauseMenu")
    }
}

struct PanelButton: View {
    var title: String
    var icon: String
    var id: String
    var role: ButtonRole?
    var action: () -> Void
    init(_ title: String, icon: String, id: String, role: ButtonRole? = nil, action: @escaping () -> Void) {
        self.title = title; self.icon = icon; self.id = id; self.role = role; self.action = action
    }
    var body: some View {
        Button(role: role, action: action) {
            Label(title, systemImage: icon).font(.title3.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 44)
        }
        .buttonStyle(.borderedProminent)
        .tint(role == .destructive ? .red : .accentColor)
        .accessibilityIdentifier(id)
    }
}

struct SettingsView: View {
    @Bindable var settings: SettingsModel
    let tuning: UITuning
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("Accessibility") {
                    Toggle("Reduce Motion", isOn: $settings.values.reduceMotion).accessibilityIdentifier("reduceMotionToggle")
                    Picker("Colour-blind HUD", selection: $settings.values.colourBlindMode) {
                        ForEach(tuning.hud.colourBlindModes, id: \.self) { Text(Self.modeName($0)).tag($0) }
                    }
                    .accessibilityIdentifier("colourBlindPicker")
                    Picker("Control size", selection: $settings.values.controlScale) {
                        ForEach(tuning.controls.pedals.sizeScaleOptions, id: \.self) { Text(Self.scaleName($0)).tag($0) }
                    }
                    .accessibilityIdentifier("controlSizePicker")
                }
                GameplaySettingsSections(settings: settings)
                Section("Feedback") {
                    Toggle("Haptics", isOn: $settings.values.hapticsEnabled).accessibilityIdentifier("hapticsToggle")
                }
                Section("About") {
                    NavigationLink("Data licences") { DataLicencesView() }.accessibilityIdentifier("dataLicences")
                    Text(CreditsContent.cameraNote).font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Settings")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }

    static func modeName(_ id: String) -> String {
        switch id {
        case "off": "Off"
        case "protanopia": "Protanopia (red-weak)"
        case "deuteranopia": "Deuteranopia (green-weak)"
        case "tritanopia": "Tritanopia (blue-weak)"
        default: id.capitalized
        }
    }
    static func scaleName(_ s: Double) -> String { "\(Int((s * 100).rounded()))%" }
}

struct ResultsView: View {
    let result: RunResult
    let summary: RunSummary?
    let palette: HUDPalette
    var reduceMotion = false
    var onNext: () -> Void
    var onAgain: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.7).ignoresSafeArea()
            HStack(alignment: .top, spacing: 28) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(HUDFormatting.outcomeTitle(result.outcome)).font(.title.bold())
                    Text(HUDFormatting.resultTime(result.finalSeconds)).font(.system(size: 54, weight: .heavy, design: .rounded))
                        .monospacedDigit().accessibilityLabel("Final time \(HUDFormatting.resultTime(result.finalSeconds))")
                    row("Driving time", HUDFormatting.resultTime(result.drivenSeconds))
                    ForEach(Array(result.penalties.enumerated()), id: \.offset) { _, p in
                        row(HUDFormatting.penaltyName(p), HUDFormatting.penalties(p.timeSeconds) ?? "")
                    }
                    if result.penalties.isEmpty { row("Penalties", "None") }
                }
                VStack(alignment: .leading, spacing: 12) {
                    row("Points", HUDFormatting.points(result.points))
                    HStack {
                        Label("Coins", systemImage: "circle.hexagongrid.fill")
                        Spacer(minLength: 20)
                        Text("+\(summary?.coinsGained ?? result.coinsEarned)").bold().monospacedDigit()
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("coinsRow")
                    if let summary {
                        if let best = summary.bestSeconds {
                            row(summary.isNewBest ? "New best!" : "Best", HUDFormatting.resultTime(best))
                                .scaleEffect(summary.isNewBest && !reduceMotion && !entered ? 1.5 : 1)
                                .opacity(summary.isNewBest && !entered ? 0 : 1)
                                .animation(reduceMotion ? .easeIn(duration: 0.2).delay(0.5) : .spring(duration: 0.4, bounce: 0.5).delay(0.5),
                                           value: entered)
                                .accessibilityIdentifier("bestRow")
                        }
                        if summary.notCounted {
                            Text("This run was not counted.").font(.footnote).foregroundStyle(.white.opacity(0.75))
                                .accessibilityIdentifier("notCounted")
                        }
                    }
                    HStack(spacing: 8) {
                        Image(systemName: result.medal == nil ? "xmark.circle" : "medal.fill").font(.title)
                            .foregroundStyle(medalColour)
                            .rotationEffect(.degrees(reduceMotion || entered ? 0 : -200))
                            .scaleEffect(reduceMotion || entered ? 1 : 0.2)
                        Text(HUDFormatting.medalName(result.medal)).font(.title2.bold())
                    }
                    .opacity(result.medal == nil || entered ? 1 : 0)
                    .animation(reduceMotion ? .easeIn(duration: 0.2).delay(0.3) : .spring(duration: 0.5, bounce: 0.4).delay(0.3), value: entered)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("medalRow")
                    HStack {
                        Button("Drive again", action: onAgain).buttonStyle(.bordered).accessibilityIdentifier("driveAgain")
                        Button("Next", action: onNext).buttonStyle(.borderedProminent).accessibilityIdentifier("next")
                    }
                    .controlSize(.large)
                }
                .frame(minWidth: 220)
            }
            .foregroundStyle(.white)
            .padding(28)
            .background(.regularMaterial.opacity(0.9), in: .rect(cornerRadius: 24))
            .environment(\.colorScheme, .dark)
            .padding()
        }
        .accessibilityIdentifier("results")
        .onAppear { entered = true }
    }
    @State private var entered = false

    private var medalColour: Color {
        switch result.medal {
        case .gold: Color(red: 1, green: 0.8, blue: 0.2)
        case .silver: Color(white: 0.85)
        case .bronze: Color(red: 0.8, green: 0.5, blue: 0.2)
        case nil: .secondary
        }
    }

    private func row(_ label: String, _ value: String) -> some View {
        HStack { Text(label); Spacer(minLength: 20); Text(value).monospacedDigit().bold() }
            .accessibilityElement(children: .combine)
    }
}

/// Stand-in for the main menu until a later task: one button into the Time Trial, plus settings.
struct MenuView: View {
    let settings: SettingsModel
    let tuning: UITuning
    let owner: SaveOwner
    let section: SectionID
    var onPlay: () -> Void
    @State private var showSettings = false

    private var bestSeconds: Double? {
        owner.save.bests.first { $0.section == section && $0.mode == .timeTrial && !$0.ranked }?.bestFinalSeconds
    }

    var body: some View {
        ZStack {
            LinearGradient(colors: [.indigo, .black], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
            ScrollView {
                VStack(spacing: 16) {
                    // Working title: internal build label only, not for public use.
                    Text("Slip Away").font(.system(size: 44, weight: .black, design: .rounded)).foregroundStyle(.white)
                    Text("Internal build").font(.footnote).foregroundStyle(.white.opacity(0.7))
                    HStack(spacing: 24) {
                        Label("\(owner.save.coins)", systemImage: "circle.hexagongrid.fill")
                            .accessibilityLabel("Coins \(owner.save.coins)").accessibilityIdentifier("menuCoins")
                        Label(bestSeconds.map(HUDFormatting.resultTime) ?? "No best yet", systemImage: "stopwatch")
                            .accessibilityLabel(bestSeconds.map { "Best time \(HUDFormatting.resultTime($0))" } ?? "No best time yet")
                            .accessibilityIdentifier("menuBest")
                    }
                    .font(.headline.monospacedDigit()).foregroundStyle(.white)
                    if !owner.repairedFields.isEmpty {
                        Notice(text: "Some progress could not be read and was reset.", id: "repairNotice") { owner.dismissRepairNotice() }
                    }
                    if owner.writeFailed {
                        Notice(text: "Progress could not be saved. The game will try again the next time something changes.", id: "saveNotice", dismiss: nil)
                    }
                    PanelButton("Time Trial", icon: "stopwatch.fill", id: "play", action: onPlay).frame(maxWidth: 320)
                    PanelButton("Settings", icon: "gearshape.fill", id: "menuSettings") { showSettings = true }.frame(maxWidth: 320)
                }
                .padding()
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .sheet(isPresented: $showSettings) { SettingsView(settings: settings, tuning: tuning) }
        .accessibilityIdentifier("menu")
    }
}

private struct Notice: View {
    var text: String
    var id: String
    var dismiss: (() -> Void)?
    var body: some View {
        HStack {
            Image(systemName: "info.circle.fill").accessibilityHidden(true)
            Text(text).font(.footnote)
            if let dismiss { Button("OK", action: dismiss).buttonStyle(.bordered).accessibilityIdentifier("\(id)Dismiss") }
        }
        .foregroundStyle(.white).padding(10)
        .background(.white.opacity(0.15), in: .rect(cornerRadius: 12))
        .accessibilityElement(children: .contain).accessibilityIdentifier(id)
    }
}
