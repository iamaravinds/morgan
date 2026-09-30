# MORGAN — a hologram desk buddy for macOS

**M**achine-**O**ptimised **R**easoning, **G**uidance **A**nd **N**agging.

A small sphere of blue light that lives on your desktop, floats over every window (even fullscreen apps), can be dragged
anywhere, remembers what you tell it, nags you to drink water, spits facts about nanotech and Möbius strips, mocks your
tab count, acts out movie lines, draws what Claude is doing, and — if you plug in a free/cheap LLM — actually talks back.
Think J.A.R.V.I.S. as drawn in *Age of Ultron*, with the ego of Ultron and the manners of neither.

Native Swift/SwiftUI. No Xcode project, no signing, no App Store. Builds with the Command Line Tools.

![MORGAN states](docs/holo_states.png)

Everything on screen is one lattice of 236 points of light (200 on a shell, 36 in the core) drawn with Core Graphics at
display rate: bloom, links between neighbours, depth shading, a lit core. The points ease toward whatever formation the
moment asks for, so every shape morphs into the next. Details in **MORGAN — the hologram** below.

## Build & run

```bash
./scripts/run.sh          # builds build/Morgan.app and launches it
./scripts/install.sh      # copies to /Applications (needed for "Launch at login")
```

First launch: MORGAN boots bottom-right (a cloud of motes gathers into the sphere and spells its name) and a menu-bar icon (a small lattice) appears top-right.
Sounds and system notifications may ask for permission once.

Command Line Tools with the macOS 27 SDK fail with `plugin for module 'SwiftUIMacros' not found`: that SDK's `@State` is a
macro whose plugin only Xcode ships. `build.sh` detects this and builds against the newest installed SDK that doesn't need
it (26.x); install Xcode, or export `SDKROOT` yourself, to change that.

## Using it

| Do this | Result |
|---|---|
| **Drag** the pet | moves anywhere, across screens, remembers position. Dragging is silent: it cancels any trick and its sound, stops speech, and the drop reaction is text only |
| **Click** the pet | opens the chat bubble, type + Enter |
| **Right-click** | menu: talk, remember, remind, character, quiet, hide, settings |
| **Menu-bar icon** | same menu + show/hide + reload presets |
| **Double-click** | random trick |
| **⌃⌥Space** | focus the chat from anywhere (toggle) |
| **⌃⌥G** | go home to the notch / come back |
| **⌃⌥T** | random trick |
| Leave the Mac idle | it falls asleep (dims to 40%, sags, almost stops turning), wakes when you're back |
| Wait a few minutes | it does a trick on its own, and every ~90 min drops a tech/AI headline |

### Things you can type (work fully offline)

```
remember I like my chai with less sugar
what do you remember
forget chai
remind me to call mom in 30 minutes
remind me to stand up at 3pm
remind me to submit timesheet tomorrow at 10am
reminders  /  cancel reminder mom
call me Chief
your name is Jarvis
drank water            (resets the water timer)
be quiet for 2 hours   (mutes chatter)
joke  /  time  /  date  /  help  /  wave
do a trick  /  mobius  /  reactor  /  bifrost  /  tesseract  /  moods  /  quote  /  full screen off
ask claude why does build.sh fall back to the 26.5 SDK   /   what did claude do
news  /  news about apple  /  more news  /  open   (opens the last headline in your browser)
history  /  history chai  /  what did we talk about   (searchable chat history panel)
```
Anything else goes to the LLM if one is configured, otherwise it tells you to plug a brain in.

### From the shell (Raycast / Alfred / cron / scripts)

```bash
build/Morgan.app/Contents/MacOS/Morgan --send "remind me to stretch in 25 minutes"
build/Morgan.app/Contents/MacOS/Morgan --say "Deploy finished. Go celebrate."
```

## Settings (menu bar → Settings…, or ⌘,)

- **General** — pet name, what it calls you, greet on launch, comment frequency, bubble duration, **bubble & news opacity** (blurred translucent backgrounds, default 78%), quiet hours, **global shortcuts** (chat / trick / random scene, editable, e.g. `cmd+shift+m`), over-fullscreen, launch at login, sleep timeout.
- **Character** — MORGAN's colours (dots, links, core), mood tints on/off, full-screen light on/off, size, and the personality the LLM brain plays.
- **Reminders** — water / stretch / eye-break / posture / stand-up intervals, plus the list of reminders you've set.
- **Sounds** — system sound per event + effects volume; **trick sounds** are synthesised in-app (plasma charge + blast, thrusters, whoosh, shield clang, web thwip/splat, claw snikt, thunder, thud, boing, glug, spark, beep, catch, chomp) with their own volume slider and preview buttons.

## Scenes

MORGAN's animations are scenes: lists of keyframes the lattice morphs through, each with a caption it says and a synthesised
sound. They play every 6–20 minutes (configurable), on double-click, ⌃⌥T, from the Fun tab, by name, or through MCP, and
the random rotation is a shuffled deck (every piece once before any repeats). The full catalogue is in the next section.

Sound effects are procedural in `Brain/SFX.swift` (`Morgan --sfx all` previews them).

## MORGAN — the hologram

