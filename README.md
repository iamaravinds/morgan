# MORGAN — your pixel desk buddy for macOS

**M**y **O**n-screen **R**eminder, **G**uide **A**nd **N**udger.

A tiny animated pixel-art hero that lives on your desktop, floats over every window (even
fullscreen apps), can be dragged anywhere, remembers what you tell it, nags you to drink water,
cracks jokes, and — if you plug in a free/cheap LLM — actually talks back. Think Clippy, but
it has a healing factor.

Native Swift/SwiftUI. No Xcode project, no signing, no App Store. Builds with the Command Line Tools.

![sprite sheet](docs/sprites.png)

Rows: Stark, Rogers, Parker, Logan. Columns: idle, blink, talk, wave ×2, sleep, happy. Iron Man's eye slits are lights: no brows, no blink.
Idle characters stand still (no bobbing), blink now and then, and glance sideways every ten to twenty seconds.
Art is 64×96 per hero (4× the original density), rasterised from shape primitives by `scripts/gen_characters.py`
(ellipses, polygons, thick lines → text grids), with 2-tone shading. "Smooth edges" (Character tab) applies Scale2x on top.
Turn it off for crisp retro pixels. To add a hero: write a `head` block in the generator, run it, add the id to `Characters.all`.

![web swing](docs/trick_web.png)
![donut](docs/trick_donut.png)

A thrown shield is drawn as a plate seen in flight: a squashed ellipse aligned with its path that wobbles slightly, opening into
the full disc only when it flies straight at the camera or lands in a hand.

Tricks play on a wider transparent canvas around the pet (72×36 coarse cells, so throws have room); the window slides
left if the canvas would run off the screen and slides back afterwards. Frame sheets: `docs/trick_*.png`.
Regenerate with `.build/release/Morgan --render-sheet docs/sprites.png` or `--render-trick web out.png`.

## Other expansions, pick your favourite

| Acronym | Vibe |
|---|---|
| **M**y **O**n-screen **R**eminder, **G**uide **A**nd **N**udger | honest job description |
| **M**ac **O**verlay **R**esident: **G**enial **A**ssistant **N**erd | what it is |
| **M**ischievous **O**bservant **R**obot **G**iving **A**dvice & **N**ags | Deadpool mode |
| **M**emory-**O**riented **R**etro **G**aming **A**ssistant **N**ext-door | pixel nostalgia |

## Build & run

```bash
./scripts/run.sh          # builds build/Morgan.app and launches it
./scripts/install.sh      # copies to /Applications (needed for "Launch at login")
```

First launch: a pixel hero appears bottom-right and a menu-bar icon (its head) appears top-right.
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
| **⌃⌥H** | next hero |
| Leave the Mac idle | it falls asleep (zZ), wakes when you're back. Iron Man sleeps in the Civil War defeat pose: helmet off, propped on one arm on the floor |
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
switch to deadpool     (stark | rogers | parker | logan | wade | banner)
joke  /  time  /  date  /  help  /  wave
do a trick  /  blast  /  hover  /  shield  /  web  /  claws  /  dance  /  smash  /  jump  /  spin  /  moonwalk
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

- **General** — pet name, what it calls you, greet on launch, comment frequency, bubble duration, **bubble & news opacity** (blurred translucent backgrounds, default 78%), quiet hours, **global shortcuts** (chat / trick / next hero, editable, e.g. `cmd+shift+m`), over-fullscreen, launch at login, sleep timeout.
- **Character** — pick a hero (four for now), recolour primary/secondary/accent, size slider, smooth-edges toggle, custom personality text for the LLM.
- **Reminders** — water / stretch / eye-break / posture / stand-up intervals, plus the list of reminders you've set.
- **Sounds** — system sound per event + effects volume; **trick sounds** are synthesised in-app (plasma charge + blast, thrusters, whoosh, shield clang, web thwip/splat, claw snikt, thud, boing, glug, spark, beep, catch, chomp) with their own volume slider and preview buttons.

## Tricks

Each hero has signature moves; everyone shares the generic ones. Auto-played every 6–20 min (configurable), on double-click,
⌃⌥T, or by name. Jumps end in a superhero landing (crouch, fist down, dust).

