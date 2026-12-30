# MORGAN

**A personal assistant for your Mac that really does things for you.**

<p align="center"><img src="docs/morgan.gif" width="900" alt="MORGAN: a rotating sphere of blue light"></p>

MORGAN is a hologram of 236 points of blue light that lives on your desktop. It watches the apps you allow, understands
what you were doing and with whom, and turns that into a map of your day, an agenda, and reminders that arrive at the
right moment. It works alongside Claude Code, has a temper and a repertoire, and keeps everything it learns on your Mac.
Native Swift, no Xcode, no App Store, free.

## What it does

| | |
|---|---|
| **Keeps your day** | Every 30 seconds it reads the window in front of you, in the apps you choose, and records a stretch of work as *actions on entities*: the person you messaged, the ticket, the pull request, the repo, the file. Two models (an everyday one and a deeper one, with your own key) name the actions and thread the day into goals with the why behind them. |
| **The mind map** | People and the tools you worked in are nodes; the lines are what you did with whom and where. Click a node for its whole timeline, across all time. Day, week, month or all time are filters on one map. An *Everything* switch adds tickets, pages, files and topics. 2D or 3D. |
| **Reminds you** | Plain-English reminders, repeats, snooze. Reminders picked out of the messages you send ("I'll share the PR by 3"). Health nags for water, stretch, eyes, posture. A drink-water light show over the screen that never interrupts a meeting. An agenda inferred from everything recorded. |
| **Works with Claude** | Claude Code's hooks tell MORGAN when a session finishes or needs you; the bubble's button lands on the exact terminal tab. Over MCP, Claude reads your day, week, month, anyone's history and your agenda, and hands MORGAN to-dos, reminders, notes and drawings. |
| **Has a face made of maths** | Set pieces, movie lines, formulas spelled in light, drawings Claude sends, full-screen journeys to the notch and back. Blue at rest; the light follows its mood and its temper. |
| **Keeps it private** | No servers, no accounts, no analytics. One SQLite file in your Library folder. Redaction before anything reaches a model. Retention and archives you control. Delete one folder and everything is gone. |

## Get it running

Requirements: macOS 14 or later, Apple silicon, the Xcode Command Line Tools (no Xcode needed).

```bash
./scripts/run.sh                   # build build/Morgan.app with the Command Line Tools and launch it
./scripts/test.sh                  # build + the suite (Morgan --test) + the renderer and vector checks
./scripts/install-launch-agent.sh  # optional: launchd starts it at login and brings it back after a crash
./scripts/install-claude-hooks.sh  # optional: Claude Code tells Morgan when a session finishes or needs you
claude mcp add --scope user morgan -- "$PWD/scripts/morgan-mcp"   # optional: Claude reads and talks to Morgan
```

Then grant **Accessibility** and **Screen Recording** when asked (what you type, and the text on screen), and add a model
key in Settings → Brain (Anthropic by default: Claude Haiku 4.5 for the everyday work, Claude Sonnet 5 for the day's goals;
OpenAI, Gemini, Groq, OpenRouter and local Ollama work too). Without a key it still records, maps and reminds; it just
does not write the narratives.

There is a disk image for people who only want the app (`scripts/make-dmg.sh`) and a product page in `site/`.

## Read more

- [Using Morgan](docs/USING.md): the pet, commands, reminders and agenda, the day map and its window, Claude, settings, data and privacy.
- [Developing Morgan](docs/DEVELOPMENT.md): architecture, project layout, build and run loop, tests, RPC, release, the rules we keep.
- [Morgan and Claude](docs/CLAUDE.md): the MCP tools and resources, the hooks, landing on the right terminal tab.
- [MORGAN, the hologram](docs/MORGAN.md): how the light is drawn, moods and temper, every scene, drawings, full screen.
- [Contributing](CONTRIBUTING.md): the workflow for changes.

## Status

Version 0.1.0. The code is public and the app is free, and nothing of what it records leaves your Mac except what
you choose to send to your own model provider.

## License

Morgan is available under the [MIT License](LICENSE). Bundled code is listed in [third-party notices](THIRD_PARTY_NOTICES.md).
