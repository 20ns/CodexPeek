# Release Notes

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

## Packaging

Build local release artifacts:

```bash
./Scripts/build_release.sh
./Scripts/build_dmg.sh
```

Outputs:
- `dist/CodexPeek.zip`
- `dist/CodexPeek.dmg`

## Unsigned Public Release

Current releases are unsigned and not notarized.

That means users may see the standard macOS "unidentified developer" warning on first launch. Public release notes and the README should tell users to:

1. Move `CodexPeek.app` into `/Applications`
2. Right-click `CodexPeek.app`
3. Choose `Open`
4. Confirm `Open`

If needed, they can also allow the app in `System Settings > Privacy & Security`.

## Public Release Checklist

- Run `swift run CodexPeek --self-test`
- Build `.zip` and `.dmg`
- Confirm the `/Applications` install launches correctly
- Verify launch-at-login from the installed copy
- Confirm the unsigned first-launch instructions in the README are accurate
- Update README screenshots if needed
- Tag and publish a GitHub release

## Signing / Notarization

This repo currently builds unsigned local artifacts. For a smoother public macOS install flow later, the next step is Apple code signing and notarization.
