// Owner: gameplay-engineer. The 3D view of a run: hosts the session's entities and drives its frame loop.
import RealityKit
import SwiftUI

public struct RunWorldView: View {
    private let session: RunSession
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var updateSub: EventSubscription?

    public init(session: RunSession) { self.session = session }

    public var body: some View {
        RealityView { content in
            content.camera = .virtual
            content.add(session.root)
            // The subscription lives as long as this view's state; the session is owned by the caller.
            updateSub = content.subscribe(to: SceneEvents.Update.self) { event in
                session.frame(deltaTime: event.deltaTime)
            }
        }
        .ignoresSafeArea()
        .onChange(of: reduceMotion, initial: true) { _, value in session.reduceMotion = value }
        .accessibilityIdentifier("gameWorld")
    }
}