| Hero | Tricks |
|---|---|
| Stark | **snap** — a bust shot with the helmet off (the open face, battle scuffs, glowing chest arc reactor) and an armoured gauntlet raised alongside — an original design of my own (a five-gem cluster in an original arrangement, not a recreation of a specific film prop or scene). The gems charge slowly, a bright white-out flash on the beat, then the aftermath — spent gems, steam, "Told you I'd handle it." It is his headline act and comes up often when you trigger a trick.| · **suitup** — an original armour-assembly: helmet off by a workbench, plates fly in and lock on with sparks (boots, legs, chest + arc reactor, arms, shoulders), the helmet comes last — he leaps, inverts upside-down, it locks on with a flash, and he rights into a superhero landing, "Suit up complete." (an original suit-up, not a recreation of a specific film scene). · **dogfight** — a team sky-battle: an original grey armoured ally lands back-to-back with him and they clear a drone swarm — his hand pulses then a big chest blast, the ally's shoulder gun then a missile — the ally thrusts away and he returns to standing (the ally is an original design, a recoloured guest). |
| Rogers | **capintro** (his entrance on launch / switch) — throws the shield straight at the camera, it swells until it hits the glass: white-out flash, radial cracks, "CLANG!"; it shrinks back while he crouches, he does one full flip, catches it at the apex, superhero landing · **civilwar** — Iron Man appears on the right (rendered as a second character in his own colours), charges and fires a sustained warm repulsor into Cap's raised shield: white glare, yellow/orange rings, sparks spraying, Cap leaning into it; the beam cuts, Cap winds up and throws, the shield slams Iron Man who tumbles out of frame; Cap catches the rebound and looks at the camera: "I could do this all day." · **shield** — long spinning throw, wall impact, rebound, leap catch, landing · **block** — shield up front, three ricochets |
| Parker | **web** — webs the ceiling straight above him (thwip, splat), climbs the thread hand over hand ("Cardio, but vertical."), hangs by one hand with a small sway ("Just hangin' out."), pulls his phone out with the other hand and scrolls it beside his face, seen edge-on with the screen glow on him ("Priorities." / "Ooh. Mr. Stark posted again."); the phone slips ("No no no—"), tumbles, he webs it mid-fall and reels it back ("Got it. Nobody saw that."), pockets it, lowers himself down the thread and lands normally · **backflip** — crouch, full 360°, landing (also his "jump") · **pull** — webs a big steaming coffee mug on the floor to the right, reels it in hand over hand, raises it, "Mine now." · **teamup** — the airport scene: Iron Man hovers top-left on thrusters, an angry Cap stands right with his shield; Spidey webs Cap's legs ("Hey, Cap! Big fan!"), webs the shield and yanks it over on the thread ("Thanks for the shield, Cap!"), winds up while Iron Man charges, then swings the webbed shield in an overhead arc so it and the long diagonal repulsor hit Cap in the same frame; Cap tumbles off the frame with the shield, Iron Man rockets out the top ("Nice work, kid."), Spidey backflips into a superhero landing, "Thanks, Mr. Stark!" |
| Logan | **closeup** — portrait zoom, eyes narrow, claws burst into frame, SNIKT · **wolf** — unmasked low crouch, claws wide, prowls, rises into two ground-level slashes (Logan never jumps) · **paper** — close-up: a bill with a red DUE stamp is held up in front of his face, claws rise, one slash, it falls in two torn halves, "Yeah. Feels good now." · **heal** — takes a hit, wounds fade, "Healing factor, bub." |
| everyone | jump (with superhero landing) is the only generic filler, and only Cap uses it; Stark's filler is the thruster flight, Spidey and Logan only ever do their own moves. Random picks are 88% hero specials. Reminder-only: **drink** (mask off / rolled up, bottle, three gulps), **watch** (checks the wrist), stretch, look around |

Removed on purpose: spin, moonwalk, run-by — plain left/right movement with nothing to look at.

**Faces.** Cap has an angry face (slanted brows, narrowed eyes, gritted teeth) used whenever he is fighting: bracing in the
Civil War standoff and in the airport team-up.

