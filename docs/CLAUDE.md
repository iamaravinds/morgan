# Morgan and Claude

Both directions: Claude reaches Morgan over MCP and hooks; Morgan asks Claude and shows the answer. Back to the [README](../README.md).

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
| `morgan_day` | What the user did today (or on a date): the narrative and goals (what they were trying to do), then every entity they acted on (people, tickets, PRs, repos, projects, files) with its actions in order, and what was typed or copied. Also `morgan://day`. Works with the app closed. |
| `morgan_report` | Everything recorded over a **day, week, month, all time or two dates**: sections `summary`, `goals`, `people`, `things`, `actions` (every entity with its actions in order), `typed`, `days`, `agenda`, `usage`, or `all`; filters `entity`, `kind`, `query`; `format=json` for programs |
| `morgan_entity` | One person's or thing's whole history: what you were about, what it was acted on with, a timeline of every action by day; forgiving name match; default all time |
| `morgan_activities` | The raw activity log with filters (`app`, `intent`, `project`, `entity`, `kind`, `query`), paged; JSON adds evidence and entity actions |
| `morgan_agenda` | The user's agenda inferred from everything recorded: open to-dos (what they said they would do, what they wait on, PRs and tickets mid-way), standing goals with state and next step, dated reminders; plus what they told Morgan directly. Works with the app closed. |
| `morgan_recall` | Ask the day map a question: nearest-neighbour search over every activity's embedding (and what was typed) in Morgan's embedded vector database; returns the closest activities with time, app, summary, intent, project and people. Works with the app closed. |
| `morgan_claude_usage` | Claude reports its token pace: percent of the session and the week left, how fast it's going. Morgan says it with attitude (mascot, session/week bars, hourglass, the number; amber under 40%, red under 15%, temper rises). |
| `morgan_claude_done` · `morgan_claude_question` | Claude reports a finished job or asks the user something: Claude-shaped animation, MORGAN's line, a notification, a Go-to-terminal button |
| `morgan_draw` | Claude draws in MORGAN's light: keyframes of dot positions (or text, or a named shape), per-frame hold, caption, colour and sound; on the pet or across the whole screen. See *Drawing over MCP* below the table. |
| `morgan_trick` · `morgan_quote` · `morgan_home` | scenes, movie lines, park in the notch |

Resources: `morgan://todos`, `morgan://reminders`, `morgan://memories`, `morgan://inbox`, `morgan://day`, `morgan://week`, `morgan://month`, `morgan://days`, `morgan://agenda`, `morgan://usage`; templates `morgan://report/{period}[/{section}]`, `morgan://day/{date}`, `morgan://entity/{name}`, `morgan://activities/{period}` (add `.json` for JSON). The same reports answer `Morgan --rpc '{"op":"daymap.report", …}'` with the same arguments plus `what` = report | entity | activities.

Under the hood the server sends `{"op": …}` JSON to the app's local Mach message port (`com.aravind.morgan.port`) and gets
the answer back in the same call; distributed notifications (`com.aravind.morgan.rpc` / `.rpc.reply`) remain as the
fallback for an app without the port. `Morgan --rpc '{"op": …}'` drives the pet the same way from any script; the ops are
listed in [DEVELOPMENT.md](DEVELOPMENT.md). The `morgan_claude_done` and `morgan_claude_question` tools fill in the terminal,
the tab and the folder from the MCP server's own environment, so the button back to the terminal works even when Claude does
not pass them.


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

- **Setup (once):** `scripts/install-claude-hooks.sh` wires four hooks into `~/.claude/settings.json` (Stop, Notification,
  UserPromptSubmit, SessionEnd; it backs the file up first and `install-claude-hooks.sh uninstall` reverts). The prompt hook
  feeds the day map; the others drive the announcements. Then say `watch claude` in Morgan (or Settings → General → Dev buddy).
- **What you get:** when a session ends, a bubble "Claude finished in <project>" with the last thing it said, no sound and no
  macOS banner unless you turn them on. When it is waiting or asking, "Claude in <project> is asking you a question" with the
  question quoted, with a chime. Each has a **Go to <terminal>** button that lands on the session's own tab (see below).
- **Dashboard:** say `claude sessions` (or `sessions`) for a live glass panel of every tracked session — working ⏳, waiting ❓/⚠️,
  or idle ✓ — sorted so anything waiting on you is at the top, with the question shown and a click to jump to its terminal. The
  Dev buddy menu shows the waiting count.
- **Idle nag:** if a session sits waiting on you past a threshold (Settings, default 5 min) Morgan escalates with a second nudge
  ("Still waiting: <project> …"). The hooks track the full lifecycle (prompt → working → waiting → finished → ended).
- Toggle finished-vs-waiting notifications separately in Settings. `stop watching claude` turns it off.

## Finishing quietly, and landing on the right tab

A finished session makes no sound and posts no macOS notification banner: the bubble, the light and the **Go to terminal**
button are the announcement (a *question* still chimes; Settings → Dev buddy has a toggle if you want banners too). The
button brings forward the session's own tab, not just the app. Terminal.app and iTerm2 select the tab by its tty, which the
hook sends. Warp exposes nothing of its windows or menus through Accessibility, so Morgan reads Warp's window title from the
window server (Claude Code titles the tab with the project) and steps through the tabs with Warp's own shortcut (⌘⇧], then
⌘` for the next window) until the title names the project, stopping back where it started if nothing matches. A session
that never said which terminal it ran in goes to the last terminal Claude was seen in, else to the running terminal whose
window names the project. The Finder is never opened. `Morgan --rpc '{"op":"claude.focus","dry":true,"term":"WarpTerminal",
"cwd":"…"}'` reports what the walker sees without pressing anything.
