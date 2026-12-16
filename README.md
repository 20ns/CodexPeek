<p align="center">
  <img src="AppResources/AppLogo.svg" alt="FuelPeek icon" width="112">
</p>

<h1 align="center">FuelPeek</h1>

<p align="center">
  Your Codex, Claude Code and Antigravity limits in the macOS menu bar.<br>
  See how much of each 5-hour and weekly window is left, when it resets, and what your usage would cost at API prices.
</p>

<p align="center"><sub>Formerly CodexPeek.</sub></p>

<p align="center">
  <a href="https://github.com/20ns/FuelPeek/releases/latest/download/FuelPeek.dmg"><b>Download for macOS</b></a> ·
  <a href="#install">Install</a> ·
  <a href="#how-it-compares">Compare</a> ·
  <a href="Docs/USAGE.md">How the numbers work</a>
</p>

<p align="center">
  <a href="https://github.com/20ns/FuelPeek/releases/latest"><img src="https://img.shields.io/github/v/release/20ns/FuelPeek?label=release" alt="Latest release"></a>
  <img src="https://img.shields.io/badge/macOS-14%2B-black" alt="macOS 14 or later">
  <img src="https://img.shields.io/badge/Apple%20Silicon%20%2B%20Intel-universal-black" alt="Universal binary">
  <a href="LICENSE"><img src="https://img.shields.io/github/license/20ns/FuelPeek" alt="MIT licence"></a>
  <a href="https://github.com/20ns/FuelPeek/actions/workflows/ci.yml"><img src="https://github.com/20ns/FuelPeek/actions/workflows/ci.yml/badge.svg" alt="Build and self-tests"></a>
</p>

<p align="center">
  <img src="Docs/Images/main.png" alt="FuelPeek's All view: 5-hour and weekly bars for Codex, Claude Code and Antigravity, with plan badges, reset countdowns and API-equivalent cost" width="346">
  <img src="Docs/Images/codex.png" alt="FuelPeek's Codex tab: account, 5-hour and weekly windows with reset times and pace, and 7-day, 30-day and all-time estimates" width="346">
</p>

## Why FuelPeek

If you pay for ChatGPT, Claude or Google AI plans and code with their agents, you keep running into the same questions. How close am I to the weekly limit? When does the 5-hour window reset? Can I start a long task now, or should I switch tools?

FuelPeek answers them from the menu bar.

- **Nothing to set up.** It reuses the logins your CLIs already have. No API keys, no browser cookies, no Full Disk Access.
- **All three agents in one place.** Codex, Claude Code and Antigravity sit side by side, including per-model limits like Claude's Fable and Antigravity's Gemini Argon.
- **A pace mark on weekly bars.** If your usage is left of the mark, you can afford to go faster before the reset.
- **What your plan is worth.** Usage History charts tokens and API-equivalent dollars per model over 7 days, 30 days or everything in your local logs.
- **Small and private.** Native Swift and SwiftUI, no third-party dependencies, no analytics. Everything is read and computed on your Mac.

## What you can see

- **Codex.** 5-hour and weekly usage, reset countdowns, Spark limits when available, plan, and switching between several Codex accounts.
- **Claude Code.** 5-hour and weekly usage, plan (Pro, Max 5x, Max 20x), and per-model weekly limits.
- **Antigravity.** 5-hour and weekly quota for Gemini and Claude / GPT models, the separate Gemini Argon limit, and your Google AI plan.
- **Menu-bar icon.** A gauge for the service you pick as primary.
- **Usage History.** Stacked daily charts by service, every model's token count and estimated cost, and Codex, Claude Code, Antigravity or combined views.

Limits refresh every five minutes, and the refresh button in the menu updates them immediately.

<p align="center">
  <img src="Docs/Images/history.png" alt="FuelPeek's Usage History window: API-equivalent value for the last 7 days, a stacked daily chart by service, cost by model, and a cost breakdown with prompt cache savings" width="720">
</p>

## Install

