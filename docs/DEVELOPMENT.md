# Developing Morgan

Where the code lives, the debug renderers, presets, ideas, and a note on the art. Back to the [README](../README.md).

## Project layout

```
Sources/Morgan/
  main.swift, AppDelegate.swift        entry, menu, IPC, debug renderers (--render-holo, --render-draw, --render-spread, --render-journey, --validate, --daymap-selftest, --rpc '{"op":…}' to poke the running app: status, daymap.open/close/snapshot/tidy/rebuild/think/plan/backfill/report/promise/probe, llm.configure/test/usage, claude.focus with "dry": true to inspect the terminal without pressing anything)
  Character.swift                      MORGAN's identity struct, palette helpers, the layout constants
  Hologram/ HoloShapes.swift           point sets: Fibonacci sphere, CoreText outlines, glyph paths, lathes, the posable figure, maths pieces, the mascot
           HologramModel.swift         the particle lattice, beats, easing, speech envelope, mood tint
           HologramRenderer.swift      Core Graphics drawing (links, bloom, core, depth-shaded dots)
           HoloMood.swift              the ten mood colours and which line gets which
           HoloTricks.swift            the set pieces, the colours showcase, the shuffled decks
           HoloMath.swift, HoloMarvel.swift, HoloQuotes.swift    maths pieces, Marvel pieces, 58 movie lines
           HoloActions.swift           a reaction scene for every event MORGAN announces; Claude's scenes; beat shorthands
           HoloDrawing.swift           morgan_draw: drawings from Claude, on the pet or full screen
           MorganAI.swift, HoloPreview.swift, HologramView.swift
  Brain/   Brain.swift                 heartbeat: reminders, health nags, chatter, sleep, LLM
           CommandParser.swift         regex commands (remember / remind / call me / …)
           Temper.swift, ScreenInsight.swift, PIIRedactor.swift, ClaudeWatch.swift, RemoteControl.swift (RPC ops)
           SFX.swift, HotKeys.swift, Presets.swift + DefaultPresets.swift
           Memory.swift, Settings.swift, LLMClient.swift, Keychain.swift, Sound.swift, Notifier.swift
           Goldfish.swift              the day map recorder: samples, typing, clipboard, Claude Code hooks → activities
           DayMapModel.swift           node kinds, intents, and the per-app readers (what a window is about)
           DayMapGraph.swift           the day as a graph (goals → activities → things, typed relations, no hubs); text, spoken, dots
           DayMapLLM.swift             the everyday model per activity, the deep model per day (goals + narrative) and over two weeks (the agenda)
           GoldfishStore.swift         SQLite + sqlite-vec store, migrations, rebuild
           TypingWatcher.swift, VectorDB.swift, TerminalFocus.swift, AskClaude.swift
  UI/      Panels.swift                floating non-activating NSPanels, drag handling
           PetWindowController.swift   pet + child bubble window, context menu, full-screen journeys
           Journey.swift               the trips to and from the notch, the water/stretch spreads, the overlay panel
           BubbleView.swift            speech bubble / chat input
           SettingsView.swift          the settings panes (shown inside Morgan's window)
           DayMapWindow.swift          Morgan's window: sidebar (day map + settings panes), overview, goals, agenda, tables, inspector
           DayMapCanvas.swift          the memory map in 3D (SceneKit): spheres, glow sprites, relations, force layout, orbit camera, click probe
           DayMapFlatView.swift        the memory map in 2D: collision-free labels, pulses of light along the links
  Tests/   MorganTests.swift           the test suite (`Morgan --test`; the Command Line Tools ship no XCTest): readers, names, store, graph, usage
           LLMUsage.swift              tokens and estimated cost per model and day (usage.json)
           StatusBarController.swift, MorganMenu.swift (the one menu: shiny things on top, the rest under More), IconRenderer.swift
  MCP/     MCPServer.swift             `Morgan --mcp`: stdio MCP server (tools + resources) and the IPC client
Sources/CSQLiteVec/                    sqlite-vec (vendored, Apache-2.0/MIT): the vector database engine compiled into Morgan
scripts/   build.sh, test.sh (build + every check that needs no screen), run.sh, install.sh, morgan-mcp (MCP wrapper), morgan-notify, morgan-claude-hook + install-claude-hooks.sh
```


## Ideas for later (pick and ask)

