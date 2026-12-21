// Owner: gameplay-engineer. DEBUG-only: `-lookDrive YES` hosts an autopilot run with no HUD in a window above the app, for T-107 screenshots.
#if DEBUG
import Foundation

@MainActor
enum LookDebug {
    static func presentDriveIfRequested() {
        #if canImport(UIKit)
        guard UserDefaults.standard.bool(forKey: "lookDrive") else { return }
        DebugFullscreenWindow.present(DriveDebugView())
        #endif
    }
}
#endif
