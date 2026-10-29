# MORGAN

**M**achine-**O**ptimised **R**easoning, **G**uidance **A**nd **N**agging.

<p align="center"><img src="docs/morgan.gif" width="900" alt="MORGAN: a rotating sphere of blue light"></p>

A hologram that lives on your Mac desktop. Two hundred and thirty-six points of blue light, linked into a slowly turning
sphere that floats over every window, remembers what you tell it, nags you to drink water, spits facts, mocks your tab
count, acts out movie lines, and turns into whatever the moment needs: a Möbius strip, Thor's hammer, a bar chart of
your test results, Claude's mascot. Plug in a free LLM and it talks back, with an ego. Native Swift, no Xcode, no App Store.

## What it does

- **It has a face made of maths.** A Fibonacci lattice, bloom, depth, a lit core, drawn at display rate. Every shape it
  takes is the same dots rearranging: 3D props, a posable figure, formulas spelled in light.
- **It changes colour with its mood.** Blue at rest. Mint when something went right, gold when it's showing off, violet
  when it thinks, amber when it needs you, orange-red when its temper goes. It always comes back to blue.
- **It performs.** Twenty-five set pieces in a shuffled deck: Euler on a unit circle, a tesseract turning in four
  dimensions, the arc reactor, the Bifrost in every colour it owns, its own Age-of-Ultron origin story. Plus 58 movie
  lines, acted out, never quoted.
- **It nags with style.** Water, stretch, posture, eyes, stand up. Ignore it and the light warms up and the lines get
  shorter. Answer it and it cools down. Two nags take the whole screen.
- **It works with Claude, both ways.** Claude Code reaches it over MCP: every report the day map can write (a day, a week, a month, all time, one person or thing), to-dos, reminders, notes, a word in your ear
  when a session finishes or needs you, its token pace, and drawings of what it's doing. Say `ask claude …` and Morgan
  asks Claude Code and reads you the answer.
- **It reads the room.** Thirty seconds on one screen and it has an opinion about it. Names, numbers and identifiers are
  redacted before anything leaves your Mac; private windows aren't read at all.
- **It understands your day.** Every 30 seconds it reads what you're doing in Slack, the browser, the terminal, the
  editor and Claude, not just which app is open: the channel and who's in it, the PR, the ticket, the repo you cloned,
  the command that failed, what you typed and copied. Every node is classified, linked only to what it's really about,
  and the deep model threads it all into goals: what you were trying to do, how far you got, with whom. A native window:
  the memory map in 3D as glowing spheres you can orbit, a narrative of the day, goals with the why behind them, a timeline, and a
  vector database behind the search. Ask `what did I do today`, or let Claude read it.
- **It keeps your day.** Reminders in plain English, notes, to-dos, a focus timer that stands guard, a morning brief,
  tech headlines, and a searchable history of everything you two said.

## Get it running

There is a disk image for people who just want the app (`scripts/make-dmg.sh` makes it, `scripts/release.sh` publishes it) and a product page in `site/` with the install guide. From source:


```bash
./scripts/run.sh          # builds build/Morgan.app with the Command Line Tools and launches it
./scripts/install.sh      # optional: copy to /Applications so it can launch at login
```

Settings → Brain for the LLM (Anthropic: Claude Haiku 4.5 every day, Sonnet 5 as the deep model for the day map; Gemini's free tier also works), Settings → General → Dev buddy for the Claude hooks.

## Read more

- [MORGAN, the hologram](docs/MORGAN.md) — how the light is drawn, moods and temper, every scene, drawings, full screen.
- [Using Morgan](docs/USING.md) — commands, reminders, notes, focus, news, history, settings, its voice, screen awareness.
- [Morgan and Claude](docs/CLAUDE.md) — the MCP tools, the Claude Code hooks, asking Claude from Morgan.
- [Developing Morgan](docs/DEVELOPMENT.md) — project layout, debug renderers, presets, ideas.
