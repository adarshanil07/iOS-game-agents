---
name: quality-gate
description: Exact commands to build, test, launch and screenshot the game on the iOS simulator with short output. Use whenever you need to build, run tests, check warnings or capture a screenshot.
---

# Quality gate commands

## The gate (use this first)

```bash
scripts/gate.sh                 # build + all tests, prints only errors and a summary
SIM="iPhone 17" scripts/gate.sh # pick a simulator
SCHEME=MyGame scripts/gate.sh   # pick a scheme (default: from .gate-scheme or the first scheme)
```
Exit code 0 = pass. Full log path is printed at the end (in `build/logs/`). Never paste the full log into a reply.

## Running in parallel

Each parallel engineer works in its own git worktree, so `build/` (DerivedData and logs) is already separate. Use the simulator your brief names (`SIM="iPhone 17 Pro" scripts/gate.sh`) so two test runs never share a simulator. A fresh worktree's first build is slow; that's expected.

## Faster loops while coding

```bash
swift test --package-path Packages/GameCore                     # pure logic, runs on the Mac, seconds
swift test --package-path Packages/GameCore --filter MovementTests
```
`GameCore` must stay free of iOS-only imports so this keeps working.

## MCP tools (when connected)

- **xcode** (Xcode's own MCP, `xcrun mcpbridge`; Xcode must be open with the project): build, Apple documentation search, Preview capture.
- **XcodeBuildMCP**: simulator build, test, run, logs. List its tools with `xcodebuildmcp tools` if unsure of names.
Prefer these when available; fall back to the commands here.

## Launch and screenshot

```bash
xcrun simctl boot "iPhone 17" 2>/dev/null; open -a Simulator
APP=$(find build/DerivedData -name '*.app' -path '*iphonesimulator*' | head -1)
xcrun simctl install booted "$APP"
xcrun simctl launch booted <bundle-id>
sleep 3; xcrun simctl io booted screenshot docs/reports/screens/<task-id>.png
```
Look at the screenshot (Read the PNG) before calling a visual task done.

## Recent logs from the running app

```bash
xcrun simctl spawn booted log show --last 2m --predicate 'process == "<AppName>"' --style compact | tail -40
```

## Rules

- Zero warnings: the project treats warnings as errors.
- A test that fails is fixed in the code, never deleted, skipped or loosened.
- If a gate passed and no file changed since, don't run it again.