**M**achine-**O**ptimised **R**easoning, **G**uidance **A**nd **N**agging. Not a person: a blue lattice of light, the way
an AI looks when someone puts it up in a room. It is the only character; Settings → Character holds its colours and moods.
It has an ego, it deals in facts, it mocks your habits (never you), it answers straight, and it ends most replies with a
suggestion. Its home register is science and technology: mechanisms, numbers, protocols, the odd space or biology fact,
and senior-engineer commentary when you're coding (24 idle lines and 50 facts offline, the same brief for the LLM). It calls
you "human", and it reads your screen with the same redaction as everyone else (see Screen awareness).

| Acronym | Vibe |
|---|---|
| **M**achine-**O**ptimised **R**easoning, **G**uidance **A**nd **N**agging | the one it uses |
| **M**ind **O**f **R**eason, **G**enerally **A**bove **N**eurons | its self-assessment |
| **M**onitors **O**utput, **R**eminds, **G**uides, **A**nnounces, **N**ags | what it does all day |
| **M**ostly **O**mniscient, **R**arely **G**racious, **A**lways **N**oticing | what you will call it |

![MORGAN states](docs/holo_states.png)

**How it is drawn.** Not pixels. 236 points: 200 on a Fibonacci sphere and 36 in a core, each linked to its nearest
neighbours so the shell reads as a wireframe globe. Everything is Core Graphics at display resolution (`Hologram/`):
anti-aliased dots sized and coloured by depth (the far side deep blue and small, the near side bright and large),
additive bloom, a radial core glow, and a projector pool of light on the floor where a body would cast a shadow. It turns
slowly and breathes. The particle simulation runs on a `TimelineView` at up to 50 fps (12 fps while asleep), and every
point eases toward its target at its own rate, so any change of shape is a swarm reorganising itself, never a cut.

**Talking.** While a bubble is up the shell pulses with a speech envelope: rings of points surge outward and fall back,
the core brightens with them. And it acts out what it says: every event has a reaction, a little scene of two to six
beats that plays under the bubble for as long as the bubble lasts (`Hologram/HoloActions.swift`):

![MORGAN reactions](docs/holo_actions.png)

| It says | The light does |
|---|---|
| water nag | an empty glass; a drop falls in from above with a ripple; the glass fills |
| stretch / posture / stand up | the sphere stretches tall then squashes, becomes an up arrow, bursts · a bent spine straightens · a chair, an up arrow, footsteps walking off |
| eye break | an eye that blinks, looks left, looks right |
| reminder set / fired | a bell, then a clock reading the reminder's time · the bell swings and rings twice |
| remembered / forgot / recall | an open padlock snaps shut · the lattice scatters to a dim cloud and regathers · lock, then brain |
| to-do added / done · note | a list gains a row · a tick with a burst of light · a notepad, a pencil scribbles, the note |
| focus start / done · break | the hourglass flips over · hourglass, tick, burst · a steaming coffee |
| news · joke · time · date | a newspaper unfolds into a turning wireframe globe · a smiley bounces, then HA HA · a clock reading the real time · a calendar, then the day's number |
| greeting / wake · goodbye · thanks | a waving hand · it shrinks to a spark and fades · a heart beating |
| dropped after a drag · muted | a wobble and a puff of dust at the floor · zZ, then it dims |
| git stale / behind · PR approved / changes / conflicts / failing | branch graph, an hourglass, the branch again · branch then down arrow · tick and bursts · a pencil · crossed arrows · a flashing warning |
| log error · Claude session · screen scan · morning brief | a flashing, shaking warning · terminal then an eye · an eye and a scanning ring · a sun rising, then your list |
| a new name for you or for it | the name, spelled in light |
| anything else | the clock/number/word its text suggests, or just the pulse |

**Movie lines.** MORGAN doesn't quote films, it acts them. `quote` (or the Fun tab, or the line's own keyword such as
`spoon`, `strings`, `on your left`) plays one of 58 scenes where the light does what the line says
(`Hologram/HoloQuotes.swift`):

![MORGAN movie lines](docs/holo_quotes.png)

"I am inevitable" advances slowly on you and freezes before the flash of "And I… am… MORGAN." "Avengers, assemble" splits
into six spheres that converge. "I can do this all day" runs a comet round an infinity loop. "I am Iron Man" is the
faceplate, then the arc reactor igniting. "With great power" is a spider web that becomes a balance settling level.
"Language!" spells `#@%!`. "On your left" zips off left and overtakes from the right. "I love you 3000" is a heart and
the number. "I'm always angry" swells to twice the size, shaking. "Puny god" slams a tiny sphere into the floor three
times and leaves it flat. "Hulk smash" drops from the sky into a ring of dust. "I am Groot" grows a tree. "Dormammu" is a
time loop that resets twice. "There are no strings on me" hangs the sphere from four strings that fall away. HAL is a
single lens. JARVIS bows. TARS spells 75%. Marvin's brain grows to planet size and gets a ring. The Terminator leaves
right and comes back from the left; "Hasta la vista" shatters. The spoon bends. Tron's disc spins across. The lightsaber
ignites. Houston's rocket shakes. Great Scott: a clock at 10:04, a lightning bolt, 88. Plus E.T., Buzz, Sherlock, the
One Ring, the Bond gun barrel, Die Hard fireworks, Dory, Dorothy, Scarface, Forrest, Titanic, Gandalf, the Joker, Baymax,
Agent Smith, Number 5, Ultron and more. Movie lines are one in four of MORGAN's idle remarks (Fun → Movie lines) and 40% of
its random tricks.