**Entrances.** Heroes with a signature entrance play it on launch and when you switch to them (Cap: shield at the camera). Others get their opener line.

**Reminders animate.** Water → drink. Stretch/posture → stretch. Eye break → look around. Stand up → jump. Your own
reminders ("remind me to X at 3pm") → checks the watch, then the bubble.

Tricks are keyframe lists in `Sources/Morgan/Sprite/Tricks.swift`. A step = pose + offset + flips + rotation + effects
(coarse `overlay`/`fixed`, fine `fineOverlay`/`fineUnderlay`/`fixedFine`) + ticks + caption + SFX name. Fine effects
(beams, rings, flames, sparks, web net, slash marks, shield, donut, mug) are generated in `Fx`. Body poses (crouch, wolf,
drink, watch, palms) and props (bottle, burger, helmet, watch face) come from `scripts/gen_characters.py`.

**The rig.** Heroic proportions: the head is about a quarter of the height, and each hero has his own physique
(Cap tall, broad-shouldered, narrow waist; Logan short and stocky with the widest shoulders; Parker lean with long legs;
Stark in segmented armour). Bodies are generated per hero from a parametric builder in `scripts/gen_characters.py`:
deltoids, pecs, sternum, abs and obliques are shaded, legs have knee lines and thigh shading, boots have cuffs and soles,
fists have finger lines and glove cuffs. Faces have brows, eyes with whites/iris/catch-light, a shaded nose, mouth and ears;
Cap's cowl has the A, swept wings and a chin strap, Stark's faceplate has a straight top edge, glowing slits and cheek seams,
Parker's mask has teardrop lenses with black rims and a radial web, Logan's has the points, black eye surround and mutton
chops. Unmasked variants (Stark: hair, shades, goatee; Parker: rolled mask; Logan: hair points) and a profile head per hero.
The standing body is an arm-less core; arms, hands and props are separate parts composed per pose, so nothing is erased.
Each hero exports anchor points (raised fist, arm-out hand, hand at the mouth, chest…) and every trick effect is placed
from those, so beams leave the palm and the shield sits in the fist for every physique. Side poses are used only inside
animations (turning to face a wall or boulder); climbing arms are drawn behind the head so the hand shows above it.
Cap's idle face is neutral (the scowl is kept for fights) and his shield hangs from his left forearm only while he stands still.
Masked heroes never open a jaw: Iron Man's faceplate is sealed (talking flares the eye slits), Spider-Man's lenses squint;
Cap and Logan talk with the mouth. Stark's body is armour, not muscle: gold shoulder and bicep plates, collar V, arc-reactor
housing, segmented gold abdomen, hip plate, gold knee and shin plates, panel seams and sheen lines. Logan's mask is one dark
shape that wraps the eyes and sweeps up into the points, with white canted eyes and no pupils.

Sound effects are procedural in `Brain/SFX.swift` (`Morgan --sfx all` previews them).

## Useful stuff

**Focus timer.** `focus 25`, `focus on the PR`, `pomodoro 45` → the hero stands guard for the block: no chatter, quotes, news,
tricks or health nags until it ends (your own reminders still fire). The menu bar shows `🎯 24:59` next to the icon.
When time is up: a hero special as the reward, a line with today's session count and your day streak, a macOS notification,
and a **Break 5 min** button on the bubble. `break`, `break 10`, `stop focus`, `focus status`. Hotkey ⌃⌥F starts or stops.
Defaults live in Settings → General → Focus timer; completed blocks are logged in `memory.json` (`focusLog`).

**Shell notifier.** `scripts/morgan-notify` wraps any command and has the hero report the result with a line in character,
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
hero flinches and shows the line with an **Explain** button that runs it through the LLM. `stop watching log` ends it. The watch
resumes on launch if it was on.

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

