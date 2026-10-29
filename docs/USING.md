# Using Morgan

Everything Morgan does, from the person's side of the screen. Back to the [README](../README.md).

1. [Install and run](#install-and-run)
2. [The pet](#the-pet)
3. [Reminders, to-dos, notes, focus](#reminders-to-dos-notes-focus)
4. [The day map](#the-day-map)
5. [Claude](#claude)
6. [Dev buddy](#dev-buddy)
7. [Screen awareness](#screen-awareness)
8. [News, history, personality](#news-history-personality)
9. [Settings](#settings)
10. [Data, privacy and where things live](#data-privacy-and-where-things-live)
11. [Troubleshooting](#troubleshooting)

## Install and run

**From the disk image.** Open `Morgan.dmg`, drag MORGAN into Applications. The app is signed by its developer, not through
Apple's notary service, so macOS blocks the first launch of a downloaded copy: open it once, dismiss the dialog, then
System Settings → Privacy & Security → **Open Anyway** (macOS 14 and earlier accept right-click → Open). From a terminal the
same thing is `xattr -dr com.apple.quarantine /Applications/Morgan.app`.

**From source.** Needs macOS 14 or later on Apple silicon and the Xcode Command Line Tools (no Xcode).

```bash
./scripts/run.sh          # builds build/Morgan.app and launches it
./scripts/install.sh      # copies to /Applications (for the Launch-at-login switch in Settings)
```

A locally built app is never blocked by Gatekeeper. If the build complains about `SwiftUIMacros`, that is the macOS 27 SDK
needing Xcode's macro plugin; `build.sh` falls back to the 26.x SDK by itself.

**First launch.** MORGAN boots bottom-right (a cloud of motes gathers into the sphere and spells its name) and a menu-bar
icon appears. It asks for **Accessibility** (to read the text field you type in) and **Screen Recording** (window titles and
on-screen text in the apps you allow); grant both for the day map to be worth anything. Add a model key in Settings → Brain
when you want the narratives (see *Settings*).

**Keeping it running.** `scripts/install-launch-agent.sh` makes launchd start Morgan at login and bring it back after a crash
or a kill, never after you quit it. Only one Morgan runs at a time.

## The pet

| Do this | Result |
|---|---|
| **Drag** the pet | moves anywhere, across screens, remembers its position; dragging is silent |
| **Click** the pet | opens the chat bubble: type and press Enter |
| **Right-click** | the menu: Talk, Ask Claude, Open the day map, Do a trick, Focus, Send home, Quiet for 1 hour, Tell me about my day, What's on my screen, Remember, Remind me, Reminders, news, history, Settings, Quit |
| **Menu-bar icon** | the same menu, plus show/hide |
| **Double-click** | a random trick |
| **⌃⌥Space** | focus the chat from anywhere |
| **⌃⌥G** | go home to the notch / come back |
| **⌃⌥T** | random trick · **⌃⌥F** start or stop a focus block · **⌃⌥C** the clipboard brain |
| Leave the Mac idle | it falls asleep (dims, sags, almost stops turning) and wakes when you are back |
| Wait a few minutes | it does a trick on its own, and every ~90 minutes drops a tech headline |

Things you can type (these work offline):

```
remember I like my chai with less sugar   ·  what do you remember  ·  forget chai
remind me to call mom in 30 minutes       ·  remind me to stand up at 3pm  ·  remind me to submit timesheet tomorrow at 10am
remind me to log hours every weekday at 6pm  ·  reminders  ·  cancel reminder mom
todo: write the release notes  ·  todos  ·  done release notes  ·  note: idea for the map
focus 25 on the PR  ·  break 5  ·  stop focus  ·  focus status
what did I do today  ·  yesterday  ·  day map  ·  sample now
ask claude why does build.sh fall back to the 26.5 SDK  ·  what did claude do  ·  claude sessions
scan  ·  what's on my screen  ·  news  ·  news about apple  ·  more news  ·  open  ·  history chai
drank water  ·  be quiet for 2 hours  ·  call me Chief  ·  your name is Jarvis
joke  ·  time  ·  date  ·  help  ·  wave  ·  do a trick  ·  mobius  ·  tesseract  ·  moods  ·  quote  ·  mood  ·  full screen off
```

Anything else goes to the LLM when one is configured. From a shell, for Raycast, Alfred, cron or scripts:

```bash
build/Morgan.app/Contents/MacOS/Morgan --send "remind me to stretch in 25 minutes"
build/Morgan.app/Contents/MacOS/Morgan --say "Deploy finished. Go celebrate."
morgan-notify swift build                 # MORGAN reports when the command finishes (scripts/install.sh links it)
```

**Temper.** MORGAN keeps a temper from 0 to 1. Ignored nags, errors on screen and swearing warm it a little; answering it
("drank water", a ticked to-do) and time cool it. Calm and irritated stay blue; only a hot temper warms the light and
quickens the idle spin, and nags alone never get it past irritated. `mood` tells you where it stands.

## Reminders, to-dos, notes, focus

**Reminders in plain English.** One-shots (`in 30 minutes`, `at 3pm`, `tomorrow at 10am`) and repeats (`every hour`,
`every weekday at 6pm`, `every day at 9am`, `every Monday at 10am`, `every 2 hours`). When one fires it shows a bubble with a
**Snooze 10 min** button and a macOS notification. Settings → Reminders lists them.

**Reminders from what you send.** When a message leaves a text field (Slack, a chat app in a browser, Mail, anything but a
terminal or a search box) and has a time in it, Morgan reads it for something on your side: a promise ("I'll share the PR
by 3"), a meeting you agreed to ("let's sync after lunch tomorrow", "joining in 10 mins"), a deadline you accepted, or a
"remind me". It sets a reminder a little ahead of a meeting or a deadline, tells you once in a bubble, and keeps who you
told on the reminder, which it repeats when it fires. A time that already passed today means tomorrow. Say `cancel reminder
<words>` if it picked wrong. The everyday model does the reading when one is configured; otherwise the reminder grammar does
what it can. Messages with no time in them never reach a model. Settings → General → Day map turns it off.

**Health nags.** Water, stretch, eyes, posture, stand up, each on its own interval (Settings → Reminders). `drank water`
resets the water timer. Water and stretch fly MORGAN's light out over the screen (the glyph and the words in dots, then back)
at the size set in Settings → Reminders, 65% by default. The light show never runs during a meeting or a call (Zoom, Teams,
Meet, Webex, FaceTime, a huddle), over Keynote or PowerPoint, or over any app in full screen; the nag then comes as a bubble.
Reminders and nags fire even while Morgan is parked in the notch.

**The agenda.** Every twenty minutes the deep model reads the last two weeks of goals and the last week of activities and
typed text and keeps an agenda: to-dos (what you said you would do, what you are waiting on, PRs and tickets mid-way),
standing goals with their state, and dated reminders it noticed. Morgan's window → Agenda shows it; tick, dismiss, or
refresh. Claude reads it through `morgan_agenda`.

**To-dos and notes.** `todo: <task>` adds one; `todos` opens a checkable panel beside the pet; `done <task>` ticks the best
match. `note: <anything>` appends to `~/Library/Application Support/Morgan/inbox.md`, a plain Markdown log.

**Focus timer.** `focus 25`, `focus on the PR`, `pomodoro 45`: MORGAN stands guard for the block (no chatter, quotes, news,
tricks or nags; your own reminders still fire), counts down in the menu bar, and rewards the end with a set piece, the day's
count and a **Break 5 min** button. `break`, `stop focus`, `focus status`; ⌃⌥F starts or stops.

**Morning brief.** The first time Morgan wakes on a new day it gives one bubble: what is due, your open to-dos, an
**Open to-dos** button. Nothing scheduled, nothing said. Settings → General → Notes & to-dos.

**Clipboard brain.** Copy anything and press ⌃⌥C: code gets explained, prose summarised, with a **Copy** button. By chat:
`explain`, `summarise`, `fix grammar`, `translate to Tamil`, `reply`, `regex`, or `clip: turn this into a bullet list`.

## The day map

Morgan watches what you are *doing*, not just which app is open, and works out what you were trying to do.

**Recording.** Every 30 seconds while you are active, if the front app is one you allow (Settings → General → Day map; the
default list is the chat apps, browsers, terminals and editors), it reads the window title and, with Screen Recording, the
text on screen, both redacted at the source. Alongside, once a second, it watches the focused text field (Accessibility) and
the clipboard, so what you typed and copied joins the activity it happened in. Claude Code's hooks report the project and the
prompt of every session directly. Each window is *read* for what that app can tell:

- **Slack**: the channel or DM, the people posting, what you said; bots are tools, not people.
- **Browsers**: GitHub pull requests, issues and repos; Jira tickets; Google Docs and Notion pages; searches; otherwise the page and its site.
- **Terminals**: a Claude Code tab (its project), or a shell at a folder with the commands you ran and whether errors were on screen.
- **Editors**: the workspace and the file, with ticket keys in file names.
- **Claude and Claude Code**: your prompts, the clearest statement of intent the map ever gets.

Every sample folds into the current **activity**, one stretch of doing one thing, with an intent (coding, debugging,
building, reviewing, talking, researching, writing, planning, designing, with Claude, browsing, ops), a project when the
window says, and evidence lines. Each sample shows as a short fast spin with a touch of red; Settings → General → Day map
turns the flash off (the sampling continues).

**Two models.** When an activity closes, the everyday model (Claude Haiku 4.5 by default) gives it a one-line summary,
confirms the intent, writes one sentence on *why*, names the people it missed, and names the **action on each entity**
("asked Priya about the sample item", "merged PR #42 into example-repo", "edited ABC-124.yml"). Every twenty minutes, and on
*Rethink day*, the deep model (Claude Sonnet 5 by default) threads the day into **goals**: what you were trying to do, how
far it got, its steps, its people with one line each on what you two were about, and a short **narrative** of the day.
Without a model, goals are grouped by project and subject with templated titles. Everything the models write is stored; they
run only for new activity.

**Entities are the nodes, your actions are the lines.** The map is drawn from what you acted on. By default it shows the
people you dealt with and the tools you worked in; the lines between them are what you did with whom and where, thicker for
more. Hover a line for the action, click it for the activity. Click a node and the inspector opens on what you were about
together, then a **timeline of every action on it, across all days**, each with the other entities involved. The
**Everything** switch adds tickets, pages, files, docs and topics, folded where names repeat (a page titled with a ticket's
key is that ticket); wide scopes draw the 320 most active with a note on how many more there are, and the search box finds
any of them. **Day, Week, Month and All time** are filters on the same map.

**The window** (menu → Open the day map; Settings is in the same window): a sidebar with Overview (narrative, where the time
went, goals, people, what you acted on), Memory map (2D with pulses of light along the lines, or 3D: drag to orbit, scroll to
zoom, ⌥-drag to pan, double-click to frame, a *Turn* switch), Goals, Agenda, People, Things, Typed & copied, the settings
panes, and every recorded day. The toolbar search asks the vector database ("when did I work on the SDK fallback?" finds
the activity and the day). The window opens on the display your pointer is on, on its own Space, never over an app in full
screen; the green button gives it a full screen of its own; ⌘W closes it and Morgan returns to the menu bar.

**Ask it.** `what did I do today` (or `yesterday`, `my day`) reads the goals with an **Open the map** button; `sample now` takes
a sample immediately. Claude reads the same data through `morgan_report`, `morgan_entity`, `morgan_activities` and
`morgan_recall` (see [CLAUDE.md](CLAUDE.md)); scripts through `Morgan --rpc '{"op":"daymap.report", …}'`.

**Keeping it tidy.** Once at start and every six hours Morgan merges one person's spellings, turns the same name recorded
under two kinds into one, folds half-typed searches into what they looked for, retags titles that were read as people
("Sample Daily Standup") as topics, and drops junk. `daymap.rebuild` re-reads every activity with the current readers; a
minute after launch the everyday model catches up on anything it never read.

## Claude

Both directions, through MCP and Claude Code's hooks; the details are in [CLAUDE.md](CLAUDE.md).

- **It tells you.** When any Claude Code session finishes or is waiting on you: a bubble in MORGAN's voice, a Claude-shaped
  scene, and a **Go to Warp** (or Terminal, iTerm) button that lands on the tab the session ran in. Silent by default: no
  sound and no macOS banner for a finished session (a question still chimes); Settings → General → Dev buddy.
- **It shows the pace.** Claude reports how much of the session and the week is left; MORGAN says it with attitude.
- **Claude reads Morgan.** Your day, week, month or any range as a report; one person's or thing's history; the activity log;
  the agenda; recall by meaning; status.
- **Claude hands Morgan things.** To-dos, reminders, notes, facts, a line to say, a drawing of what it is doing.
- **Ask Claude from Morgan.** `ask claude <question>` runs Claude Code in the last project it saw and reads you the answer.
- `claude sessions` opens a panel of every tracked session: working, waiting, idle, each with a jump to its terminal.

## Dev buddy

Opt-in helpers for coding work (Settings → General → Dev buddy, or just use the commands).

- **Git watcher.** `watch repo ~/code/thing`; Morgan nudges when uncommitted changes sit idle or a branch is behind; `check repos`.
- **Pull requests.** `prs` polls your own open pull requests through `gh` and nudges on approvals, failing checks, conflicts.
- **Log catcher.** `watch log ~/path/dev.log`; on an error line MORGAN flinches and offers to explain it.
- **Shell notifier.** `morgan-notify <command>` or `morgan-notify --ok "Deploy done"` / `--fail "CI red"`.

## Screen awareness

Say **scan** (or use the menu) and Morgan reads the front window and reacts in a line or two; or leave it on one window for
30 seconds and it offers one insight, at most once every ten minutes (Settings → General → Screen awareness). Redaction
happens at the OCR boundary before anything reaches a model, a bubble or a log: emails, links, phone and card numbers,
identifiers, handles, keys and tokens are masked; lines about passwords, secrets, OTPs, accounts or salaries are dropped
whole; password managers, sign-in pages, banking, private browsing and the apps in your blocklist are never read at all.
Screen text is never written to memory or the chat log.

## News, history, personality

**News.** Hacker News, your subreddits and any RSS feed, fetched in parallel and de-duplicated. Every ~90 minutes a short
teaser; `news`, `news about apple`, the menu or the **Read more** button open the panel; `open` opens the newest unread.
Seen headlines are never announced twice. Settings → Fun → Tech news.

**Chat history.** `history` (or `history <search>`) lists every exchange with a live search, **Continue**, **Copy** and
**Clear**. Stored in `memory.json` (up to 2000 exchanges).

**Personality.** One voice in both modes. Offline, persona lines per event (greeting, water, temper, Claude's reports…)
from `presets`; with a model, a system prompt that carries MORGAN's persona, your name, what it remembers and its temper.
Settings → Character chooses the persona; Settings → Presets edits the lines (templates: `{user}` `{pet}` `{time}` `{date}`
`{fact}` `{text}` `{n}`).

## Settings

One window, the same as the day map. Menu → Settings…, or ⌘, while it is open.

- **General**: Names · Behaviour (greetings, chatter, bubble) · Quiet hours · Global shortcuts · Focus timer · Notes & to-dos
  (the morning brief) · Dev buddy (Claude watching, notifications, the project folder) · Day map (on/off, the apps, the
  models, the flash, typing and clipboard capture, reminders from messages, permissions) · Data & retention · Screen
  awareness · Window (launch at login, over full-screen apps).
- **Character**: colours, mood tints, size, the persona the LLM plays.
- **Reminders**: health nag intervals, the full-screen light show and its size, your reminders.
- **Sounds**: a system sound per event, trick sounds and their volume.
- **Brain**: provider (Anthropic, OpenAI, Gemini, Groq, OpenRouter, Ollama, LM Studio), the everyday and deep models, the key
  (kept in `settings.json`, mode 600), a quick setup, *About you*.
- **Usage**: every model call Morgan made (calls, tokens, estimated cost per model and day from an editable price table) and,
  with an optional Anthropic Admin key, the organisation's own usage and cost reports.
- **Memory**: what it remembers, chat history and counters.
- **Presets**: the lines it says, by category and persona, with a try-it box.
- **Fun**: tricks, tips, movie lines, tech news sources.

## Data, privacy and where things live

```
~/Library/Application Support/Morgan/
  settings.json        every setting, the model key included (file mode 600; the Keychain is not used)
  memory.json          facts, to-dos, reminders, chat history, the news cache (capped), counters
  inbox.md             quick-capture notes, plain Markdown
  daymap.sqlite        the day map: activities, people and things, goals, agenda, typed text, embeddings (+ -wal journal)
  daymap.log           what the day map is doing; rolls over to daymap.log.1 at 1 MB
  usage.json           tokens and cost per model and day
  plan-last.txt        the deep model's last agenda reply, for a look when it goes wrong
  Archive/             daymap-YYYY-MM.jsonl: activities, goals and narratives past the archive age, one JSON line each
```

**What is stored.** Per activity: app, window title, identity, label, summary, intent, project, confidence, the why, the
actions per entity, evidence lines and an embedding. The entities (people's names as they appear, channels, projects, repos,
tickets, PRs, pages, files, topics) with their relations. The goals and narrative per day. What you typed and copied, with its
field, window and page. Never the raw screen text, never secure fields, never emails, phone numbers or ids.

**What leaves your Mac.** Only what you choose to send to your own model provider with your own key: short, redacted
descriptions of activities and typed lines, so the models can name actions and thread the day. Turn the models off and
nothing leaves at all. Morgan has no servers, no accounts and no analytics, and sends nothing anywhere else.

**Retention** (Settings → General → Data & retention). Raw 30-second samples expire after 30 days, typed and copied text
after 90, and activities older than a year are written to the archive files and leave the database, with their goals and
narratives. The map and every report keep everything within the archive age. A nightly pass does this, drops duplicate
vectors and compacts the file; *Run maintenance now* does it on the spot. Set an age to 0 to keep that data for ever.
A busy day adds about 1 MB before retention.

**Removing everything.** Quit Morgan, delete the app and the folder above.

## Troubleshooting

- **The map is thin or empty.** Check Accessibility and Screen Recording in System Settings → Privacy & Security; a rebuild
  signed with a new identity needs the grant again. `daymap.log` shows each sample (`sample:`) and why one was skipped.
- **No narratives or actions.** No model key, or the models are off (Settings → General → Day map). Settings → Usage shows
  whether calls are being made; `Morgan --rpc '{"op":"llm.test"}'` pings both models.
- **Morgan vanished.** Install the launch agent; it restarts Morgan after a crash. If it is parked in the notch, the menu's
  *Bring Morgan back* or ⌃⌥G returns it; a restart brings it back too.
- **The Claude button opens the wrong tab.** Warp is walked by window title; the tab must show the project's name (Claude Code
  titles it so while a session runs). Terminal and iTerm are selected by tty, which the hook sends.
- **A reminder it picked out of a message is wrong.** `cancel reminder <words>`; or turn the pickup off in Settings → General → Day map.
