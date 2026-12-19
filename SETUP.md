# Setup guide: your iOS game agent team

This guide takes you from a fresh Mac to the agent team working on your first game. Do the steps in order. Each step ends with a **Check** so you know it worked before you move on.

Plan for about an hour, most of it spent waiting for Xcode to download.

---

## What you need

| Item | Why | Cost |
|---|---|---|
| A Mac (Apple silicon recommended) | iOS apps can only be built on macOS | — |
| Xcode 26.3 or newer | Builds the game and runs the iPhone simulator. 26.3 is the first version that lets Claude use Xcode's own tools | Free |
| A Claude plan with Claude Code (Pro, Max or higher) | Runs the agents | Your subscription |
| A GitHub account | Stores the team and each game | Free |
| Apple Developer Program | Only needed later, to test on a real iPhone, use TestFlight, or publish | US$99/year |

---

## How the pieces fit

- **`iOS-game-agents`** (this repo) is the **team template**. It holds the 16 agents, the rules and the scripts. It contains no game.
- **Each game gets its own repo**, created from this template. The agents work inside the game repo, on your Mac.
- You talk to the **Producer**. It plans the work and calls the other agents for you.

---

## Step 1. Install Xcode

1. Open the **App Store** on your Mac, search for **Xcode** and install it. It's a large download.
2. Open Xcode once. Accept the licence, and when it asks which platforms to install, tick **iOS**. If it doesn't ask, go to **Xcode › Settings › Components** and install the latest iOS simulator.
3. Open **Terminal** (press Cmd+Space, type Terminal, press Enter) and run:
   ```bash
   sudo xcode-select -s /Applications/Xcode.app
   xcodebuild -version
   xcrun simctl list devices available | grep iPhone
   ```

**Check:** the second command prints `Xcode 26.3` or higher, and the third lists at least one iPhone simulator. Remember one of those names, for example `iPhone 17`.

## Step 2. Install Homebrew, Node.js and the GitHub CLI

These are small helper tools. Homebrew installs the others. Node.js runs the XcodeBuildMCP tool that lets agents build and test, and the GitHub CLI makes signing in to GitHub easy.

```bash
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
```
When it finishes, it prints 1 or 2 commands under **Next steps**. Copy and run them so `brew` works in Terminal. Then run:
```bash
brew install node gh
gh auth login
```
For `gh auth login`, choose **GitHub.com**, then **HTTPS**, then **Login with a web browser**, and follow the prompts.

**Check:** `node --version` prints v18 or higher, and `gh auth status` says you're logged in.

## Step 3. Install Claude Code

```bash
curl -fsSL https://claude.ai/install.sh | bash
```
Close Terminal, open a new window, and run:
```bash
claude --version
claude
```
If Terminal says `command not found: claude`, the installer's folder isn't on your PATH yet. Fix it once with:
```bash
echo 'export PATH="$HOME/.local/bin:$PATH"' >> ~/.zshrc
source ~/.zshrc
```

The first time you run `claude`, it opens your browser so you can sign in with your Claude account. When you're signed in, type `/exit` to leave.

**Check:** `claude --version` prints a version number, and `claude doctor` shows no errors.

> You'd rather not use Terminal? The Claude desktop app has Claude Code built in. Open the game folder there instead of running `claude`. The team works the same way.

## Step 4. Allow Claude to use Xcode

1. Open Xcode and go to **Xcode › Settings › Intelligence**.
2. Under **Model Context Protocol**, set **Allow External Agents to Use Xcode Tools** to **While Xcode is Open**.

This lets the agents use Xcode itself to build, search Apple's documentation and capture SwiftUI previews. Xcode shows an alert each time an agent connects, so you can always see when one is working.

## Step 5. Create your game's repo from the template

1. On GitHub, open **adarshanil07/iOS-game-agents**.
   - First time only: go to **Settings › General** and tick **Template repository**. Without it, the next button won't appear.
2. Click **Use this template**, then **Create a new repository**.
3. Name it after your game (for example `my-first-game`), set it to **Private**, and click **Create repository**.
4. In Terminal, download it to your Mac:
   ```bash
   mkdir -p ~/Developer && cd ~/Developer
   gh repo clone adarshanil07/my-first-game
   cd my-first-game
   ```

**Check:** `ls -a` shows `CLAUDE.md`, `SETUP.md`, `.claude`, `.mcp.json` and `scripts`.

## Step 6. Start the team

