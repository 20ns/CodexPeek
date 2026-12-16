# Agent notes

FuelPeek is a SwiftPM macOS menu-bar app (macOS 14+). Sources are in `Sources/FuelPeek`, and the tests are the built-in self-test.

The app was called CodexPeek until 1.1.0. These keep the old name on purpose, so upgrades keep settings and Claude bridge installs keep working: the bundle ID `io.github.20ns.CodexPeek`, `~/Library/Application Support/CodexPeek`, and the `codexpeek` helper and cache files in `~/.claude` and the Antigravity config folder.

## Install every change on this Mac

After any bug fix or new feature, install the new build into `/Applications` and relaunch it, so the app on this Mac always runs the latest code. Don't wait to be asked. Install only after the self-test passes.

```bash
swift run FuelPeek --self-test
./Scripts/build_app.sh
osascript -e 'quit app "FuelPeek"' 2>/dev/null || pkill -x FuelPeek || true
while pgrep -x FuelPeek >/dev/null; do sleep 0.2; done
rm -rf /Applications/FuelPeek.app && ditto .build/FuelPeek.app /Applications/FuelPeek.app
open /Applications/FuelPeek.app
```

## Shipping

- Bump `CFBundleShortVersionString` and `CFBundleVersion` in `AppResources/Info.plist`, and add a short `## <version>` entry to `Docs/RELEASE.md`. Pushing that to `main` makes CI publish the GitHub release with those notes.
- Commit messages follow the existing style, e.g. "Fix X, add Y, ship 1.0.15".
