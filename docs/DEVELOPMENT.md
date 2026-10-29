# Developing Morgan

How the app is put together, how to build, run and test it, how to talk to a running copy, and how it ships. Back to the
[README](../README.md). The workflow rules are in [CONTRIBUTING.md](../CONTRIBUTING.md).

## Prerequisites

- macOS 14 or later on Apple silicon. The app is built with the Xcode **Command Line Tools** only (Swift 5.9 package, Swift 6.x
  toolchain). No Xcode, no XCTest: the test suite is compiled into the binary.
- The macOS 27 SDK that ships with current Command Line Tools cannot build SwiftUI's `@State` without Xcode's macro plugin;
  `scripts/build.sh` detects that and builds against the newest installed SDK that does not need it (26.x). Export `SDKROOT`
  to choose one yourself.
- Optional: a self-signed "Morgan Dev" code-signing certificate (see *Signing* below), so the privacy grants survive rebuilds.

## Build, run, test

```bash
./scripts/build.sh            # → build/Morgan.app; prints "✅ Built build/Morgan.app" on success
./scripts/run.sh              # build and launch
./scripts/test.sh             # build, then Morgan --test, --validate, --vec-check, --daymap-selftest
./scripts/install.sh          # copy to /Applications (for "Launch at login" through the app's own switch)
./scripts/install-launch-agent.sh   # launchd keeps Morgan alive; restart with: launchctl kickstart -k gui/$(id -u)/com.aravind.morgan
```

`Morgan --test` runs `Sources/Morgan/Tests/MorganTests.swift`: readers, names, the store, maintenance, the agenda, the graph,
reports, promises, the meeting and terminal guards, usage, model-reply parsing, and day bounds (141 checks at the time of writing;
exit code 1 on any failure). `--validate` renders every hologram scene, `--vec-check` exercises the vector engine,
`--daymap-selftest` pushes synthetic screens through the readers and the store. Debug renderers write PNGs without the app:
`--render-holo`, `--render-draw spec.json out.png`, `--render-spread water out.png`, `--render-journey up out.png`.

Only one Morgan runs at a time. With the launch agent installed, a hand-launched copy kickstarts launchd's and exits; without it,
a second copy activates the first and exits. The MCP servers that Claude Code sessions start are also processes called `Morgan`
(`Morgan --mcp`), so never `pkill -x Morgan`.

## Architecture

Everything runs in one process on the main actor, with the store on its own serial queue and the message port on its own thread.

```
 screen & input ──► Goldfish (recorder) ──► DayMapParser readers ──► GoldfishStore (SQLite + sqlite-vec)
  every 30 s          samples, typing,        what a window is       spans · entities · span_entities
  (watched apps)      clipboard, hooks        about: entities,       goals · day_meta · agenda · inputs
                                              intent, evidence       vectors · archive files
                             │                                              │
                             ▼                                              ▼
                      DayMapThinker (LLM)                            DayMapGraph ──► DayMapReport ──► MCP tools, RPC, window
                      everyday: summary, why,                        nodes, action       text / JSON        Overview, maps, tables,
                      actions per entity                             edges, goals,                          inspector, agenda
                      deep: goals, narrative, agenda                 majors() / everything()
```

