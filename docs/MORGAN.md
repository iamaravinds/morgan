# MORGAN, the hologram

How the light is drawn and what it does: states, moods, temper, the scenes it plays, the shapes it takes, drawings, Claude's moments, full screen. Back to the [README](../README.md).

## MORGAN — the hologram

**M**achine-**O**ptimised **R**easoning, **G**uidance **A**nd **N**agging. Not a person: a blue lattice of light, the way
an AI looks when someone puts it up in a room. It is the only character; Settings → Character holds its colours and moods.
It has an ego, it deals in facts, it mocks your habits (never you), it answers straight, and it ends most replies with a
suggestion. Its home register is science and technology: mechanisms, numbers, protocols, the odd space or biology fact,
and senior-engineer commentary when you're coding (34 idle lines and 70 facts offline, the same brief for the LLM). It calls
you "human", and it reads your screen with the same redaction as everyone else (see [Screen awareness](USING.md#screen-awareness)).

| Acronym | Vibe |
|---|---|
| **M**achine-**O**ptimised **R**easoning, **G**uidance **A**nd **N**agging | the one it uses |
| **M**ind **O**f **R**eason, **G**enerally **A**bove **N**eurons | its self-assessment |
| **M**onitors **O**utput, **R**eminds, **G**uides, **A**nnounces, **N**ags | what it does all day |
| **M**ostly **O**mniscient, **R**arely **G**racious, **A**lways **N**oticing | what you will call it |

![MORGAN states](holo_states.png)

**How it is drawn.** Not pixels. 236 points: 200 on a Fibonacci sphere and 36 in a core, each linked to its nearest
neighbours so the shell reads as a wireframe globe. Everything is Core Graphics at display resolution (`Hologram/`):
anti-aliased dots sized and coloured by depth (the far side deep blue and small, the near side bright and large),
additive bloom, a radial core glow, and a projector pool of light on the floor where a body would cast a shadow. It turns
slowly and breathes. The particle simulation runs on a `TimelineView` at up to 50 fps (12 fps while asleep), and every
point eases toward its target at its own rate, so any change of shape is a swarm reorganising itself, never a cut.

**Talking.** While a bubble is up the shell pulses with a speech envelope: rings of points surge outward and fall back,
the core brightens with them. And it acts out what it says: every event has a reaction, a little scene of two to six
beats that plays under the bubble for as long as the bubble lasts (`Hologram/HoloActions.swift`):

![MORGAN reactions](holo_actions.png)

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

![MORGAN movie lines](holo_quotes.png)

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

**Temper.** MORGAN has a temper, 0 to 1. An unanswered health nag adds a little (+0.05, never past irritated at 0.35), a log error or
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

![Mood colours](holo_moods.png)

**Full screen, or not.** Character → Colours → *Full-screen light* (or `full screen off` / `full screen on`) decides whether
MORGAN may take the whole screen: the water and stretch nags, Claude's `morgan_draw` with `screen: true`, and the trip to and
from the notch. Off, the nags play on the pet, drawings land on the pet (the tool says so), and going home is a plain hide.

**Full screen.** The water and stretch shows take the part of the screen set in Settings → Reminders (65% by default) and never run over a meeting, a call or a full-screen app; a hand-launched drawing or the trip to the notch takes the whole screen. Four moments take the screen, drawn through the click-through overlay with the same glow: a
**water** nag flies the lattice out into a screen-sized drop with DRINK WATER spelled in light beneath it, holds and
breathes for three seconds, and returns before the bubble; a **stretch** nag does the same with a figure reaching up
and the word STRETCH; **going home** scatters the light across the entire screen, hangs a moment, and pours it into
the notch; **coming back** bursts it out of the notch over the screen and gathers it where MORGAN stood. Nothing else uses
the full screen. Previews: `holo_spread_water.png`, `holo_spread_stretch.png`, `journey_morgan_up.png`
(`Morgan --render-spread water out.png`).

![water spread](holo_spread_water.png)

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

![Marvel pieces](holo_marvel.png)

One sheet per piece: `holo_mobius.png`, `holo_euler`, `holo_pi`, `holo_pythagoras`, `holo_fourier`, `holo_tesseract`, `holo_golden`,
`holo_emc2`, `holo_human`, `holo_mjolnir`, `holo_bifrost`, `holo_ultron`; the set pieces in `holo_boot`, `holo_scan`, `holo_orbit`, `holo_idea`, `holo_helix`.

**No repeats.** The rotation is a shuffled deck: all 25 pieces play once, in a random order, before any comes round
again, and a piece never follows itself; movie lines have their own deck. Asking for one by name takes it out of the
current cycle. Each random trick is 70% a piece, 30% a movie line.

**3D, not pictograms.** Every flat glyph is extruded into three depth layers and sways slowly so its thickness shows.
The everyday props are true surfaces of revolution that turn as they hold: a bell with a clapper, a drop, a glass that
fills, an hourglass that flips, a bulb with a filament, a mug with a handle. Question marks are gone: not knowing is a
figure with a hand on its chin. The body nags are acted by a posable figure: it stretches with arms up, slouches and
straightens, sits, stands and walks off, waves hello, bows goodbye.

**Claude's moments.** When a Claude Code session finishes or asks you something (through the [hooks](CLAUDE.md#claude-session-watcher), or the
`morgan_claude_done` / `morgan_claude_question` MCP tools), MORGAN first becomes Claude's pixel mascot (`holo_mascot.png`), in Claude's orange, and hops; then forms Claude's starburst mark. Done: it becomes a tick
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
`.glyph` / `.text` / `.sphere` / `.shape` shorthands cover most of it). Preview: `Morgan --render-holo boot holo_boot.png`,
`--render-holo states|actions|quotes holo_<name>.png`, and `--render-holo 'text:9+16\n=25|3.14' out.png` to check how
strings read as dots. `MORGAN_PROFILE=1 build/Morgan.app/Contents/MacOS/Morgan 2> profile.log` logs slow journey frames,
main-thread gaps and hand-back times as `[profile]` lines (launch it with `open` for real use: a shell-launched copy runs niced
and can be napped). Dot text has ~200 points to spend, so keep a line to five glyphs or fewer and break longer formulas with
`\n` (lines are centred; three glyphs or fewer set black, up to five semibold, longer regular).


## Scenes

MORGAN's animations are scenes: lists of keyframes the lattice morphs through, each with a caption it says and a synthesised
sound. They play every 6–20 minutes (configurable), on double-click, ⌃⌥T, from the Fun tab, by name, or through MCP, and
the random rotation is a shuffled deck (every piece once before any repeats). The full catalogue is in the next section.

Sound effects are procedural in `Brain/SFX.swift` (`Morgan --sfx all` previews them).


## Go home

"Go home" (menu bar → *Send Morgan home*, right-click menu, say `go home`, or ⌃⌥G) scatters MORGAN's light across the whole
screen, holds a shimmering moment, then pours it into the notch at the top-centre and it is gone. The menu bar then offers
*Bring Morgan back*: the light bursts out of the notch, hangs over the screen and gathers exactly where it stood. Both trips
are drawn on a full-screen click-through overlay with the same renderer as the pet; the dot count scales with the screen,
only a lattice's worth of dots lands, and *Full-screen light* off turns both trips into a plain hide and show.

Route previews: `journey_morgan_up.png` / `_down.png` (`Morgan --render-journey up out.png`).

While parked, the pet is silent: no chatter, scenes or news; the day map keeps recording quietly (no flash). The parked state survives relaunch.