- **More pieces** — more maths (Euler's identity has cousins), more Marvel ideas taken apart, seasonal formations.
- **Pomodoro buddy** — pet "works" beside you, timer in bubble, celebrates breaks.
- **Calendar peek** — EventKit: "Suit up, standup in 5."
- **Git buddy** — watch a repo, roast commit messages called `fix`.
- **End-of-day journal** — asks "what did you ship?" at 6pm, appends to a markdown log.
- **Battery nag** — "Charge me. I mean you. I mean the Mac."
- **Streaks & XP** — hydration streaks; the core glows brighter as you level up.
- **Wander mode** — walks along the bottom edge or sits on the frontmost window's title bar.
- **Throw physics** — fling it and it bounces off screen edges.
- **Petting** — click-and-hold → hearts.
- **Global hotkey** — summon the chat from anywhere.
- **Sticky notes** — `note: buy milk` → tiny sticky-note windows.
- **Now-playing comments** — reacts to what Music/Spotify is playing.
- **Team mode** — two pets that bicker with each other.
- **Random picker / dice** — "pick lunch: pizza, biryani, salad".
- **Weather small talk** — open-meteo, no key needed.
- **News digest** — "what did I miss today?" → LLM summarises the last 10 unseen headlines.


## Note on the art

MORGAN's shapes are original geometry (procedural lattices, glyph paths, lathes, a capsule figure); the Marvel pieces and
movie lines are homages in dots and captions, not ripped assets, and this is a local, unpublished personal build.

## Signing, and why Screen Recording kept "turning off"

macOS ties privacy grants (Screen Recording, Accessibility…) to the app's *code identity*. An ad-hoc signed build gets a new
identity every time it is built, so System Settings keeps showing Morgan as allowed while the new binary is refused, until
the toggle is flipped off and on again. `build.sh` therefore signs with **Morgan Dev**, a self-signed code-signing
certificate in the login keychain, when it exists; the identity then survives rebuilds and the grant sticks. Falls back
to ad-hoc when the certificate is missing. To create it on a new Mac:

```bash
openssl req -x509 -newkey rsa:2048 -keyout key.pem -out cert.pem -days 3650 -nodes -subj "/CN=Morgan Dev/O=Morgan" \
  -addext "keyUsage=critical,digitalSignature" -addext "extendedKeyUsage=critical,codeSigning" -addext "basicConstraints=critical,CA:false"
openssl pkcs12 -export -legacy -out morgan-dev.p12 -inkey key.pem -in cert.pem -passout pass:morgan -name "Morgan Dev"
security import morgan-dev.p12 -k ~/Library/Keychains/login.keychain-db -P morgan -T /usr/bin/codesign
security add-trusted-cert -r trustRoot -p codeSign -k ~/Library/Keychains/login.keychain-db cert.pem   # one password dialog
```

After the first build signed this way, grant Screen Recording once more (the identity changed one last time). To undo,
delete "Morgan Dev" in Keychain Access.

## Testing

`scripts/test.sh` builds and runs everything that needs no screen: `Morgan --test` (the suite in `Sources/Morgan/Tests`, exit code
1 on any failure), `--validate` (every hologram scene renders), `--vec-check` (the vector engine), `--daymap-selftest` (synthetic
screens through the readers and the store). `--rpc`, `--claude`, `--send`, `--say`, `--notify` and the MCP server talk to the running app over a local Mach message port
(`com.aravind.morgan.port`, request and reply, no daemon in between); the distributed notifications remain as the fallback for an app
without the port. Live checks go through `--rpc`: `daymap.probe` click-tests every sphere of the open
3D map, `daymap.tidy`, `daymap.rebuild` and `daymap.maintain` (retention, archives, compaction; `daymap.footprint` for sizes) report what changed, `llm.test` pings both models, and the window can be captured on
any Space with `daymap.open` (`"quiet": true` shows it without taking focus) → `daymap.snapshot` (`"path"`) → `daymap.close`, without touching
the rest of the screen. The window is a desktop window: Morgan is a regular app (Dock icon, ⌘-tab) only while it is open
(`DayMapWindowController`), so it opens on its own Space rather than over another app's full screen. `swift build -Xswiftc -warnings-as-errors` is clean
apart from the linker's search-path note.


**Running it.** `scripts/install-launch-agent.sh` installs a launchd agent (`com.aravind.morgan`, KeepAlive on non-clean exit, `MORGAN_MANAGED=1`).
Restart the managed app after a build with `launchctl kickstart -k gui/$(id -u)/com.aravind.morgan`; never `pkill -x Morgan`, which also kills
the MCP servers that Claude Code sessions run under the same name. The app refuses to run twice (the launchd copy takes over a hand-launched one).

**Site, disk image, release.** `site/` is the product page (plain HTML, CSS and JS, no requests to anyone; `features.html` the full
outline). The code repository is private and the account has no GitHub Pro, so the page lives in a public repository of its own:
`scripts/publish-site.sh` creates `iamaravinds/morgan-site`, pushes `site/` to it over the personal SSH alias and turns on Pages
(free for public repositories) at https://iamaravinds.github.io/morgan-site/. `scripts/make-dmg.sh` builds `dist/Morgan-<version>.dmg`
(+ `.sha256`, and `Morgan.dmg` for the stable link); `scripts/release.sh` makes it and creates a draft release on that same public
repository with the asset named `Morgan.dmg`, which is what the site's download button points at. Neither script needs `gh`: pushing uses git over the
personal SSH alias, and creating the repository, turning Pages on and uploading the release use the REST API with `GITHUB_TOKEN`
(a classic token with the `repo` scope), or the web forms the scripts point at. Nothing is public until they are run. The app is signed with the local "Morgan Dev" identity and
not notarised: the install guide covers the one-time right-click → Open. The pages carry `noindex` until launch.
