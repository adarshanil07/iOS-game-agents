// Owner: platform-ui-engineer. Starter from T-003: the empty world with a small title overlay.
import GameWorld
import SwiftUI

public struct RootView: View {
    private let services: AppServices

    public init(services: AppServices) { self.services = services }

    public var body: some View {
        ZStack(alignment: .topLeading) {
            GameWorldView()
            Text("Slip Away · prototype")
                .font(.headline)
                .padding(8)
                .background(.thinMaterial, in: .rect(cornerRadius: 8))
                .padding()
                .accessibilityIdentifier("rootTitle")
        }
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
    }
}