Morgan reads the screen it's sitting on. It always keeps a light note of the frontmost app and window for context, and on
request it scans the region behind the pet: say **scan** (or "what's on my screen", "what am I looking at"), or use the menu
**What's on my screen?**. With the LLM connected it reacts in one in-character line about what you're doing; the same context
is quietly fed into chat so answers are aware of what's on screen. Reading window titles and the pixels behind the pet needs
**Screen Recording** permission (System Settings → Privacy) — until it's granted, Morgan falls back to the app name only and
offers to open the settings pane. Toggle it in Settings; OCR uses the Vision framework. `Morgan --scan` prints the context.

## Personality

Each hero has a distinct voice in both modes:

- **Offline (presets)** — persona lines for greeting, water, stretch, posture, reminders, help, news intros and drag reactions, weighted 2× over the shared lines. **Idle chatter is mostly famous film lines**: about two thirds of what the pet says on its own comes from a curated list of the hero's actual dialogue (Stark 74, Rogers 49, Parker 48, Logan 28, PG-13, sourced from MCU/X-Men quote compilations); the rest is memories you told it, shortcut tips, jokes (15 per hero) and the odd time-of-day line. Toggle in Fun → Movie lines. Plus ~50 film quotes each, dropped every ~40 min (Fun tab) and mixed into idle chatter.
- **Openers** — launch and hero switch use the hero's own line (`intro`): "I am Iron Man." / "I can do this all day." (Cap's only opener) /
  "Your friendly neighborhood Spider-Man, reporting in!" / "…Bub."
- **Tips** — now and then the pet mentions a shortcut or command using your live bindings ("Tip: press ⌃⌥SPACE anywhere to talk to me."). Toggle in Fun.
- **LLM** — the system prompt carries a detailed persona: Stark = ego, tech metaphors, random comparisons, "boss"; Rogers = brave, plain-spoken, righteous, "Language."; Parker = nervous nerd, puns, responsibility; Logan = terse, "bub". Override per hero in Character → Personality.

Tricks are keyframe lists in `Sources/Morgan/Sprite/Tricks.swift`: each step is a pose + offset + flips + extra pixels
(sprite-relative `overlay`, canvas-relative `fixed`, or fine-resolution `fineOverlay` for smooth props like the shield and claws)
+ tick count + optional caption/sound (a synthesised SFX name). Adding a trick is ~10 lines.
Trick coordinates are in the coarse 20×24 / 44×36 system; the renderer maps each coarse pixel to a 4×4 block of the 64×96 art.
Sound effects are generated procedurally in `Brain/SFX.swift` (no audio files); `Morgan --sfx all` previews them.

## Tech news

Keyless sources, fetched in parallel and de-duplicated:

- **Hacker News** front page (Algolia API)
- **Reddit** hot posts from your subreddit list (Atom feed; Reddit blocks JSON for non-browser clients)
- **RSS / Atom** feeds: defaults are The Verge, Ars Technica, TechCrunch AI, MIT Tech Review AI. Paste any feed URL.

## Go home

"Go home" (menu bar → *Send Morgan home*, right-click menu, say `go home`, or ⌃⌥G) makes the hero travel from wherever it stands
up to the notch at the top-centre of the screen and disappear. The menu bar then offers *Bring Morgan back*; the hero reappears
at the notch and travels back down to the exact coordinates it left. The route is the hero's own, drawn on a full-screen
click-through overlay:

- **Spidey** leaps to the nearest screen edge and wall-crawls up for half the height in profile (hands and feet on the wall, alternating), then webs the notch and climbs the thread hand over hand. Down: descends the thread to the wall, crawls down, hops off.
- **Iron Man** ignites, rises straight up for ~45% of the height, then arcs like a projectile (leaning into the curve) over and down into the notch. Down: curves out of the notch, descends vertically throttling down, superhero landing.
- **Cap** makes exactly three jumps: two hovering boulders (irregular, cracked, lichen on top, drifting pebbles below) appear close to his line up to the notch; he crouches, flips onto the first, the second, then leaps into the notch. Down: leaps to one wall and slides down it with his back to the wall, hops off, lands.
- **Wolverine** uses one wall: leaps to it, SNIKT, pierces the wall (scratch marks stay) and climbs like an animal — sideways crouch, all fours on the wall, claws in — hauling up in bursts to the top, final leap into the notch. Down: claws dragging down the wall leaving a long scratch with sparks, hops off, lands.