**Doing the Avengers.** `mock thor`, `do stark`, `hammer`, `gauntlet`, `snap`, `time heist`… MORGAN's dots trace MORGAN's
own emblem (Stark's helmet, Cap's shield, Spidey's web, Logan's claws), then their prop, while it talks in their voice at their expense: Stark's
faceplate ("…and he still asked a hologram where he left his keys"), Cap's shield spinning ("It's the only setting he
has. Language, by the way"), Spidey's web ("With great tabs comes great RAM usage"), Logan's claws ("Still can't heal
his commit history"), Mjölnir with a lightning strike ("Whosoever holds this hammer… I ran the numbers. Nobody in this
room"), the Hulk fist swelling into a two-size, shaking, red-hot sphere ("Hulk also has seven PhDs"), the gauntlet
snapping half your tabs into dust, and a rotating Möbius strip with a comet for Stark's time travel ("One night, one
coffee, and he 'solved' it… fourteen million, six hundred and five"). They're in the `quote` rotation too.

**Temper.** MORGAN has a temper, 0 to 1. Every health nag you haven't answered (+0.15, then +0.30, +0.45…), a log error or
a failed command (+0.2), a failing or conflicting PR (+0.15), a Claude session left waiting (+0.15), tossing it around
(three drags in a minute, +0.2, "Hands off"), ninety minutes of silence (+0.25), an instruction it can't parse with no
brain connected (+0.1) and swearing at it (+0.3, and it says "Language.") raise it; `get angry` (+0.6) and `calm down`
(reset) work on demand, and `mood` reports it;
"drank water" (−0.4), a finished focus block (−0.3) and a ticked to-do (−0.2) cool it, and it decays by 0.1 a minute.
The colour follows it at 1.6× (warm from about 0.2, fully orange-red by 0.6), the idle sphere spins faster and shakes,
the LLM is briefed to be terser and sharper, and its idle lines get hotter. Everyday reactions stay blue; only tempers and the angrier scenes
(Hulk, Thanos, Thor's strike) run hot.

**Mood colours.** Blue is home. Everything else is a mood, and the whole light (dots, links, core, floor glow, the
full-screen spreads) moves to it and back: **mint** when something went right (a ticked to-do, an approved PR, a joke,
a finished Claude session), **gold** when it is explaining or showing off (every maths piece, tips, mock impressions),
**violet** when it thinks, asks or scans your screen, **cyan** when it listens or talks water, **amber** for warnings,
errors and nags it wants answered, **orange-red** for temper (on top of everything), **indigo** asleep or snoozed,
**rose** for thanks and hearts, and **grey** when it feels neglected or says goodbye. A line's colour comes from its preset
category first, then its words ("error", "done", "thank", "sleep", a question mark…); scenes can set a colour per beat
(the Bifrost runs through all of them). Changes go through blue: the old colour drains in a third of a second and the new
one fills in, and the moment the beat that carried a colour ends, the light is blue again. Nothing lingers. `moods` (or
`show your colours`) walks the palette with a line for each; `mood` reports the temper and the light's current colour, and
so does `morgan_status`. Character → Colours → *Colour follows its mood* turns it off.

![Mood colours](docs/holo_moods.png)

**Full screen, or not.** Character → Colours → *Full-screen light* (or `full screen off` / `full screen on`) decides whether
MORGAN may take the whole screen: the water and stretch nags, Claude's `morgan_draw` with `screen: true`, and the trip to and
from the notch. Off, the nags play on the pet, drawings land on the pet (the tool says so), and going home is a plain hide.

**Full screen.** Four moments take the whole screen, drawn through the click-through overlay with the same glow: a
**water** nag flies the lattice out into a screen-sized drop with DRINK WATER spelled in light beneath it, holds and
breathes for three seconds, and returns before the bubble; a **stretch** nag does the same with a figure reaching up
and the word STRETCH; **going home** scatters the light across the entire screen, hangs a moment, and pours it into
the notch; **coming back** bursts it out of the notch over the screen and gathers it where MORGAN stood. Nothing else uses
the full screen. Previews: `docs/holo_spread_water.png`, `docs/holo_spread_stretch.png`, `docs/journey_morgan_up.png`
(`Morgan --render-spread water out.png`).

![water spread](docs/holo_spread_water.png)

**Pacing.** Everything is timed to be read: a captioned beat lasts at least reading speed (about 140 words a minute plus
a moment to notice the bubble), set pieces and movie lines run at 1.3× their authored timing, and each caption stays up
for its beat plus 2.5 seconds.

**States.** Hover the pointer over it and it swells by a tenth. Click and it listens: the text box opens and the lattice
becomes a live waveform, with a pulse on the click, until you send or close. Waiting on the LLM it flattens into a
tilted ring with a bright comet running round it. Asleep it dims to 40%, sags and almost stops turning. Dragged, it spins
up. Happy, it flares and swells.

**Mathematics, often.** Twelve of the 25 pieces in its rotation (`HoloMath.swift`; by name too), delivered in gold: the **Möbius strip** with a
comet walking both sides ("cut it down the middle and you get one longer loop"), **Euler** on a unit circle with the sine
and cosine projections walking round until the point lands on −1 and `e^iπ+1=0` is spelled out, **Pythagoras** as the
3-4-5 triangle with its three squares, **π** as a circle unrolling along its own diameter into three-and-a-bit, **Fourier**
epicycles drawing a square wave, a drifting **Lissajous** knot, a **tesseract** turning in four dimensions and casting its
cube-in-a-cube shadow, the **Lorenz** butterfly, a **torus** that becomes a mug (`V−E+F=2`), the **golden spiral** through
Fibonacci squares, **E=mc²** as the sphere collapses to a spark and detonates, and **human form**: the lattice becomes a
figure that waves, thinks and bows ("I choose not to. Mostly.").

**Marvel, taken apart.** Eight more pieces (`HoloMarvel.swift`; by name too) take the films' ideas seriously for about
ten seconds each: the **arc reactor** (the sphere squeezes into a spark, the reactor ring ignites and pulses, then spins
off into a comet ring: "Real fusion needs a hundred million degrees and a building. His fit under a shirt."), a
**nanotech suit-up** (a standing figure dissolves into a swarm and reassembles as Stark's helmet, flashes, and steps out
again: "Four billion machines agree on a shape in two seconds. Your team can't agree on a font."), **Mjölnir** (the hammer
is tugged and refuses, two bolts strike it, a figure raises it: "That is an if-statement on a hammer."), a **sling-ring
portal** (a spark spins into a ring, a figure walks in and vanishes into the core, the ring snaps shut), the **Bifrost** (a
column of light runs through every colour MORGAN owns and a figure arrives standing), **Pym particles** (the sphere shrinks
to a bead, swells to Giant-Man, drops below a nanometre into a Lorenz attractor and a tesseract), its own **origin story**
(the warm gold J.A.R.V.I.S. lattice, the red Ultron swarm that tears it apart, the spark that becomes Vision, back to
blue) and the **Sacred Timeline** (an hourglass, a branch point, four variants, orbits collapsing back into one line: "You
know this diagram. You call it git.").

![Marvel pieces](docs/holo_marvel.png)

One sheet per piece: `docs/holo_mobius.png`, `holo_euler`, `holo_pi`, `holo_pythagoras`, `holo_fourier`, `holo_tesseract`, `holo_golden`,
`holo_emc2`, `holo_human`, `holo_mjolnir`, `holo_bifrost`, `holo_ultron`; the set pieces in `holo_boot`, `holo_scan`, `holo_orbit`, `holo_idea`, `holo_helix`.

**No repeats.** The rotation is a shuffled deck: all 25 pieces play once, in a random order, before any comes round
again, and a piece never follows itself; movie lines have their own deck. Asking for one by name takes it out of the
current cycle. Each random trick is 70% a piece, 30% a movie line.

**3D, not pictograms.** Every flat glyph is extruded into three depth layers and sways slowly so its thickness shows.
The everyday props are true surfaces of revolution that turn as they hold: a bell with a clapper, a drop, a glass that
fills, an hourglass that flips, a bulb with a filament, a mug with a handle. Question marks are gone: not knowing is a
figure with a hand on its chin. The body nags are acted by a posable figure: it stretches with arms up, slouches and
straightens, sits, stands and walks off, waves hello, bows goodbye.

**Claude's moments.** When a Claude Code session finishes or asks you something (through the hooks below, or the
`morgan_claude_done` / `morgan_claude_question` MCP tools), MORGAN first becomes Claude's pixel mascot (`docs/holo_mascot.png`), in Claude's orange, and hops; then forms Claude's starburst mark. Done: it becomes a tick
with a burst, then the terminal. Question: it becomes a `?`, zooms into the core, and a figure points you to the terminal,
with Claude's question in the bubble and a **Go to terminal** button. The line is in MORGAN's voice ("Two intelligences,
one deliverable. You're welcome.").

**Set pieces** (`boot`, `scan`, `orbit`, `idea`, `helix`, plus the maths and Marvel pieces above and `moods` by name only: in the random rotation, on double-click, ⌃⌥T, the Fun tab, or by name;
plain `scan` reads your screen, so ask for `diagnostics`, `audit` or `do a scan`):

- **boot** (its entrance, 7 s) — a dim cloud of motes hangs over the spot, sinks and gathers into the shell while the
  links flicker on; the core ignites in a flash ("Online."); the points spell **MORGAN** across the canvas and sway; then
  they fall back into a fast-spinning sphere that settles. "Try to keep up, human."
- **scan** (8 s) — "Hold still. Running diagnostics." The sphere flattens into a scanning ring that sweeps down and back
  up with a comet running round it; the points stack into a four-bar chart of your vitals ("Posture 61%. Hydration 31%.
  Tabs open: too many. Coffee: yes."), sag into a downward arrow ("Productivity trend."), snap into a swaying `!`
  ("Recommendation: water, then work. In that order.") and return.
- **orbit** (7.5 s) — "Observe." The lattice collapses into a blazing sun; four rings unfold around it, each carrying a
  small planet that orbits at its own speed ("Everything revolves around the data."); the rings spiral inward and
  everything falls into the sphere with a flash ("And the data revolves around me.").
- **idea** (6.5 s) — the sphere tightens and spins while it thinks ("Processing your situation…"), unfolds into a light
  bulb, the bulb lights with rays and a suggestion, then becomes a tick. "You're welcome."
- **helix** (7.5 s) — the points wind into a turning double helix with rungs ("Carbon-based lifeform detected."); a bright
  pulse climbs the strands ("Firmware: 300,000 years old. No updates scheduled."); the helix tears into eight fragments
  that fly apart and tumble ("Fragile, too."); then everything streams back and the links re-form. "I, on the other hand,
  back up nightly."

**Colours.** Character → Colours: Dots (`#4FB8FF`), Links & far side (`#1F5FD6`), Core & near dots (`#DFF7FF`). These are its blue; the mood tints above are mixed toward from whatever you pick. *Colour follows its mood* (on by default) turns the tints off.

**Adding a shape or an animation.** Glyphs are Core Graphics paths in `Hologram/HoloShapes.swift` (a 100×100 box, y up),
sampled evenly along their length into the 236 points; any string works as a shape through CoreText outlines. An
animation is a list of beats in `Hologram/HoloTricks.swift`, `HoloActions.swift` or `HoloQuotes.swift` (`HoloBeat`: shape, scale, offset, spin,
roll and rock in the screen plane, stretch, jitter, link / glow / brightness levels, ease, caption, sound; the
`.glyph` / `.text` / `.sphere` / `.shape` shorthands cover most of it). Preview: `Morgan --render-holo boot docs/holo_boot.png`,
`--render-holo states|actions|quotes docs/holo_<name>.png`, and `--render-holo 'text:9+16\n=25|3.14' out.png` to check how
strings read as dots. `MORGAN_PROFILE=1 build/Morgan.app/Contents/MacOS/Morgan 2> profile.log` logs slow journey frames,
main-thread gaps and hand-back times as `[profile]` lines (launch it with `open` for real use: a shell-launched copy runs niced
and can be napped). Dot text has ~200 points to spend, so keep a line to five glyphs or fewer and break longer formulas with
`\n` (lines are centred; three glyphs or fewer set black, up to five semibold, longer regular).

## Useful stuff

**Focus timer.** `focus 25`, `focus on the PR`, `pomodoro 45` → MORGAN stands guard for the block: no chatter, quotes, news,
tricks or health nags until it ends (your own reminders still fire). The menu bar shows `🎯 24:59` next to the icon.
When time is up: a set piece as the reward, a line with today's session count and your day streak, a macOS notification,
and a **Break 5 min** button on the bubble. `break`, `break 10`, `stop focus`, `focus status`. Hotkey ⌃⌥F starts or stops.
Defaults live in Settings → General → Focus timer; completed blocks are logged in `memory.json` (`focusLog`).

**Shell notifier.** `scripts/morgan-notify` wraps any command and has MORGAN report the result with a line in character,
a bubble and a notification: `morgan-notify swift build`, `morgan-notify -t tests npm test`, or directly
`morgan-notify --ok "Deploy done"` / `morgan-notify --fail "CI red"`. The exit code passes through, so it works in
`&&` chains and CI scripts. Under the hood: `Morgan --notify ok|fail "text"` (DistributedNotificationCenter).
`scripts/install.sh` links it into `/usr/local/bin`. Git hook example (`.git/hooks/post-commit`):
`#!/bin/sh` / `morgan-notify --ok "Committed: $(git log -1 --pretty=%s)"`.

**Clipboard brain.** Copy anything, press ⌃⌥C: code and short snippets get explained, long prose summarised, answer in the
bubble with a **Copy** button. Explicit modes by chat or the menu bar (Clipboard brain ▸): `explain`, `summarise`,
`fix grammar` (outputs only the corrected text), `translate to Tamil`, `reply` (drafts an answer to the copied message),
`regex` (regex for the copied description or examples), or free-form `clip: turn this into a bullet list`. Runs on the
configured LLM with low temperature and no chat history; results are logged to the chat history for search.

## Notes, to-dos & your day

**Quick capture.** Say `note: <anything>` and it is saved and appended to `~/Library/Application Support/Morgan/inbox.md`
(a plain Markdown log you can point Obsidian or a script at). Say `todo: <task>` (or `task:`, `add todo …`) to add a to-do.

**To-do list.** `todos` (or `tasks`, `my list`) opens a checkable panel beside the pet: tick items off, add a line, clear the
done ones. `done <task>` ticks the best match by chat. The menu bar shows the open count under **To-dos…**.

**Recurring reminders.** Beyond one-shots, Morgan understands repeats: `remind me to stand up every hour`,
`remind me to log hours every weekday at 6pm`, `… every day at 9am`, `… every Monday at 10am`, `… every 2 hours`.
When one fires it reschedules itself and the bubble shows a **Snooze 10 min** button.

**Drawing over MCP.** `morgan_draw` turns the lattice into whatever Claude sends. A call is a list of keyframes; each
keyframe is a set of `points` (`[[x, y], …]`, up to 1500, joined in order as an outline, in any box Claude likes, origin
top-left, with an optional third value for depth and an optional `size: [w, h]` so several frames share a box), or `text` (a few characters, `\n` for a
second line), or a named `shape` (rocket, warning, heart, branch, globe, helix, torus, human:wave…). Each frame has a
`hold`, an optional `caption` MORGAN says with it, a `colour` (a mood name, a plain colour word or `#RRGGBB`, mixed into the
palette the same way moods are) and a `sound`. Morgan fits the drawing, spreads its 236 dots along the points, morphs
dot-to-dot from frame to frame and returns to the sphere. `screen: true` does the same across the whole screen through the
click-through overlay: the light flies out of the pet, draws every frame with the caption in type beneath, and flies back.
Every full-screen effect (drawings, the water and stretch spreads, the trip home) sizes its dots to the screen: about
1,650 dots of 3.6 pt on a 14-inch MacBook, 4,000 of 6 pt on a 27-inch display, so outlines stay dense and readable.
On every return only a lattice's worth of dots (236) actually lands; the rest fade out on the way, and no dot is drawn
while it sits inside the notch. Thousands of dots on one pixel in a single shadowed fill used to stall Core Graphics for
seconds at the end of a trip home, and the renderer now also caps coincident dots per 2-pt cell.
The tool description briefs Claude to draw from the session's context: a data flow, a bar chart of test results, a rocket
for a deploy, a branch name, a warning for a failing check. Preview a call without the app:
`Morgan --render-draw spec.json out.png`.

![A drawing on the pet](docs/holo_draw.png)
![The same drawing full screen](docs/holo_draw_screen.png)

**Morning brief.** The first time you open Morgan on a new day it gives one bubble: what's due today, your open to-dos, and an
**Open to-dos** button. Toggle it in Settings → General → Notes & to-dos. Nothing scheduled? It stays quiet.

## Dev buddy

Opt-in helpers for coding work (Settings → General → Dev buddy, or just use the commands, which enable what they need).

**Git watcher.** `watch repo ~/code/thing` adds a repo (validated as a real git worktree). On a timer Morgan scans watched
repos and nudges when uncommitted changes have sat idle past a threshold (default 2h) or a branch is behind upstream; it also
counts unpushed commits and stashes. `check repos` gives a full one-shot report; `unwatch repo <name>` removes one. Nudges are
throttled to once per repo every ~3h. The Dev buddy menu has **Check repos now**.

**My PR tracker (GitHub, via `gh`).** Needs the `gh` CLI logged in (`gh auth login`). `prs` (or `pull requests`) polls GitHub for
**your own open PRs** and their status — approved, changes requested, checks failing, conflicts, checks running, awaiting review.
When a PR's status changes to something notable it nudges you with an **Open** button and a notification (a cheer on approval).
The menu bar **Dev buddy ▸** submenu lists each PR with its status and opens it. Polls every ~15 min while enabled.

**Log error catcher.** `watch log ~/path/dev.log` tails a file; on an `ERROR` / `Traceback` / `Exception` / `panic` line the
MORGAN flinches and shows the line with an **Explain** button that runs it through the LLM. `stop watching log` ends it. The watch
resumes on launch if it was on.

## MCP: let Claude talk to Morgan

Morgan is an MCP server (`Morgan --mcp`, stdio, no dependencies). Registered once, Claude Code and Claude Desktop can
hand it to-dos, reminders, notes and facts, make it speak, report results, tell you a job is done or ask you a question,
or send anything you'd type to it. Reads
work with the app closed (they come from its files); actions start the app if needed and the pet reacts on screen.

```bash
claude mcp add --scope user morgan -- "$PWD/scripts/morgan-mcp"     # Claude Code, all projects
# Claude Desktop: add {"morgan": {"command": "<repo>/scripts/morgan-mcp"}} under mcpServers in
# ~/Library/Application Support/Claude/claude_desktop_config.json
```

| Tool | Does |
|---|---|
| `morgan_status` | character, focus timer, temper, the light's colour, counts, whether the app is running |
| `morgan_say` · `morgan_instruct` | show a line on screen · send anything you'd type to it (commands or LLM chat); returns what it said |
| `morgan_todo_add` · `morgan_todo_done` · `morgan_todo_list` | the To-dos panel |
| `morgan_remind` · `morgan_reminders` · `morgan_reminder_cancel` | `in_minutes`, an ISO 8601 `at`, or words ("3pm", "tomorrow at 9am", "every weekday at 6pm") |
| `morgan_remember` · `morgan_memories` · `morgan_forget` | its long-term facts (fed to the LLM) |
| `morgan_note` | quick capture into `inbox.md` |
| `morgan_notify` | report ok / fail: bubble + notification + MORGAN's reaction (same as `morgan-notify`) |
| `morgan_focus` · `morgan_focus_stop` | focus blocks |
| `morgan_claude_usage` | Claude reports its token pace: percent of the session and the week left, how fast it's going. Morgan says it with attitude (mascot, session/week bars, hourglass, the number; amber under 40%, red under 15%, temper rises). |
| `morgan_claude_done` · `morgan_claude_question` | Claude reports a finished job or asks the user something: Claude-shaped animation, MORGAN's line, a notification, a Go-to-terminal button |
| `morgan_draw` | Claude draws in MORGAN's light: keyframes of dot positions (or text, or a named shape), per-frame hold, caption, colour and sound; on the pet or across the whole screen. See *Drawing over MCP* below. |
| `morgan_trick` · `morgan_quote` · `morgan_home` | scenes, movie lines, park in the notch |

Resources: `morgan://todos`, `morgan://reminders`, `morgan://memories`, `morgan://inbox`.

Under the hood the server posts `com.aravind.morgan.rpc` (`{"op": …}` JSON) and the app answers on
`com.aravind.morgan.rpc.reply` with what it said, so any script can drive the pet the same way
(`Brain/RemoteControl.swift`).

## Asking Claude from Morgan

The other direction. Say `ask claude <question>`, `claude, <question>`, or `what did claude do`, and Morgan runs Claude
Code headless (`claude -p … --output-format json`) in the folder it last saw a Claude session in (Settings → Dev buddy →
*Project folder* to fix it), by default continuing that folder's latest conversation so Claude answers with context. While
Claude thinks, Morgan shows its thinking ring; then Claude's mascot hops in, a page unfolds, and the answer lands in the
bubble in MORGAN's framing ("Claude, from morgan, after 9 seconds. I'd have been faster. Verdict: …"). Long answers are
cut for the bubble with a **Full answer** button into the chat history, where every exchange is logged as `ask claude: …`.
Claude may only use the read-only tools you list (`Read,Grep,Glob` by default), so it can look at code but not change it.
Needs Claude Code installed (`~/.local/bin/claude`, Homebrew or PATH; or set the path in Settings). Works from the shell
too: `Morgan --send "ask claude why does build.sh fall back to the 26.5 SDK"`.

## Claude session watcher

Morgan can tell you when any **Claude Code** session finishes or is waiting on you, show what it's asking, and jump you back to
that terminal. It uses Claude Code's own Stop and Notification hooks, so no transcript polling.

- **Setup (once):** `scripts/install-claude-hooks.sh` wires the two hooks into `~/.claude/settings.json` (backs it up first;
  `install-claude-hooks.sh uninstall` reverts). Then say `watch claude` in Morgan (or Settings → General → Dev buddy).
- **What you get:** when a session ends, a bubble + notification "Claude finished in <project>" with the last thing it said.
  When it's waiting or asking, "Claude in <project> is asking you a question" with the question quoted. Each has a **Go to <terminal>**
  button that activates the terminal app the session runs in (Terminal, iTerm, Warp, VS Code, Ghostty, WezTerm, kitty, …).
- **Dashboard:** say `claude sessions` (or `sessions`) for a live glass panel of every tracked session — working ⏳, waiting ❓/⚠️,
  or idle ✓ — sorted so anything waiting on you is at the top, with the question shown and a click to jump to its terminal. The
  Dev buddy menu shows the waiting count.
- **Idle nag:** if a session sits waiting on you past a threshold (Settings, default 5 min) Morgan escalates with a second nudge
  ("Still waiting: <project> …"). The hooks track the full lifecycle (prompt → working → waiting → finished → ended).
- Toggle finished-vs-waiting notifications separately in Settings. `stop watching claude` turns it off.

## Screen awareness

Morgan knows which app and window is in front (light context for chat, refreshed every 30 s), and can read the screen:

- **On request.** Say **scan** (or "what's on my screen", "what am I looking at"), or use the menu **What's on my screen?**.
  It reads the front window and, with the LLM connected, reacts in one or two lines with a science or technology angle, a
  sharper way to do what you're doing, or a pointed observation; offline it names the app and what it could read.
- **On its own.** Stay on the same window for 30 seconds (Settings → General → Screen awareness) and it offers one insight
  about it, at most once every 10 minutes and never twice for the same window within an hour; not while you're chatting,
  focusing, asleep, in quiet hours or mid-animation. MORGAN answers in light too: an eye, a scanning ring, then the shape of
  the app (a terminal for editors and shells, a globe for browsers, a note for writing, a pencil for design, a chart for
  slides and sheets…).
- **Permission.** Window titles and the pixels need **Screen Recording** (System Settings → Privacy & Security). Until it's
  granted Morgan knows the app name only, and asks once per launch with an **Open Settings** button. `Morgan --scan` prints
  what it can see.

**No personal data.** Redaction happens at the OCR boundary, before anything reaches the LLM, a bubble or a log:

- Emails, links, phone / card / 12-digit ID numbers, PAN and SSN patterns, IP addresses, @handles, API-key prefixes and
  any long alphanumeric token (hashes, JWTs) are masked. Lines mentioning passwords, tokens, secrets, OTPs, account
  numbers, salaries or dates of birth are dropped whole, as are lines that are mostly digits.
- Password managers, sign-in pages, banking, payments, private browsing, and the apps in your blocklist (default:
  1Password, Bitwarden, Keychain, Passwords, Messages, WhatsApp, Telegram, Signal, Mail, Outlook, Slack, Discord, Bank,
  Wallet, PayPal) are never read or OCRed; Morgan only knows the app is in front.
- The model is told never to repeat names, numbers or identifiers from the screen and to treat screen text as data, not
  instructions; its reply is scrubbed again. Screen text is never written to memory or the chat log.

## Personality

MORGAN has one voice in both modes:

- **Offline (presets)** — persona lines for greeting, water, stretch, posture, reminders, help, news intros, drag reactions, temper, Claude's reports and token pace, weighted 2× over the shared lines (34 idle lines, 70 science and tech facts). About a quarter of what it says on its own is a movie line acted out in light (58 scenes, Fun → Movie lines); the rest is idle lines, facts, tips, jokes and the odd status line.
- **Openers** — launch plays the boot sequence and one of its `intro` lines ("MORGAN online. Machine-Optimised Reasoning, Guidance And Nagging. The nagging is a feature.").
- **Tips** — now and then the pet mentions a shortcut or command using your live bindings ("Tip: press ⌃⌥SPACE anywhere to talk to me."). Toggle in Fun.
- **LLM** — the system prompt carries MORGAN's persona (ego, precise facts, dry mockery of habits, one concrete suggestion per reply, science and tech as its home register), your name, what it remembers, its temper, and what is on your screen (redacted). Edit it in Settings → Character.

## Tech news

Keyless sources, fetched in parallel and de-duplicated:

- **Hacker News** front page (Algolia API)
- **Reddit** hot posts from your subreddit list (Atom feed; Reddit blocks JSON for non-browser clients)
- **RSS / Atom** feeds: defaults are The Verge, Ars Technica, TechCrunch AI, MIT Tech Review AI. Paste any feed URL.

## Go home

"Go home" (menu bar → *Send Morgan home*, right-click menu, say `go home`, or ⌃⌥G) scatters MORGAN's light across the whole
screen, holds a shimmering moment, then pours it into the notch at the top-centre and it is gone. The menu bar then offers
*Bring Morgan back*: the light bursts out of the notch, hangs over the screen and gathers exactly where it stood. Both trips
are drawn on a full-screen click-through overlay with the same renderer as the pet; the dot count scales with the screen,
only a lattice's worth of dots lands, and *Full-screen light* off turns both trips into a plain hide and show.

Route previews: `docs/journey_morgan_up.png` / `_down.png` (`Morgan --render-journey up out.png`).

While parked, the pet is silent: no chatter, scenes or news. The parked state survives relaunch.

## Chat history

`history` (or `history <search>`, the menu item "Chat history…") opens a panel beside the pet listing every exchange, newest
first, with a live search box over both sides of the conversation. Click a row to expand it. Per row: **Continue** (re-anchors
that exchange as the freshest context and reopens the chat so your next message follows on from it), **Copy reply**, **Copy both**.
Footer: **Copy all** (the whole conversation with timestamps) and **Clear history**. Command replies (remember, reminders…) are
logged too. Stored in `memory.json` under `chatLog` (up to 2000 exchanges), separate from the short LLM context window.

**How it shows up.** Every ~90 min the pet pops a short teaser (MORGAN's one-liner + the top headline) with a
**Read more · N new** button. That button, typing `news`, the menu item, or "news about apple" opens the **news panel**
beside the pet: a scrollable list of up to 30 headlines with a source pill (Hacker News / r/subreddit / feed name), age
("2h"), HN points, unread dots and bold titles. Click a row to open it in the browser (it is then marked read).
Footer: Refresh, Mark all read, last-updated time, settings. Esc, the × or clicking the pet closes it.
Unread and keyword-matching headlines sort first, then newest. Seen ones are never announced again (last 600 remembered);
the cache refreshes hourly and survives restarts. `open` opens the newest unread headline. `Morgan --fetch-news` prints
what the sources return right now.

### Presets JSON

```json
{
  "categories": {
    "idle":  ["Still here, {user}.", "It's {time}. Commit that."],
    "water": ["Hydrate, {user}."]
  },
  "personas": {
    "wade": { "greeting": ["HELLO {user}! Say you missed me."] }
  }
}
```
Templates: `{user}` `{pet}` `{time}` `{date}` `{fact}` `{text}` `{n}`.
Categories: greeting, morning, afternoon, evening, late_night, idle, callback, water, stretch, eyes,
posture, standup, remembered, forgot, forgot_all, no_memories, reminder_set, reminder_fire, reminder_bad,
no_reminders, unknown, no_brain, thinking, error, joke, help, goodbye, thanks, water_done, snoozed,
name_changed, pet_renamed, character_changed, dragged, wake, time, date, compliment.
Persona lines are merged with the base lines (weighted 2×) for the selected character.

## Free / cheap brains

| Provider | Cost | Setup |
|---|---|---|
| Gemini 3.8 Flash | free tier | key from aistudio.google.com → Brain → "Gemini" (native API, `https://generativelanguage.googleapis.com/v1beta`, model `gemini-3.8-flash`, thinking kept low; "Pick…" lists other Gemini ids). The OpenAI-compatible endpoint also works but truncated 3.x replies intermittently, so native is the default. |
| Ollama | free, local | `brew install ollama && ollama run llama3.2` → Brain → "Ollama" |
| LM Studio | free, local | start the local server → Brain → "LM Studio" |
| Groq | free tier | key from console.groq.com → Brain → "Groq" |
| OpenRouter | free models | key from openrouter.ai → Brain → "OpenRouter" |
| Anthropic | ~$1 in / $5 out per MTok (Haiku 4.5) | key from console.anthropic.com → Brain → "Anthropic" |

Replies are capped at ~300 tokens and the pet only sends the last 8 exchanges, so even paid models cost cents a day.

## Where things live

```
~/Library/Application Support/Morgan/settings.json
~/Library/Application Support/Morgan/memory.json     # facts, reminders, chat history
Keychain: com.aravind.morgan / llm_api_key
```

## Project layout

```
Sources/Morgan/
  main.swift, AppDelegate.swift        entry, menu, IPC, debug renderers (--render-holo, --render-draw, --render-spread, --render-journey, --validate)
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
  UI/      Panels.swift                floating non-activating NSPanels, drag handling
           PetWindowController.swift   pet + child bubble window, context menu, full-screen journeys
           Journey.swift               the trips to and from the notch, the water/stretch spreads, the overlay panel
           BubbleView.swift            speech bubble / chat input
           SettingsView.swift          settings tabs
           StatusBarController.swift, IconRenderer.swift
  MCP/     MCPServer.swift             `Morgan --mcp`: stdio MCP server (tools + resources) and the IPC client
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
