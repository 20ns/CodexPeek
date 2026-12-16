# Release Notes

## 1.1.2

- Show the Claude plan badge right after launch, not only after the next refresh.
- Hand memory back to macOS after each history scan, so FuelPeek idles about 30 MB lighter.

## 1.1.1

- Fix the app icon showing a white square behind its rounded tile in Finder and Launchpad.

## 1.1.0

- CodexPeek is now FuelPeek, since it tracks Codex, Claude Code and Antigravity. Your settings, accounts and history carry over.
- Upgrading: quit CodexPeek, delete `CodexPeek.app` from Applications, then install FuelPeek. If you used Launch at Login, turn it on again in FuelPeek.

## 1.0.19

- Run on Intel Macs as well as Apple Silicon. Downloads now open with the usual "Open Anyway" prompt instead of a "damaged" warning.
- Stop a signed-out Antigravity CLI from opening your browser every five minutes. CodexPeek now says agy isn't signed in and waits for Retry.
- Fix a crash when the Codex helper exits early, and find Codex installed through nvm, volta, mise or asdf.
- Clear Codex limits once they reset instead of showing an old "Limit reached".
- Back up a Codex login CodexPeek doesn't recognise before an account switch replaces it.
- Back off properly when Claude rate-limits usage requests, explain expired sign-ins, read the Keychain far less often, and keep a symlinked `settings.json` intact.
- Keep Usage History working when a log disappears mid-scan, say when compressed Codex logs were skipped because `zstd` is missing, group dated model snapshots with their base model, and never overwrite plan history that failed to load.
- New app icon and an MIT licence.