Route previews: `docs/journey_<hero>_up.png` / `_down.png`.

While parked, the pet is silent: no chatter, tricks or news. The parked state survives relaunch. Preview a route with
`Morgan --render-journey parker up out.png`.

## Chat history

`history` (or `history <search>`, the menu item "Chat history…") opens a panel beside the pet listing every exchange, newest
first, with a live search box over both sides of the conversation. Click a row to expand it. Per row: **Continue** (re-anchors
that exchange as the freshest context and reopens the chat so your next message follows on from it), **Copy reply**, **Copy both**.
Footer: **Copy all** (the whole conversation with timestamps) and **Clear history**. Command replies (remember, reminders…) are
logged too. Stored in `memory.json` under `chatLog` (up to 2000 exchanges), separate from the short LLM context window.

**How it shows up.** Every ~90 min the pet pops a short teaser (the hero's one-liner + the top headline) with a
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
  main.swift, AppDelegate.swift        entry, menu, IPC
  Sprite/  PixelSprite.swift           64×96 art in an 80×96 sprite, poses, coarse→fine compose, Scale2x, CGImage rasteriser
           Characters.swift            GENERATED heroes: head art, palette + derived shades, body roles, emblem, persona
           BodyParts.swift             GENERATED body template + raised/extended arm parts + claws + zzz
           Tricks.swift                keyframe tricks (coarse coords + fine props)
  Brain/   SFX.swift                   procedural sound effects (AVAudioEngine)
           HotKeys.swift               global shortcuts (Carbon RegisterEventHotKey)
           SpriteView.swift            SwiftUI Canvas renderer
  Brain/   Brain.swift                 heartbeat: reminders, health nags, chatter, sleep, LLM
           CommandParser.swift         regex commands (remember / remind / call me / …)
           Presets.swift + DefaultPresets.swift
           Memory.swift, Settings.swift, LLMClient.swift, Keychain.swift, Sound.swift, Notifier.swift
  UI/      Panels.swift                floating non-activating NSPanels, drag handling
           PetWindowController.swift   pet + child bubble window, context menu
           BubbleView.swift            speech bubble / chat input
           SettingsView.swift          7-tab settings
           StatusBarController.swift, IconRenderer.swift
scripts/   build.sh, run.sh, install.sh, gen_characters.py (art generator)
```

## Ideas for later (pick and ask)

- **More tricks** — Stark suit-up (armour pieces fly in), Cap salute, Spidey wall-crawl along the screen edge, Hulk vs. Loki floor slam, Deadpool chimichanga break.
- **Pomodoro buddy** — pet "works" beside you, timer in bubble, celebrates breaks.
- **Calendar peek** — EventKit: "Suit up, standup in 5."
- **Git buddy** — watch a repo, roast commit messages called `fix`.
- **End-of-day journal** — asks "what did you ship?" at 6pm, appends to a markdown log.
- **Battery nag** — "Charge me. I mean you. I mean the Mac."
- **Streaks & XP** — hydration streaks; pet's armour glows brighter as you level up.
- **Wander mode** — walks along the bottom edge or sits on the frontmost window's title bar.
- **Throw physics** — fling it and it bounces off screen edges.
- **Petting** — click-and-hold → hearts.
- **Global hotkey** — summon the chat from anywhere.
- **Sticky notes** — `note: buy milk` → tiny pixel sticky-note windows.
- **Now-playing comments** — reacts to what Music/Spotify is playing.
- **Team mode** — two pets that bicker with each other.
- **Random picker / dice** — "pick lunch: pizza, biryani, salad".
- **Weather small talk** — open-meteo, no key needed.
- **News digest** — "what did I miss today?" → LLM summarises the last 10 unseen headlines.
- **More heroes** — Wade and Banner are already drawn (parked); Thor, Black Panther, Groot, Rocket next. A head is a 24×32 text grid + palette.

## Note on the art

The sprites are original 16×24 pixel homages (palette + silhouette cues), not ripped assets, and this
is a local, unpublished personal build. Don't distribute it with the character names/looks.
