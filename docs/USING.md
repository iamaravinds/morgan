# Using Morgan

Build, run, talk to it, and everything it keeps for you: reminders, notes, to-dos, focus, news, history, settings, its voice, what it sees on your screen. Back to the [README](../README.md).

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


## Settings (menu → Settings…, or ⌘,; the same window as the day map)

- **General** — pet name, what it calls you, greet on launch, comment frequency, bubble duration, **bubble & news opacity** (blurred translucent backgrounds, default 78%), quiet hours, **global shortcuts** (chat / trick / random scene, editable, e.g. `cmd+shift+m`), over-fullscreen, launch at login, sleep timeout.
- **Character** — MORGAN's colours (dots, links, core), mood tints on/off, full-screen light on/off, size, and the personality the LLM brain plays.
- **Reminders** — water / stretch / eye-break / posture / stand-up intervals, plus the list of reminders you've set.
- **Sounds** — system sound per event + effects volume; **trick sounds** are synthesised in-app (plasma charge + blast, thrusters, whoosh, shield clang, web thwip/splat, claw snikt, thunder, thud, boing, glug, spark, beep, catch, chomp) with their own volume slider and preview buttons.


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

**Reminders from what you send.** When a message leaves a text field (Slack, Flock or Teams in a browser, Mail, any app but
a terminal or a search box) and has a time in it, Morgan reads it for something on your side: a promise (“I'll share the PR
by 3”), a meeting you agreed to (“let's sync at 4”, “joining in 10 mins”), a deadline you accepted, or a “remind me”. It sets
a reminder for that time (five minutes before a meeting, fifteen before a deadline), tells you once in a bubble, and keeps
where it came from (“You told Beta Two in Slack at 12:40: …”) on the reminder. Say `cancel reminder <words>` if it picked
up the wrong thing. The everyday model does the reading when one is configured; otherwise the pet's own grammar does what it
can. Settings → General → Day map → *Pick up reminders from messages I send* turns it off; messages with no time in them
never reach the model.

![A drawing on the pet](holo_draw.png)
![The same drawing full screen](holo_draw_screen.png)

**Morning brief.** The first time you open Morgan on a new day it gives one bubble: what's due today, your open to-dos, and an
**Open to-dos** button. Toggle it in Settings → General → Notes & to-dos. Nothing scheduled? It stays quiet.

**The light show.** Drink-water and stretch reminders fly MORGAN's light out over the screen: the glyph and the words
in dots, then back to the pet and the bubble. Settings → Reminders sets how much of the screen it takes (65% by
default) or turns it off. It never runs during a meeting or a call (Zoom, Teams, Meet, Webex, FaceTime, a huddle), over
Keynote or PowerPoint, or over any app in full screen; the reminder then comes as a bubble only. Reminders and the health
nags also fire while Morgan is parked in the notch, as bubbles, and a parked Morgan comes back whenever the app starts:
parking is for now, not for ever.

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

**Back to the tab.** The bubble's *Go to Warp* (or Terminal, iTerm…) button returns to the tab the session ran in:
Terminal and iTerm by tty, Warp by walking its tabs until one names the project. A session that never said which terminal
it was in goes to the last terminal Claude was seen in, else the running terminal whose window names the project; the
Finder is never opened. Tool calls from Claude (`morgan_claude_done`, `morgan_claude_question`) carry the terminal, tab
and folder themselves. The day-map sample is a short fast spin with a touch of red, no shape and no words; Settings → General → Day map turns it off.

## Day map

Morgan watches what you are *doing*, not just which app is open, and works out what you were trying to do. Every 30 seconds
while you are active, if the front app is one of your daily ones (Slack, Chrome, Arc, Safari, the terminals, Cursor, VS Code,
Xcode… editable in Settings → General → Day map), it reads the window title and, with Screen Recording granted, the text on
screen, both redacted at the source. The window is then *read* for what that app can tell:

- **Slack**: the channel or DM (the workspace is context, never a hub), the people posting, what you said; bots are tools, not people.
- **Browsers**: GitHub pull requests, issues and repos; Jira tickets; Google Docs and Notion pages; searches; otherwise the page and its site.
- **Terminals**: a Claude Code tab (its project or session title), or a shell at a folder with the commands you ran
  (`git`, `gh repo clone owner/repo`, `swift build`…), and whether errors were on screen.
- **Editors**: the workspace and the file, with ticket ids in file names.
- **Claude (the app) and Claude Code**: your prompts, the clearest statement of intent the map ever gets. Claude Code's hooks
  tell Morgan the project and the prompt directly, so those sessions are mapped even when the terminal shows only a spinner.
- **Notes, design, mail, calendar**: the document or file.

Every sample folds into the current **activity**: one stretch of doing one thing, identified by what it is (a channel, a page, a
project), so a tab whose title merely flickers stays one activity, and a new channel or page starts another. Each activity
gets an **intent** guessed from the app and the words on screen (coding, debugging, building & testing, reviewing, talking,
researching, writing, planning, designing, with Claude, browsing, ops), a confidence, a project when the window says, and
**evidence**: the commands, prompts, messages, searches and file names that justify it, kept short and redacted.

Each sample is visible: MORGAN spins up in light yellow, sweeps a scanning beam for a second and says "Work log noted."
(Settings → General → Day map turns the announcement off; the sampling continues silently.) Every sample also notes the
frontmost window on each of your other monitors (watched apps only), as context.

**Two models.** When an activity closes, the everyday model (Claude Haiku 4.5 by default) gives it a sharper one-line summary,
confirms or corrects the intent, names the purpose behind it, writes one sentence on *why* it was happening, and adds any
people it missed. Every twenty minutes, and whenever the
dashboard asks, the deep model (Claude Sonnet 5 by default; Settings → Brain → *Deep model*) threads the day's activities into
**goals**: what you were trying to accomplish, each with a title, a summary of how far it got, its steps, its people with one line each on what you and they were about,
and a short **narrative** of the day. Activities are grouped only when they genuinely serve one purpose, even hours apart or across
apps; anything that fits nowhere is its own goal. Without an LLM the goals are grouped by project and subject with templated
titles. *Rethink day* in the window's toolbar (or menu → More → *Rethink my day*) runs it again.

**Entities are the nodes, your actions are the lines.** The map is drawn from the things you acted on: people, projects,
tickets, pull requests, repos, files, documents, pages, channels. Every activity is recorded as *actions on entities* (the
everyday model names each one: "asked Alpha about the sample item", "merged PR #12 into example-repo", "edited ABC-100.yml"), and
each action draws a line between the entities it joined; more actions, thicker line. Apps and sites are context, off the map
unless the *Tools* switch is on. Click an entity and the inspector opens on what it was about and a **timeline of every action
on it**, across all days, each with the other entities involved. In 2D, hover a line to read the action and click it to open
that activity. The Overview lists what you acted on most, with the last action on each; People and Things count the actions.

See it three ways: say `what did I do today` (or `yesterday`, `my day`, `day map`; `sample now` takes a sample immediately) for
the goals with minutes and an **Open the map** button; open **Morgan's window** (menu → *Open the day map*, or ⌘D from the
menu; Settings lives in the same window): a sidebar with Overview, Memory map, Goals, Agenda, People, Things, Typed &
copied, the settings panes, and every recorded day; the day's narrative and goals with their steps; the **memory map** in 2D or 3D
(the entities you acted on as glowing spheres in Morgan's blues, people in gold, hazes around the best-connected, lines for
the actions that joined them). 2D draws it flat with pulses of light running along each line, and names never overlap. 3D: drag to orbit, scroll to zoom, ⌥-drag to pan, double-click to frame everything, click a
sphere and the camera orbits around it (deselect and it goes back to the centre); hazes fade and names thin out as you come
close, so zooming in stays readable. Switches show the activities inside each goal and, in 3D, turn the map slowly; tables of people and things, and an
**inspector** that opens with the context first: **Why** (the purpose behind an activity or goal, what prompted it, who asked
for what) and **With** (the people and channels involved), then for a person **What you were about** (each goal that names
them, with what you discussed and what you said), then the details, relations, evidence and what you typed there; the toolbar search asks the vector database; or let Claude read it through the `morgan_day` tool or the `morgan://day` resource. Days are
browsable back to 90 days ("when did I work on the SDK fallback?" in the search field finds the activity and the day).
The map's cast is the people you dealt with and the tools you worked in, joined by lines for what you did with whom and
where (hover a line for the action; click it for the activity). Tickets, pages, files and topics are the detail: the
**Everything** switch adds them, folded where names repeat (a page titled with a ticket's key is that ticket), and wide
scopes draw the 320 most active with a note on how many more there are. The search box finds any of them.

It is a desktop window: it opens on the display your pointer is on and on its own Space, never laid over an app that is in
full screen, and the green button gives it a full screen of its own. While it is open Morgan shows in the Dock and ⌘-tab like
any app; closing it (⌘W) returns Morgan to the menu bar and the desk.

**A vector database.** Every activity's embedding lives in `sqlite-vec`, a vector database engine compiled into Morgan (no
server, no Python), with true nearest-neighbour queries, behind the window's search and Claude's `morgan_recall` tool. Everything the map holds is also
Claude's to read through MCP: `morgan_report` (a day, week, month, all time or two dates; summary, goals, people, things, actions, typed, days,
agenda, usage; text or JSON), `morgan_entity` (one person's or thing's whole history) and `morgan_activities` (the raw log, filtered and paged).