From inside the game folder, run:
```bash
claude
```
1. Claude Code will ask whether to trust this folder. Say **yes**.
2. It will ask whether to enable the project's MCP servers, **xcode** and **XcodeBuildMCP**. Say **yes** to both.
3. Look at the header at the top of the session. It should show **@producer**, which means the Producer is leading.
4. To see the team, exit with `/exit` and run `ls .claude/agents` in Terminal. It should list 16 files: producer, game-designer, technical-architect, gameplay-engineer, platform-ui-engineer, qa-engineer, code-reviewer, build-runner, monetization-strategist, security-compliance, playtester-balancer, art-audio, performance-engineer, release-manager, app-review-preflight and growth-liveops. (Newer Claude Code versions have removed the `/agents` command. The agents are just these files.) You can also ask the Producer: *Which agents can you call?*
5. Type `/mcp`. Both servers should be listed. Until the game's Xcode project exists and is open in Xcode, **xcode** may show as not connected. That's expected at this point.

**Check:** the header shows **@producer** and `.claude/agents` holds 16 files. The Producer is the lead because `.claude/settings.json` sets it.

If your simulator isn't called `iPhone 17`, tell the Producer its name (from Step 1) so the build script uses the right one.

## Step 7. Give it your game idea

Type something like:

> Here's my game idea: <describe it in a few sentences: what the player does, the mood, any games it feels like>. It's a 3D iPhone game. Start Milestone 0.

What happens next:
1. The **Game Designer** writes `docs/GDD.md` and the **Monetization Strategist** writes `docs/MONETIZATION.md`. The Producer asks you to approve both. Read them and ask for changes as many times as you like.
2. The **Technical Architect** creates the Xcode project, the modules and a starter app that launches. **Security & Compliance** reviews it, then you approve it.
3. Once the architect has created the Xcode project, **open the project in Xcode** and leave Xcode running. That connects the agents to Xcode's tools.
4. The team builds the **vertical slice**: the smallest version of the game you can play from start to game over. After that it adds one milestone at a time.

## Step 8. Your part, day to day

- **Approve the checkpoints:** the design doc, the monetization plan, the architecture, and any App Store submission. Nothing is uploaded, bought or published without your yes.
- **Play each milestone.** In Xcode, pick an iPhone simulator at the top and press **Cmd+R**. Screenshots the agents took are saved in `docs/reports/screens/`.
- **Permission prompts.** Claude Code asks before it edits files or runs commands. Once you trust the flow, press **Shift+Tab** to switch to auto-accepting file edits. Don't use the "bypass permissions" mode.
- **Progress** is in `docs/TASKS.md`, and the reports are in `docs/reports/`. The team commits to git after each finished task. Run `git push` whenever you want a backup on GitHub, or ask the Producer to do it.

## Step 9. When you want to test on your iPhone or publish

1. Join the Apple Developer Program at developer.apple.com.
2. In Xcode, select the app target, open **Signing & Capabilities**, and choose your team.
3. Ask the Producer to prepare a TestFlight build. The **Release Manager** prepares everything, then asks for your go-ahead before anything is uploaded.

---

## Troubleshooting

| Problem | Fix |
|---|---|
| `claude: command not found` | Run the two PATH commands in Step 3, or open a new Terminal window. If it still fails, run `claude doctor`. |
| `xcodebuild` says it requires Xcode | Run `sudo xcode-select -s /Applications/Xcode.app` |
| The build script can't find the simulator | Run `xcrun simctl list devices available` and tell the Producer the exact name. |
| `/mcp` shows xcode failed | Open the game's project in Xcode, check Step 4, then restart `claude`. |
| `/mcp` shows XcodeBuildMCP failed | Check `node --version` is 18+. The tool is downloaded the first time, so it needs internet. |
| You hit usage limits quickly | Ask the Producer to keep tasks small. The Opus agents (producer, designer, architect, security) cost the most, so avoid sending them routine work. |

## What's inside this repo

| Path | What it is |
|---|---|
| `CLAUDE.md` | The team rulebook that every agent reads: stack, file ownership, the quality gate and token rules |
| `.claude/agents/` | The 16 agents, one file each |
| `.claude/skills/` | Shared know-how agents load only when needed: build commands, RealityKit patterns, Swift 6 concurrency |
| `.claude/settings.json` | Makes the Producer the lead and pre-approves safe commands |
| `.mcp.json` | Connects Xcode's tools and XcodeBuildMCP |
| `scripts/gate.sh` | Builds and tests, then prints only the errors |
| `docs/` | Task board, templates, credits, security notes and reports |
