# Morgan: notes for Claude Code sessions in this repository

Read `CONTRIBUTING.md` first; it has the build loop and the rules. The short version:

- Build with `./scripts/build.sh`; check for the line `✅ Built build/Morgan.app` (a failed build leaves the old app running).
- Test with `./scripts/test.sh`, or `build/Morgan.app/Contents/MacOS/Morgan --test` for the suite alone. Add checks to
  `Sources/Morgan/Tests/MorganTests.swift` for anything you change; there is no XCTest here.
- Restart the running app with `launchctl kickstart -k gui/$(id -u)/com.aravind.morgan`. Never `pkill -x Morgan`.
- Talk to the running app with `Morgan --rpc '{"op":…}'`; the ops are listed in `docs/DEVELOPMENT.md`. Capture only Morgan's
  own window (`daymap.open` quiet → `daymap.snapshot` → `daymap.close`); never drive the user's other apps or take a full
  screenshot.
- Never use `MainActor.assumeIsolated` in a callback. Never store or print a secret. Never put real names from the user's
  data into docs, tests or the site: the tests and the site use made-up names.
- Keep the docs in step with the code in the same change. Write comments and docs as plain prose that says why.