**What you type, and what you copy.** Beyond the 30-second samples, Morgan watches the focused text field of the front app
through the Accessibility API, once a second while you are active: the Slack composer, Claude's prompt box, the browser's
address bar and search boxes, any text field in any app. When you pause, submit (the field empties) or move on, the text is
saved with what was around it (the field's label, the window, the page URL, the app) and joins the activity it happened in as
evidence; a longer version of the same text replaces the earlier save. Every clipboard change with text is saved too, as
"copied". Secure fields and anything labelled password, code, card or key are never read; a lone run of letters and digits
that looks like a token is skipped; Claude Code's own footer lines are ignored; emails, phone numbers and ids are scrubbed;
`@handles` are kept, because they are people. Needs Accessibility for Morgan (Settings → General → Day map → Grant). Screen text is captured through ScreenCaptureKit, leaving Morgan's own windows out.

**What the models write is kept.** Every activity's summary, intent, purpose and why, and every day's goals (title, summary,
steps, people with their contexts, member activities) and narrative are stored in the database (`spans`, `goals`, `day_meta`),
so the map and the inspector read them back without calling the models again; they only run for new activity or on *Rethink*.

**Catching up.** A minute after launch Morgan hands the everyday model any activity of the last three days it never read (no
summary, no why), so older entries fill in too; `Morgan --rpc '{"op":"daymap.backfill","days":"7"}'` reaches further back.

**Keeping the map tidy.** Once at start and every six hours Morgan merges one person's spellings (a handle, a first name, a
full name), turns half-typed searches into mentions of what they were looking for, folds topics that are really projects or
tools and pages that are really documents, turns branch names out of the repos and typed domains into sites, and drops junk
(bots, ".env" as a project, fragments, shell prompt lines, Claude Code's own system notices). The same name recorded under two kinds ("example-org" as a repo and a project, "#12" as a pull request and a ticket) becomes one entity, and a page titled with a ticket key folds into that ticket, so each thing is one node with one history. `Morgan --rpc '{"op":"daymap.tidy"}'` runs it now. After Morgan learns to
read a window better, `daymap.rebuild` re-reads every recorded activity with the current readers and merges fragments; goals,
narratives and everything the models added are kept.

What is stored (`~/Library/Application Support/Morgan/daymap.sqlite`, readable only by you; every day is kept, the window shows one
day at a time and the sidebar lists them all): per activity the app, window title, identity, label, summary, intent, project,
confidence, the why, evidence lines and embedding; per sample the app and title; the
entities (people's names as they appear, channels, projects, repos, tickets, PRs, pages, files, searches, commands) with
their relations to activities and to each other; the goals and narrative per day; what you typed and copied, with its field,
window and page. Never the raw screen text, never secure fields, never emails, phone numbers or ids. Sign-in, banking and
password windows are never read. Turn it off in Settings → General → Day map. A short `daymap.log` beside the database
records each sample, each activity, and what the models said, for when the map looks empty.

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


## Usage & cost

Settings → *Usage* counts every model call Morgan makes (chat, clipboard brain, news, the day map's two models):
calls and tokens for today, the last seven days and all time, per model, with an estimated cost from an editable price table
(USD per million tokens, `model=in/out`; cache reads at a tenth of the input price). That is Morgan's own count. A regular
API key cannot read its own usage or balance, so the pane also takes an optional **Admin API key** (console.anthropic.com →
Settings → Admin keys) and fetches the organisation's usage report (tokens by model, daily buckets) and cost report for the
last 30 days, as Anthropic reports them, for every key in the organisation. Credits or balance are not reported by either API.
The last response's rate-limit headroom is shown too. Data lives in `usage.json` beside the settings.

## Where things live

```
~/Library/Application Support/Morgan/
  settings.json        every setting, the model key included (file mode 600; the Keychain is not used)
  memory.json          facts, to-dos, reminders, the news cache (capped), counters
  inbox.md             quick-capture notes, plain Markdown
  daymap.sqlite        the day map: activities, people and things, goals, agenda, typed text, embeddings (+ -wal journal)
  daymap.log           what the day map is doing; rolls over to daymap.log.1 at 1 MB
  usage.json           tokens and cost per model and day
  plan-last.txt        the deep model's last agenda reply, for a look when it goes wrong
  Archive/             daymap-YYYY-MM.jsonl: activities, goals and narratives past the archive age, one JSON line each
```

**How much it grows.** A busy day adds about 200 activities, 400 samples and 60 typed entries, roughly 1 MB; three weeks
came to 16 MB. **Retention** (Settings → General → Data & retention) keeps that flat: raw 30-second samples expire after
30 days, typed and copied text after 90, and activities older than a year are written to the archive files and leave the
database, their goals and narratives with them. The map and every report keep everything within the archive age; the
archive files stay readable by hand or by any script. The nightly pass also drops duplicate vectors, folds the journal
back and compacts the file; *Run maintenance now* does it on the spot and says what it did, and `Morgan --rpc
'{"op":"daymap.maintain"}'` does the same from a shell. Set an age to 0 to keep that data for ever.

**Staying up.** `scripts/install-launch-agent.sh` makes launchd start Morgan at login and bring it back after a crash or a
kill (never after you quit it). Only one Morgan runs at a time: a second copy hands over to the first. ⌘Q while the Morgan
window is up closes the window; Quit is in the menu.
