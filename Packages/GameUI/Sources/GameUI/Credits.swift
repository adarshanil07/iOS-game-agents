// Owner: platform-ui-engineer. Credits text required by docs/SECURITY.md rule 5, shown on the splash
// and in Settings > About > Data licences.
import CoreContracts
import Foundation
import SwiftUI

/// Every credit line the player sees. Static rule 5 lines first, then each distinct line from the bundled
/// route files' `Provenance.attributions`.
public struct CreditsContent: Equatable, Sendable {
    public static let ogl = "Traffic sign images © Crown copyright. Contains public sector information licensed under the Open Government Licence v3.0."
    public static let fonts = "Sign lettering drawn from Aileron by Sora Sagano (CC0 1.0). Text uses the system font."
    public static let cameraNote = "Camera positions are illustrative and may not match real enforcement cameras."

    public var dataLines: [String]
    /// Route files whose credits could not be read. The other files' credits are still listed.
    public var unreadableFiles: [String]
    public init(routeAttributions: [String] = [], unreadableFiles: [String] = []) {
        self.unreadableFiles = unreadableFiles
        var lines = [Provenance.osmAttribution, Self.ogl, Self.fonts]
        for a in routeAttributions where !lines.contains(a) { lines.append(a) }
        dataLines = lines
    }

    /// Reads only `provenance` from each `*.route.json` in the folder. A missing folder throws (fails closed). A
    /// malformed file is skipped and named in `unreadableFiles`, so one bad file never hides the other credits.
    public static func load(routesFolder: URL) throws -> CreditsContent {
        struct Header: Decodable { let provenance: Provenance }
        let files = try FileManager.default.contentsOfDirectory(at: routesFolder, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasSuffix(".route.json") }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
        var all: [String] = []
        var failed: [String] = []
        for file in files {
            do {
                let header = try JSONDecoder().decode(Header.self, from: Data(contentsOf: file))
                all += header.provenance.attributions
            } catch {
                failed.append(file.lastPathComponent)
            }
        }
        return CreditsContent(routeAttributions: all, unreadableFiles: failed)
    }

    public static func loadFromBundle(_ bundle: Bundle = .main) throws -> CreditsContent {
        guard let base = bundle.resourceURL else { throw CocoaError(.fileNoSuchFile) }
        return try load(routesFolder: base.appending(path: "routes"))
    }
}

/// Loads credits off the main actor; falls back to the static lines when a route file cannot be read.
@MainActor @Observable
final class CreditsModel {
    private(set) var content = CreditsContent()
    private(set) var loadFailed = false
    func load() async {
        let result = await Task.detached { try? CreditsContent.loadFromBundle() }.value
        if let result { content = result; loadFailed = !result.unreadableFiles.isEmpty } else { loadFailed = true }
    }
}

struct CreditLines: View {
    let content: CreditsContent
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(content.dataLines, id: \.self) { line in
                Text(line).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("creditLine")
            }
        }
    }
}

/// Splash shown for at least 5 s (then it closes by itself) or until the player taps Continue.
/// It sits before the run starts, so it never covers gameplay.
struct CreditsSplash: View {
    let model: CreditsModel
    var onDone: () -> Void
    static let seconds = 5.0

    var body: some View {
        ZStack {
            LinearGradient(colors: [.indigo, .black], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
            VStack(spacing: 16) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        CreditLines(content: model.content)
                        if model.loadFailed {
                            Text("Some route credits could not be loaded.").foregroundStyle(.yellow)
                                .accessibilityIdentifier("creditsLoadFailed")
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .font(.footnote).foregroundStyle(.white)
                Button("Continue", action: onDone).buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("creditsContinue")
                    .accessibilityHint("Closes the credits and starts the game")
            }
            .padding(24)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Credits")
        .accessibilityIdentifier("creditsSplash")
        .task {
            // Debug builds only: UI tests pass `-holdSplash YES` so the 5 s auto-dismiss cannot remove the button
            // between a test's hittability query and its tap (T-113). Release always auto-dismisses.
            #if DEBUG
            if DebugLaunch.flag("-holdSplash") { return }
            #endif
            try? await Task.sleep(for: .seconds(Self.seconds))
            if !Task.isCancelled { onDone() }
        }
    }
}

/// Settings > About > Data licences.
struct DataLicencesView: View {
    @State private var model = CreditsModel()
    var body: some View {
        List {
            Section("Data licences") {
                CreditLines(content: model.content)
                if model.loadFailed {
                    Text("Some route credits could not be loaded.").foregroundStyle(.secondary)
                }
            }
            Section("Cameras") {
                Text(CreditsContent.cameraNote).accessibilityIdentifier("cameraNote")
            }
        }
        .navigationTitle("Data licences")
        .task { await model.load() }
    }
}
