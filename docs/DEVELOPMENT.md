# Developing Morgan

Where the code lives, the debug renderers, presets, ideas, and a note on the art. Back to the [README](../README.md).

## Project layout

```
Sources/Morgan/
  main.swift, AppDelegate.swift        entry, menu, IPC, debug renderers (--render-holo, --render-draw, --render-spread, --render-journey, --validate, --rpc '{"op":…}' to poke the running app)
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
           DayMapLLM.swift             the everyday model per activity, the deep model per day (goals + narrative)
           GoldfishStore.swift         SQLite + sqlite-vec store, migrations, rebuild
           TypingWatcher.swift, VectorDB.swift, TerminalFocus.swift, AskClaude.swift
  UI/      Panels.swift                floating non-activating NSPanels, drag handling
           PetWindowController.swift   pet + child bubble window, context menu, full-screen journeys
           Journey.swift               the trips to and from the notch, the water/stretch spreads, the overlay panel
           BubbleView.swift            speech bubble / chat input
           SettingsView.swift          settings tabs
           DayMapWindow.swift          the Day Map window: sidebar, overview, goals, Swift Charts timeline, tables, inspector
           DayMapCanvas.swift          the memory map: glowing orbs, hazes, relations, force layout (NSView)
           StatusBarController.swift, MorganMenu.swift (the one menu: shiny things on top, the rest under More), IconRenderer.swift
  MCP/     MCPServer.swift             `Morgan --mcp`: stdio MCP server (tools + resources) and the IPC client
Sources/CSQLiteVec/                    sqlite-vec (vendored, Apache-2.0/MIT): the vector database engine compiled into Morgan
scripts/   build.sh, run.sh, install.sh, morgan-mcp (MCP wrapper), morgan-notify, morgan-claude-hook + install-claude-hooks.sh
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
