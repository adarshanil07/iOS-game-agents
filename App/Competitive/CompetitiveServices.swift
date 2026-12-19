// Owner: platform-ui-engineer (code); technical-architect (the compile-gate rule, D-A08).
//
// RULE: every file in App/Competitive/ is wrapped in `#if !NINE_PLUS_BUILD ... #endif`, and this folder is
// the only place in the repo allowed to `import GameKit`. The 9+ build therefore compiles and links no Game
// Center code. QA checks the 9+ binary with `otool -L` (no GameKit) on every release candidate.
#if !NINE_PLUS_BUILD
import GameServices

/// Competitive services for the 13+ build. Slice: no Game Center yet, so leaderboards stay disabled.
/// The Game Center task replaces the body with a GameKit-backed `LeaderboardService` defined in this folder.
enum CompetitiveServices {
    static func leaderboards() -> any LeaderboardService { DisabledLeaderboards() }
}
#endif
