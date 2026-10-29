# Contributing to Morgan

A short guide for anyone working on this codebase. The longer story is in [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md).

## The loop

```bash
./scripts/build.sh                                       # build (signs with the "Morgan Dev" identity when it exists)
./scripts/test.sh                                        # build + Morgan --test + --validate + --vec-check + --daymap-selftest
launchctl kickstart -k gui/$(id -u)/com.aravind.morgan    # restart the running app after a build (launch agent installed)
build/Morgan.app/Contents/MacOS/Morgan --rpc '{"op":"status"}'   # poke the running app
```

If you do not run the launch agent, `open build/Morgan.app` after quitting the old copy from its menu. Never `pkill -x Morgan`:
the MCP servers that Claude Code sessions start are also called `Morgan`, and the hand-launched copy would exit anyway in
favour of launchd's.

## Before you push

1. `./scripts/test.sh` passes (the suite is in `Sources/Morgan/Tests/MorganTests.swift`; add a check for what you changed).
2. `SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.sdk swift build -Xswiftc -warnings-as-errors` is clean (the macOS 27
   SDK cannot build this without Xcode; `build.sh` picks the fallback for you).
3. The docs say what the code does: `docs/USING.md` for behaviour people see, `docs/DEVELOPMENT.md` for structure and
   workflow, `docs/CLAUDE.md` for anything Claude-facing. A change that alters behaviour and leaves the docs behind is not done.
4. Commit messages say what changed and why, in plain sentences. Branch for anything larger than a fix; `main` stays green.

## Rules that are not negotiable

- **Privacy.** Nothing the app reads from the screen or a text field is stored raw. Text goes through `PIIRedactor` before it
  is kept or sent anywhere; secure fields, blocked apps and private windows are never read; screen images are never kept.
  No telemetry, no analytics, no network calls except the model provider the user configured and the news sources they chose.
- **Concurrency.** Never call `MainActor.assumeIsolated` from a Timer, a C callback or any closure that is not already on
  the main actor: the Swift 6.4 runtime's executor check has crashed the app three times on it. Hop with
  `Task { @MainActor in … }` instead, or hand the work to the main actor and wait, as the message port does.
- **Layouts stay bounded.** Any force layout caps the step size and resets non-finite positions; a month of data once
  turned the map into a blank canvas.
- **Nothing drives the user's screen in tests.** Verify through `--rpc`, the test suite and window captures of Morgan's own
  window (`daymap.open` with `"quiet": true` → `daymap.snapshot` → `daymap.close`); never click other apps, reload their
  tabs, or take a full-screen screenshot.
- **Secrets never cross a shell.** API keys are set through Settings or the `llm.configure` RPC from a file, not pasted into
  commands, and they are never printed.

## Where things are

| Need | Look in |
|---|---|
| How a window becomes an activity, people and things | `Brain/DayMapModel.swift` (readers), `Brain/Goldfish.swift` (recorder) |
| The store, retention, archives | `Brain/GoldfishStore.swift` |
| The graph behind the map, reports and prompts | `Brain/DayMapGraph.swift`, `Brain/DayMapReport.swift`, `Brain/DayMapLLM.swift` |
| The window and both maps | `UI/DayMapWindow.swift`, `UI/DayMapFlatView.swift` (2D), `UI/DayMapCanvas.swift` (3D) |
| Reminders, nags, temper, chatter | `Brain/Brain.swift`, `Brain/Temper.swift`, `Brain/Promises.swift` |
| Claude: hooks, MCP, terminals | `Brain/ClaudeWatch.swift`, `MCP/MCPServer.swift`, `Brain/TerminalFocus.swift` |
| The hologram | `Hologram/` |
| Control from outside | `Brain/RemoteControl.swift` (every `--rpc` op), `AppDelegate.swift` (the message port) |