- **Recording.** `Goldfish` ticks once a second: typing (Accessibility, the focused text field), the clipboard, and every
  30 s a screen sample of the front window (ScreenCaptureKit for titles and OCR text, Morgan's own windows excluded). Claude
  Code's hooks arrive as events. Everything is redacted by `PIIRedactor` at the boundary.
- **Reading.** `DayMapParser.read(app:title:url:lines:typed:)` turns one window into a `Reading`: a clean identity for the
  activity, an intent guess, the entities it is about (people, channels, tickets, PRs, repos, projects, files, docs, pages,
  topics, tools) with relations, and evidence lines. Readers are per app family (Slack, browsers, terminals, editors, Claude).
- **Storing.** `GoldfishStore` keeps spans (activities), entities and their links, goals and narratives per day, the agenda,
  typed inputs, and embeddings in `sqlite-vec`. `tidy()` merges spellings and drops junk; `rebuild()` re-reads every activity
  with the current readers; `maintain(policy:)` expires samples and typed text, archives old activities to
  `Archive/daymap-YYYY-MM.jsonl`, drops duplicate vectors, checkpoints and compacts.
- **Thinking.** `DayMapThinker` sends redacted summaries to the everyday model (an action per entity, the why) and, every
  twenty minutes, the day to the deep model (goals, people contexts, narrative) and the last two weeks to it for the agenda.
  Replies are JSON, repaired when truncated, and everything written is stored, so models only run for new activity.
- **The graph.** `DayMapGraph.build` makes nodes (goals, activities, entities) and edges, then `actionEdges` (entity pairs joined
  by an activity), `majors()` (the map's default cast: people and tools) and `everything()` (all entities, near-duplicates folded).
  `DayMapReport` renders any window of time as text or JSON for the MCP tools, the RPC and scripts.
- **The window.** `DayMapWindowController` is Morgan's only window: a `NavigationSplitView` with the day-map panes and the
  settings panes. `DayMapFlatView` draws the 2D map (CoreGraphics, bounded force layout, pulses, link hover); `DayMapSceneView`
  the 3D one (SceneKit, orbit camera, click masks). Morgan is a regular app only while the window is open, so it gets its own
  Space and full screen; closed, it is an accessory app again.
- **The pet.** `PetWindowController` owns the non-activating panels (pet, bubble, news, to-dos, Claude sessions) and the
  full-screen journeys (`Journey.swift`). `HologramModel` moves 236 points toward the current beat's shape every frame;
  `HoloActions` holds a scene for every event. `Brain` is the heartbeat: reminders, nags, temper, chatter, focus, screen
  insight, Claude watching, the LLM chat.
- **Control.** `AppDelegate` opens a local Mach message port (`com.aravind.morgan.port`) on its own thread; each request hops
  to the main actor as a Task and waits for `Brain.rpcSync`. `Morgan --rpc/--claude/--send/--say/--notify` and the MCP
  server use it; distributed notifications remain as the fallback (they stopped being delivered to a long-running copy once).

## Project layout

```
Sources/Morgan/
  main.swift                    entry: command-line modes (--rpc, --mcp, --test, --claude, --send, --say, --notify, --scan, renderers), then the app
  AppDelegate.swift             launch, single instance, the main menu, the message port and notification observers, ⌘Q guard
  Character.swift               MORGAN's identity struct and palette helpers
  Brain/
    Brain.swift                 heartbeat (tick): reminders, nags, chatter, sleep, focus; say(); the LLM chat; model config
    Goldfish.swift              the day-map recorder: samples, typing, clipboard, Claude events, backfill, maintenance schedule
    DayMapModel.swift           NodeKind, Intent, DayMapParser (readers, name rules, chrome and noise filters, helpers)
    GoldfishStore.swift         SQLite + sqlite-vec: schema and migrations, reads, writes, tidy, rebuild, maintenance, archives
    DayMapGraph.swift           the graph: build, action edges, majors/everything casts, text report, map points
    DayMapReport.swift          reports over day/week/month/all/range, one entity's history, the activity log (text or JSON)
    DayMapLLM.swift             DayMapThinker: enrich (everyday), think (deep: goals + narrative), plan (agenda), JSON repair
    Promises.swift              reminders picked out of messages you send (time cue → everyday model → reminder)
    PresentationGuard.swift     is a meeting, a call or a full-screen app in front? (no full-screen shows then)
    TerminalFocus.swift         back to the session's terminal tab: Terminal/iTerm by tty, Warp by window title + shortcut
    ClaudeWatch.swift           Claude Code hook events → sessions, announcements, the sessions panel
    RemoteControl.swift         every RPC op (`Brain.rpc`), the synchronous entry for the port
    Temper.swift, ScreenInsight.swift, ScreenContext.swift, PIIRedactor.swift, TypingWatcher.swift, VectorDB.swift
    CommandParser.swift         the chat commands (remember / remind / focus / …) and the reminder grammar
    LLMClient.swift, LLMUsage.swift (tokens and cost), AskClaude.swift, DevBuddy.swift, Focus.swift, News.swift
    Memory.swift (memory.json), Settings.swift (settings.json), Presets.swift + DefaultPresets.swift, HotKeys.swift,
    SFX.swift, Sound.swift, Notifier.swift, Keychain.swift (unused by default)
  Hologram/                     the light: HoloShapes (point sets), HologramModel (the lattice), HologramRenderer, HoloMood,
                                HoloTricks / HoloMath / HoloMarvel / HoloQuotes (scenes), HoloActions (a scene per event), HoloDrawing
  UI/
    DayMapWindow.swift          Morgan's window: model, sidebar, overview, goals, agenda, tables, inspector, window controller
    DayMapFlatView.swift        the 2D map
    DayMapCanvas.swift          the 3D map (SceneKit) and the palette
    SettingsView.swift          the settings panes (General, Character, Reminders, Sounds, Brain, Usage, Memory, Presets, Fun)
    PetWindowController.swift, Panels.swift, Journey.swift, BubbleView.swift, PetViewModel.swift
    ClaudePanel.swift, NewsPanel.swift, TodoPanel.swift, HistoryPanel.swift, Glass.swift, IconRenderer.swift
    MorganMenu.swift (the pet's menu), StatusBarController.swift
  MCP/MCPServer.swift           `Morgan --mcp`: stdio MCP server (tools, resources, templates) and MorganIPC (port first, notifications second)
  Tests/MorganTests.swift       the suite
Sources/CSQLiteVec/             sqlite-vec, vendored (Apache-2.0 / MIT)
scripts/                        build.sh, run.sh, test.sh, install.sh, install-launch-agent.sh, install-claude-hooks.sh,
                                morgan-mcp, morgan-notify, morgan-claude-hook, make-dmg.sh, release.sh, publish-site.sh
site/                           the product page (index.html, features.html, morgan.css, morgan.js, assets/)
docs/                           these documents and the rendered artwork
```

## Talking to a running copy

`build/Morgan.app/Contents/MacOS/Morgan --rpc '{"op":"<name>", …}'` prints the JSON answer. Ops:

| Area | Ops |
|---|---|
| Pet | `status`, `say` (text), `input` (anything you would type), `remind` (text, at), `notify` (status, text), `focus.start` / `focus.stop`, `draw` (a drawing spec), `trick` (name), `quote`, `home` (action go/back) |
| Day map | `daymap.open` (pane, scope, select, flat, all, quiet), `daymap.close`, `daymap.snapshot` (path: the window as PNG, any Space), `daymap.day` (d), `daymap.report` (what=report/entity/activities + period, date, from, to, section, entity, kind, query, app, intent, project, limit, offset, format), `daymap.think`, `daymap.plan`, `daymap.agenda`, `daymap.backfill` (days, missing=actions), `daymap.tidy`, `daymap.rebuild`, `daymap.maintain`, `daymap.footprint`, `daymap.probe` (click-test of both maps), `daymap.promise` (text, window, field: read one message as if sent) |
| Models | `llm.configure` (provider, models, key from a file), `llm.test`, `llm.usage` |
| Claude | `claude.sessions`, `claude.event` (a hook event JSON), `claude.focus` (term, cwd, tty, text; `"dry": true` only inspects), `claude.done` / `claude.question` (project, text, term, cwd, tty), `claude.usage` |

Checks that touch the screen capture only Morgan's own window: `daymap.open` with `"quiet": true` shows it without taking focus,
`daymap.snapshot` writes it to a file, `daymap.close` puts it away. The log is `~/Library/Application Support/Morgan/daymap.log`
(rolls over at 1 MB); it records every sample, activity, model reply, maintenance pass and an hourly memory line.

## Data

`~/Library/Application Support/Morgan/` holds everything (see *Where things live* in [USING.md](USING.md)). The store is
`daymap.sqlite` in WAL mode: `spans` (activities, with summary, intent, project, why, the `actions` JSON per entity),
`entities` (kind, name, meta) and `span_entities` (links with a relation), `entity_links`, `goals` and `day_meta` per day,
`agenda`, `inputs` (typed and copied), `samples`, and the `*_vec` tables. Rows older than the retention ages are expired or
archived nightly by `GoldfishStore.maintain`; `daymap.footprint` reports sizes and counts.

## Signing

macOS ties privacy grants (Screen Recording, Accessibility) to the app's code identity. An ad-hoc signature changes every
build, so the grants would silently stop applying. `build.sh` signs with **Morgan Dev**, a self-signed code-signing
certificate in the login keychain, when it exists, and falls back to ad-hoc otherwise. To create it on a new Mac:

```bash
openssl req -x509 -newkey rsa:2048 -keyout key.pem -out cert.pem -days 3650 -nodes -subj "/CN=Morgan Dev/O=Morgan" \
  -addext "keyUsage=critical,digitalSignature" -addext "extendedKeyUsage=critical,codeSigning" -addext "basicConstraints=critical,CA:false"
openssl pkcs12 -export -legacy -out morgan-dev.p12 -inkey key.pem -in cert.pem -passout pass:morgan -name "Morgan Dev"
security import morgan-dev.p12 -k ~/Library/Keychains/login.keychain-db -P morgan -T /usr/bin/codesign
security add-trusted-cert -r trustRoot -p codeSign -k ~/Library/Keychains/login.keychain-db cert.pem   # one password dialog
```

Grant Screen Recording once more after the first build signed this way.

Gatekeeper only judges *downloaded* files (the quarantine flag), so an app you build here runs without any dialog. A downloaded
DMG is another matter: the app is not notarised, so macOS 15 and later block the first launch and release it only through
System Settings → Privacy & Security → Open Anyway (macOS 14 and earlier accept right-click → Open), or `xattr -dr
com.apple.quarantine /Applications/Morgan.app`. A paid Apple Developer account would allow Developer ID signing and notarisation,
which removes the dialog entirely.

## Shipping

- `scripts/make-dmg.sh` builds the release app and writes `dist/Morgan-<version>.dmg`, its `.sha256`, `dist/Morgan.dmg`
  (the stable name the site links to) and `dist/RELEASE_NOTES.md`. The version is `CFBundleShortVersionString` in `build.sh`.
- `scripts/publish-site.sh` pushes `site/` to a public repository of its own (`iamaravinds/morgan-site`, GitHub Pages from
  `main`), over the personal SSH alias; the code repository stays private. With `GITHUB_TOKEN` set (a classic token with the
  `repo` scope) it also creates the repository and turns Pages on; without, the web settings do that once.
- `scripts/release.sh` makes the DMG and creates a release on that public repository with the asset named `Morgan.dmg`, through
  the API with `GITHUB_TOKEN`, or prints what to drag onto the web form. `--publish` publishes instead of drafting.
- The site makes no network requests and carries `noindex` until launch. `dist/` and `build/` are ignored by git.

## Ideas for later

More maths pieces and seasonal formations · a calendar peek through EventKit · an end-of-day journal · streaks for the
nags · a wander mode along the screen edge · now-playing comments · a news digest through the LLM.

## Note on the art

MORGAN's shapes are original geometry (procedural lattices, glyph paths, lathes, a capsule figure); the Marvel pieces and
movie lines are homages in dots and captions, not ripped assets.