With [Homebrew](https://brew.sh):

```sh
brew install --cask 20ns/tap/fuelpeek
```

Or download it yourself:

1. [Download FuelPeek.dmg](https://github.com/20ns/FuelPeek/releases/latest/download/FuelPeek.dmg) and drag FuelPeek into Applications.
2. Open it. FuelPeek isn't notarized yet, so macOS blocks the first launch.
3. Open **System Settings → Privacy & Security**, scroll down and click **Open Anyway** next to FuelPeek. You only do this once.

Coming from CodexPeek? Quit it and delete `CodexPeek.app` from Applications. FuelPeek keeps your settings and accounts. Turn Launch at Login on again if you used it.

The Homebrew install skips that prompt. For a manual download, this also does the same as step 3:

```sh
xattr -dr com.apple.quarantine /Applications/FuelPeek.app
```

FuelPeek lives in the menu bar and has no Dock icon. On first launch it turns on the services it finds on your Mac, or all three if it finds none. The settings button at the bottom of the menu changes which services show, which one drives the menu-bar icon, and Launch at Login.

### What each service needs

| Service | Needs |
| --- | --- |
| Codex | The [Codex CLI](https://github.com/openai/codex), signed in with `codex login` |
| Claude Code | [Claude Code](https://claude.com/claude-code), signed in |
| Antigravity | The `agy` CLI, signed in |

The first time FuelPeek reads your Claude Code login, macOS asks whether it may use the `Claude Code-credentials` Keychain item. Choose Always Allow so it doesn't ask again.

Codex compresses older session logs. To include them in Usage History, install `zstd` (`brew install zstd`).

If FuelPeek can't find `codex`, start it with `CODEX_CLI_PATH=/path/to/codex`.

## How it compares

There are good tools in this space already. FuelPeek is the focused one: three agents, live limits, and cost history, with nothing to configure. Here's an honest look as of December 2026.

| | FuelPeek | [CodexBar](https://github.com/steipete/CodexBar) | [ClaudeBar](https://github.com/tddworks/ClaudeBar) | [Claude Usage Tracker](https://github.com/hamed-elfayome/Claude-Usage-Tracker) | [ccusage](https://github.com/ccusage/ccusage) |
| --- | --- | --- | --- | --- | --- |
| What it tracks | Codex, Claude Code, Antigravity | 100+ providers | About 30 providers | Claude, Codex | Local logs from about 20 CLIs |
| Live 5-hour and weekly limits | Yes | Yes | Yes | Yes | No, estimates from logs |
| Token and dollar history per model | Charts for all three services | Cost scans for Codex and Claude | Daily cost cards, mostly Claude | API spend charts | Tables |
| Browser cookies or API keys | Never | Optional, needed for some providers | Some providers | Optional | No |
| App | macOS 14+ menu bar | macOS 14+ menu bar, Linux | macOS 15+ menu bar | macOS 13+ menu bar | CLI |
| Install | Homebrew, DMG | Homebrew, DMG | Homebrew, DMG | Homebrew, zip, Nix | `npx` |
| Notarized builds | Not yet | Yes | Yes | Yes | n/a |
| Licence | MIT | MIT | Apache-2.0 | MIT | MIT |

**Pick CodexBar or ClaudeBar** if you use many providers, or want notifications, widgets, auto-updates and notarized builds. Both are mature and well maintained.

**Pick ccusage** if you want scriptable reports in the terminal.

**Pick FuelPeek** if Codex, Claude Code and Antigravity are what you use, and you want their real limits and a per-model cost history in a small native app that never asks for a key or a cookie.

## Where the data comes from

- **Codex limits.** FuelPeek starts `codex app-server` for each refresh, reads your account and rate-limit windows, and stops it. If that fails, it falls back to local session data and marks the result as an estimate.
- **Claude limits.** Fetched from Anthropic's usage endpoint with the credentials Claude Code already saved. Credentials stay in memory and go only to Anthropic. The endpoint isn't a documented public API, so a change on Anthropic's side may need an app update.
- **Antigravity limits.** Read from `agy /usage`, which uses no tokens. FuelPeek runs it only after local Antigravity activity, after a quota reset, or once an hour.
- **History and costs.** Parsed from local session logs. Prices come from a built-in table, updated daily from [LiteLLM's public price list](https://github.com/BerriAI/litellm). Dollar amounts estimate API-equivalent value, not your subscription bill.

[How the numbers work](Docs/USAGE.md) covers accounts, credentials, refresh timing, pricing caveats and the optional Claude status-line bridge.

## Build from source

You need macOS 14 or later and a Swift 6 toolchain (Xcode or the Command Line Tools).

```sh
git clone https://github.com/20ns/FuelPeek.git
cd FuelPeek
./Scripts/build_app.sh
open .build/FuelPeek.app
```

Run the checks:

```sh
swift run FuelPeek --self-test
./Scripts/check_auth_watcher.sh
./Scripts/check_refresh_cadence.sh
```

`./Scripts/build_release.sh` runs the self-test and writes `dist/FuelPeek.zip` and `dist/FuelPeek.dmg`. Pushing a version bump to `main` publishes a GitHub release automatically. See the [release checklist](Docs/RELEASE.md).

## Contributing

Bug reports and pull requests are welcome. Please include your macOS version and steps to reproduce, and remove account details and tokens from anything you share. Keep pull requests small, reuse native controls and existing helpers, avoid new dependencies, and run the checks above first.

## Licence

[MIT](LICENSE)
