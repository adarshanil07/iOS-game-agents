// Owner: gameplay-engineer. The 3D view of a run: hosts the session's entities and drives its frame loop.
import RealityKit
import SwiftUI

public struct RunWorldView: View {
    private let session: RunSession
    private let reduceMotionOverride: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var updateSub: EventSubscription?

    /// `reduceMotion` forces reduced motion on; the effective value is this OR the system setting.
    public init(session: RunSession, reduceMotion: Bool = false) {
        self.session = session
        self.reduceMotionOverride = reduceMotion
    }

    public var body: some View {
        RealityView { content in
            content.camera = .virtual
            content.add(session.root)
            Task { await WorldLook.attach(to: session.root) }
            // The subscription lives as long as this view's state; the session is owned by the caller.
            updateSub = content.subscribe(to: SceneEvents.Update.self) { event in
                session.frame(deltaTime: event.deltaTime)
            }
        }
        .ignoresSafeArea()
        .onChange(of: reduceMotion || reduceMotionOverride, initial: true) { _, value in session.reduceMotion = value }
        .accessibilityIdentifier("gameWorld")
        #if DEBUG
        .onAppear { DebugLaunch.presentPreviewIfRequested() }
        #endif
    }
}