This is the first published build since 1.0.14. It also includes 1.0.15 to 1.0.18: Antigravity quota from `agy /usage`, weekly usage in the tabs, Claude plan badges, lower battery use between refreshes, GPT-6.3 Astra and GPT-6.2 pricing, and every model in Usage History. See the [full notes](https://github.com/20ns/CodexPeek/blob/main/Docs/RELEASE.md).

## 1.0.18

- Add built-in rates for GPT-6.3 Astra, GPT-6.2 Astra and GPT-6.2 Sol, including Fast, long context and the GPT-6.2 Ultrafast promotion. Update GPT-5.6 Sol and Daybreak Blue rates.
- Scroll through every model in Usage History, see token counts next to costs and spot partial estimates. Dated snapshots now share one row with their base model.
- Recalculate estimates when the daily price feed changes, even if no logs changed.

## 1.0.17

- Show your Claude plan (for example Pro or Max 5x) as Claude Code's badge, read from Claude Code's saved profile.
- Use less battery between refreshes: reuse token totals when no log changed, skip rewriting identical reports, run `agy /usage` only after Antigravity activity, a quota reset or an hour, and stop laying out the menu while it is closed. Manual refresh still fetches everything.

## 1.0.16

- Show weekly usage in the top tabs instead of the 5-hour window.
- Show Antigravity's separate Gemini Argon weekly limit next to its name in All, matching Claude's Fable limit, instead of the 7-day model share.

## 1.0.15

- Read Antigravity quota from the `agy` CLI's `/usage` command on every refresh, so it stays current when you use AGY through ACP or the app instead of the CLI. Drop the statusline bridge setup it no longer needs.
- Name Antigravity's Claude / GPT and Gemini Argon buckets clearly, and keep Gemini weekly as the second bar.
- Stop the refresh button bobbing up and down while it spins, and keep a 100% model share on one line.

## 1.0.14

- Show Claude's separate per-model weekly limit (currently Fable) under the weekly window.

## 1.0.13

- Add Claude Fable 5.2 and Claude Mythos 5.2 prices, including Fast mode.
- Fetch model prices daily from LiteLLM's public price list, so new Claude and GPT models are priced without an app update. The built-in table stays the fallback, and feed prices more than 5x off a known model's built-in price are ignored.

## 1.0.12

- Price each Claude request once per scan and divide by a million with an exact exponent shift, cutting the 5-minute Claude scan from about 0.8 to 0.3 seconds with identical totals.

## 1.0.11

- Redesign Usage History: translucent glass look that follows light and dark mode, Combined by default, stacked bars by service, full model names, month labels on long ranges, and no stuck loading states when one service has no data.
- Polish the menu: percentage-first rows, a translucent bar track, and a clearer pace tick.
- With Codex off, nothing Codex-related runs; its cached history still appears in Usage History.
- Much faster, leaner scans: logs stream instead of loading whole, dates parse with a reused formatter, and the session index is a compact binary plist kept in memory. A first Codex scan of compressed logs drops from about 7 minutes to under 40 seconds, and Claude's 5-minute scan from about 280 MB to about 130 MB.
- History content builds off the main thread, so switching views never stutters.

## 1.0.10

- Add a pace mark to weekly bars showing where an even burn would be before the reset.
- Put a refresh button at the top right of the menu whichever service leads it, and drop the separate Refresh Usage item.

## 1.0.9

- Choose a primary service (Codex or Claude Code) for the menu-bar icon and top of the menu, and tick or untick the other.
- Count Codex's compressed `.jsonl.zst` session logs in token history when the `zstd` CLI is installed.
- Fix Claude Sonnet 5.5 cache-read pricing, add Claude Haiku 5.5 with its 100K-prompt tier, add GPT-6.1 Terra, and correct Fast pricing for GPT-5.3 Codex, GPT-5.4 Nano and GPT-5.6 Cyber.
- Stop timer tolerance from skipping a Claude quota refresh, which could leave readings up to 10 minutes old.
- Prefer valid Claude Code credentials and report expired or under-scoped logins.

## 1.0.7

- Refresh usage on one five-minute timer. Manual refresh pulls immediately and restarts the wait; opening menus or history, waking and auth-file writes do not pull usage.
- Filter directory events to actual auth-content changes and coalesce refresh requests that overlap an active fetch.
- Backfill cache-aware Claude Code API-equivalent estimates from retained local logs.
- Add Codex, Claude Code and combined history views with all retained history in Max.
- Replace Claude OAuth polling with documented local status-line quota readings, including stale and expired-window states.

## 1.0.6

- Add current Codex model prices, including GPT-6.1 Sol, GPT-6 Sol, GPT-6 Luna, Cyber, and Daybreak.
- Correct GPT-5.6 Sol pricing and account for long-context and Astra Ultrafast rates.
- Keep archived chats in token history and rebuild older indexes from session logs.
- Refresh token history every five minutes and fix queued refreshes.
- Add a separate orange Claude Code section with independent refresh, connection, and stale-data states.
- Clamp unusually large usage percentages without integer overflow.

## Publishing a release

1. Bump `CFBundleShortVersionString` and `CFBundleVersion` in `AppResources/Info.plist`.
2. Add a `## <version>` section at the top of this file.
3. Push to `main`.

CI runs the checks, builds a universal, ad-hoc signed `FuelPeek.dmg` and `FuelPeek.zip`, and publishes them as release `v<version>` with that section as the notes. It then points the [Homebrew cask](https://github.com/20ns/homebrew-tap) at the new dmg, using the `TAP_DEPLOY_KEY` secret (a write deploy key on the tap repo). A push whose version already has a release only builds.

Build the same files locally with `./Scripts/build_release.sh`. They land in `dist/`.

## First launch of an unsigned build

Releases are ad-hoc signed but not notarized, so macOS blocks the first launch. The README and release notes tell users to open System Settings > Privacy & Security and click Open Anyway, or to run `xattr -dr com.apple.quarantine /Applications/FuelPeek.app`. Right-click > Open no longer bypasses Gatekeeper on macOS 15 and later.

Notarization needs a paid Apple Developer account. With one, add `codesign --options runtime` with a Developer ID and a `notarytool submit --wait` step to CI.
