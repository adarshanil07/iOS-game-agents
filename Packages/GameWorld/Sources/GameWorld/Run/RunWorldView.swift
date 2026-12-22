// Owner: gameplay-engineer. The 3D view of a run: hosts the session's entities and drives its frame loop.
import RealityKit
import SwiftUI

public struct RunWorldView: View {
    private let session: RunSession
    private let reduceMotionOverride: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var updateSub: EventSubscription?
    @State private var lookTask: Task<Void, Never>?

    /// `reduceMotion` forces reduced motion on; the effective value is this OR the system setting.
    public init(session: RunSession, reduceMotion: Bool = false) {
        self.session = session
        self.reduceMotionOverride = reduceMotion
    }

    public var body: some View {
        RealityView { content in
            content.camera = .virtual
            content.add(session.root)
            // Sun, sky paint and haze now (no pop); the sky light swaps in when it has loaded.
            WorldLook.attachLook(to: session.root)
            session.reapplyQuality()
            lookTask?.cancel()
            let root = session.root
            lookTask = Task { await WorldLook.attachEnvironment(to: root) }
            // The subscription lives as long as this view's state; the session is owned by the caller.
            updateSub = content.subscribe(to: SceneEvents.Update.self) { event in
                session.frame(deltaTime: event.deltaTime)
            }
        }
        .ignoresSafeArea()
        .onChange(of: reduceMotion || reduceMotionOverride, initial: true) { _, value in session.reduceMotion = value }
        .accessibilityIdentifier("gameWorld")
        .onDisappear { lookTask?.cancel(); lookTask = nil }
        #if DEBUG
        .onAppear { DebugLaunch.presentPreviewIfRequested() }
        #endif
    }
}
