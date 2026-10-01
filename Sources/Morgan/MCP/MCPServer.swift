import AppKit

/// `Morgan --mcp`: a Model Context Protocol server over stdio (JSON-RPC 2.0, one message per line), no dependencies.
/// Claude Code and Claude Desktop launch it and call its tools to hand Morgan to-dos, reminders, notes, facts and
/// instructions, or to have it speak and report. Reads come straight from Morgan's own files (they work with the app
/// closed); actions go to the running app over DistributedNotificationCenter, so the pet reacts on screen, and the app
/// is started if it isn't running. stdout carries JSON-RPC only; anything else goes to stderr.
final class MCPServer {
    static let version = "0.1.0"
    private let out = FileHandle.standardOutput
    private let writeLock = NSLock()
    private let ipc = MorganIPC()

    func run() -> Never {
        Thread { [self] in
            while let line = readLine(strippingNewline: true) {
                let t = line.trimmingCharacters(in: .whitespaces)
                if !t.isEmpty { handle(t) }
            }
            exit(0)                                                        // the client closed our stdin
        }.start()
        RunLoop.main.run()                                                 // keeps DistributedNotificationCenter replies flowing
        exit(0)
    }

    private func send(_ obj: [String: Any]) {
        guard let data = try? JSONSerialization.data(withJSONObject: obj) else { return }
        writeLock.lock(); defer { writeLock.unlock() }
        out.write(data); out.write(Data([0x0A]))
    }
    private func reply(_ id: Any, _ result: Any) { send(["jsonrpc": "2.0", "id": id, "result": result]) }
    private func fail(_ id: Any, _ code: Int, _ message: String) { send(["jsonrpc": "2.0", "id": id, "error": ["code": code, "message": message]]) }

    private func handle(_ line: String) {
        guard let data = line.data(using: .utf8), let msg = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            fail(NSNull(), -32700, "Parse error"); return
        }
        let method = msg["method"] as? String ?? ""
        let params = msg["params"] as? [String: Any] ?? [:]
        guard let id = msg["id"] else { return }                           // a notification (initialized, cancelled…): nothing to answer
        switch method {
        case "initialize":
            let asked = params["protocolVersion"] as? String ?? "2024-11-05"
            let supported = ["2024-11-05", "2025-03-26", "2025-06-18"]
            reply(id, [
                "protocolVersion": supported.contains(asked) ? asked : "2024-11-05",
                "capabilities": ["tools": ["listChanged": false], "resources": ["subscribe": false, "listChanged": false]],
                "serverInfo": ["name": "morgan", "version": MCPServer.version],
                "instructions": "Morgan is the user's desktop pet: MORGAN, a blue hologram of dots. Use these tools to give it to-dos, reminders, notes and facts to remember, to make it say something to the user, to report a result, to send any instruction you would type to it, or to draw shapes and animations in its light (morgan_draw) from what this session is doing. It reacts on the user's screen. Reads work with the app closed; actions start it if needed.",
            ])
        case "ping":
            reply(id, [String: Any]())
        case "tools/list":
            reply(id, ["tools": MCPTools.all.map(\.schema)])
        case "tools/call":
            let name = params["name"] as? String ?? ""
            let args = params["arguments"] as? [String: Any] ?? [:]
            guard let tool = MCPTools.all.first(where: { $0.name == name }) else { fail(id, -32602, "Unknown tool: \(name)"); return }
            let r = tool.run(args, ipc)
            reply(id, ["content": [["type": "text", "text": r.text]], "isError": r.isError])
        case "resources/list":
            reply(id, ["resources": MCPResources.all.map { ["uri": $0.uri, "name": $0.name, "description": $0.description, "mimeType": "text/plain"] }])
        case "resources/read":
            let uri = params["uri"] as? String ?? ""
            guard let res = MCPResources.all.first(where: { $0.uri == uri }) else { fail(id, -32602, "Unknown resource: \(uri)"); return }
            reply(id, ["contents": [["uri": uri, "mimeType": "text/plain", "text": res.read()]]])
        case "resources/templates/list": reply(id, ["resourceTemplates": []])
        case "prompts/list": reply(id, ["prompts": []])
        default: fail(id, -32601, "Method not found: \(method)")
        }
    }
}

// MARK: - Talking to the running app

/// Request/reply over DistributedNotificationCenter: `com.aravind.morgan.rpc` carries {"op": …} JSON, the app answers on
/// `com.aravind.morgan.rpc.reply` with the same id.
final class MorganIPC {
    private let lock = NSLock()
    private var pending: [String: (String) -> Void] = [:]

    init() {
        DistributedNotificationCenter.default().addObserver(forName: Notification.Name("com.aravind.morgan.rpc.reply"), object: nil, queue: .main) { [weak self] n in
            guard let self, let id = n.userInfo?["id"] as? String, let json = n.userInfo?["json"] as? String else { return }
            lock.lock(); let cb = pending.removeValue(forKey: id); lock.unlock()
            cb?(json)
        }
    }

    /// One round trip; nil when nothing answered in time (the app is not running).
    func call(_ op: String, _ args: [String: Any] = [:], timeout: TimeInterval = 4) -> [String: Any]? {
        var payload = args
        payload["op"] = op
        guard let data = try? JSONSerialization.data(withJSONObject: payload), let json = String(data: data, encoding: .utf8) else { return nil }
        let id = UUID().uuidString
        let sem = DispatchSemaphore(value: 0)
        var result: [String: Any]?
        lock.lock()
        pending[id] = { reply in result = (try? JSONSerialization.jsonObject(with: Data(reply.utf8))) as? [String: Any]; sem.signal() }
        lock.unlock()
        DistributedNotificationCenter.default().postNotificationName(Notification.Name("com.aravind.morgan.rpc"), object: nil, userInfo: ["id": id, "json": json], deliverImmediately: true)
        if sem.wait(timeout: .now() + timeout) == .timedOut {
            lock.lock(); pending[id] = nil; lock.unlock()
            return nil
        }
        return result
    }

    /// Start Morgan.app if it isn't answering, and wait until it does.
    func ensureRunning() -> Bool {
        if call("status", timeout: 1.5) != nil { return true }
        var candidates: [URL] = []
        if Bundle.main.bundleURL.pathExtension == "app" { candidates.append(Bundle.main.bundleURL) }          // we run from inside the bundle
        candidates += ["/Applications/Morgan.app", NSHomeDirectory() + "/Applications/Morgan.app"].map { URL(fileURLWithPath: $0) }
        guard let app = candidates.first(where: { FileManager.default.fileExists(atPath: $0.path) }) else { return false }
        NSWorkspace.shared.openApplication(at: app, configuration: NSWorkspace.OpenConfiguration()) { _, _ in }
        for _ in 0..<16 {
            Thread.sleep(forTimeInterval: 0.5)
            if call("status", timeout: 1) != nil { return true }
        }
        return false
    }
}

// MARK: - Morgan's files (reads that work with the app closed)

enum MorganFiles {
    /// Nearest activities to a question, from the vector table (works with the app closed).
    static func recall(_ query: String, k: Int) -> String {
        guard !query.isEmpty else { return "query is required" }
        guard FileManager.default.fileExists(atPath: GoldfishStore.file.path), let store = GoldfishStore(readOnly: true) else { return "No day map yet." }
        let v = GoldfishText.embed(query)
        let hits = store.nearestSpans(v, k: max(1, min(25, k)))
        let typed = store.nearestInputs(v, k: max(1, min(10, k)))
        guard !hits.isEmpty || !typed.isEmpty else { return store.vecOK ? "Nothing close to that in the day map." : "The vector engine isn't available in this build." }
        let f = DateFormatter(); f.dateFormat = "EEE d MMM HH:mm"
        let typedLines = typed.compactMap { hit -> String? in
            guard let i = store.input(hit.0) else { return nil }
            return "\(f.string(from: Date(timeIntervalSince1970: i.ts))) · typed in \(i.app) (\(i.field))\(i.url.isEmpty ? "" : " · \(i.url.prefix(50))"): \(i.text.prefix(160))" + String(format: " · d=%.2f", hit.1)
        }
        return (typedLines.isEmpty ? "" : "Typed:\n" + typedLines.joined(separator: "\n") + "\n\nActivities:\n") + hits.compactMap { hit -> String? in
            guard let sp = store.span(hit.0) else { return nil }
            let people = store.entityRows(from: sp.start, to: sp.end + 1).filter { $0.kind == .person && $0.links.contains { $0.span == sp.id } }.map(\.name)
            return "\(f.string(from: Date(timeIntervalSince1970: sp.start))) · \(sp.app) · \(sp.summary.isEmpty ? sp.label : sp.summary) · \(sp.intentValue.label.lowercased())\(sp.project.isEmpty ? "" : " · \(sp.project)") (\(GoldfishReport.mins(sp.minutes)))" + (people.isEmpty ? "" : " · with \(people.joined(separator: ", "))") + String(format: " · d=%.2f", hit.1)
        }.joined(separator: "\n")
    }
    /// The day map as text, straight from the store (works with the app closed).
    static func day(_ spec: String) -> String {
        var date = Date()
        if spec == "yesterday" { date = Calendar.current.date(byAdding: .day, value: -1, to: Date())! }
        else if let d = GoldfishReport.dayFormat.date(from: spec) { date = d }
        guard FileManager.default.fileExists(atPath: GoldfishStore.file.path), let store = GoldfishStore(readOnly: true) else { return "No day map yet (nothing recorded)." }
        return GoldfishReport.graph(for: date, store: store).text()
    }
    static func memory() -> MemoryData? {
        let dec = JSONDecoder(); dec.dateDecodingStrategy = .iso8601
        return (try? Data(contentsOf: MemoryStore.file)).flatMap { try? dec.decode(MemoryData.self, from: $0) }
    }
    static func settings() -> SettingsData { Settings.shared.data }
    static func inbox() -> String { (try? String(contentsOf: Settings.dir.appendingPathComponent("inbox.md"), encoding: .utf8)) ?? "" }
    static let when: DateFormatter = { let f = DateFormatter(); f.dateStyle = .medium; f.timeStyle = .short; return f }()

    static func todos(includeDone: Bool) -> String {
        guard let m = memory() else { return "No memory file yet." }
        let items = m.todos.filter { includeDone || !$0.done }
        if items.isEmpty { return includeDone ? "No to-dos." : "No open to-dos." }
        return items.map { "- [\($0.done ? "x" : " ")] \($0.text)" }.joined(separator: "\n")
    }
    static func reminders() -> String {
        guard let m = memory(), !m.reminders.isEmpty else { return "No reminders pending." }
        return m.reminders.map { "- \(when.string(from: $0.fireAt)) — \($0.text)" + ($0.recurLabel.map { " (\($0))" } ?? "") }.joined(separator: "\n")
    }
    static func memories() -> String {
        guard let m = memory(), !m.facts.isEmpty else { return "Nothing remembered yet." }
        return m.facts.map { "- \($0.text)" }.joined(separator: "\n")
    }
}

// MARK: - Tools

struct MCPTool {
    let name: String
    let description: String
    let properties: [String: Any]
    let required: [String]
    let run: ([String: Any], MorganIPC) -> (text: String, isError: Bool)
    var schema: [String: Any] {
        ["name": name, "description": description, "inputSchema": ["type": "object", "properties": properties, "required": required]]
    }
}

enum MCPTools {
    private static func s(_ d: String) -> [String: Any] { ["type": "string", "description": d] }
    private static func n(_ d: String) -> [String: Any] { ["type": "number", "description": d] }
    private static func b(_ d: String) -> [String: Any] { ["type": "boolean", "description": d] }
    private static func str(_ a: [String: Any], _ k: String) -> String { (a[k] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }
    private static func ok(_ t: String) -> (text: String, isError: Bool) { (t, false) }
    private static func err(_ t: String) -> (text: String, isError: Bool) { (t, true) }
    private static let notRunning = "Morgan isn't running and couldn't be started. Open Morgan.app (build/Morgan.app or /Applications/Morgan.app) and try again."

    /// Run an op on the live app and describe what it said back.
    private static func act(_ ipc: MorganIPC, _ op: String, _ args: [String: Any], then: (([String: Any]) -> String)? = nil) -> (text: String, isError: Bool) {
        guard ipc.ensureRunning() else { return err(notRunning) }
        guard let r = ipc.call(op, args) else { return err("Morgan didn't answer in time.") }
        if (r["ok"] as? Bool) == false { return err(r["error"] as? String ?? "Morgan refused.") }
        let said = (r["said"] as? [String] ?? []).filter { !$0.isEmpty }
        var text = then?(r) ?? ""
        if !said.isEmpty { text += (text.isEmpty ? "" : "\n") + "Morgan said: " + said.joined(separator: " / ") }
        return ok(text.isEmpty ? "Done." : text)
    }

    static let all: [MCPTool] = [
        MCPTool(name: "morgan_status", description: "What Morgan is up to: which character is on screen, focus timer, temper, counts of open to-dos, reminders and remembered facts, whether the app is running.", properties: [:], required: []) { _, ipc in
            let m = MorganFiles.memory(); let st = MorganFiles.settings()
            var lines = ["Character: MORGAN, called \(st.petName.isEmpty ? "Morgan" : st.petName); calls the user \(st.userName.isEmpty ? Characters.get(st.characterID).callsYou : st.userName)."]
            if let live = ipc.call("status", timeout: 1.5), let s = live["status"] as? [String: Any] {
                lines.append("App: running. " + (s.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: ", ")))
            } else { lines.append("App: not running (reads below come from its files).") }
            lines.append("Open to-dos: \(m?.todos.filter { !$0.done }.count ?? 0) · Reminders: \(m?.reminders.count ?? 0) · Facts: \(m?.facts.count ?? 0) · LLM: \(st.llmProvider)")
            return ok(lines.joined(separator: "\n"))
        },
        MCPTool(name: "morgan_say", description: "Have Morgan say something to the user in its speech bubble, exactly as given (the hologram reacts to the words). Use for short messages the user should see on screen.", properties: ["text": s("What to say (1–2 sentences).")], required: ["text"]) { a, ipc in
            let t = str(a, "text"); guard !t.isEmpty else { return err("text is required") }
            return act(ipc, "say", ["text": t]) { _ in "Shown on screen." }
        },
        MCPTool(name: "morgan_instruct", description: "Send Morgan anything the user could type to it: a command (\"remind me to stand up at 3pm\", \"focus 25 on the PR\", \"switch to morgan\", \"go home\", \"news\", \"scan\") or free text for its LLM brain. Returns what it said.", properties: ["text": s("The instruction or message.")], required: ["text"]) { a, ipc in
            let t = str(a, "text"); guard !t.isEmpty else { return err("text is required") }
            return act(ipc, "input", ["text": t]) { r in (r["said"] as? [String] ?? []).isEmpty ? "Sent. Morgan is thinking; its reply appears on screen." : "" }
        },
        MCPTool(name: "morgan_todo_add", description: "Add a to-do to Morgan's list (the user sees it in the To-dos panel and in the morning brief).", properties: ["text": s("The task.")], required: ["text"]) { a, ipc in
            let t = str(a, "text"); guard !t.isEmpty else { return err("text is required") }
            return act(ipc, "input", ["text": "todo: \(t)"]) { _ in "Added. Open to-dos now:\n" + MorganFiles.todos(includeDone: false) }
        },
        MCPTool(name: "morgan_todo_done", description: "Tick off the to-do that best matches the text.", properties: ["match": s("Part of the to-do's text.")], required: ["match"]) { a, ipc in
            let t = str(a, "match"); guard !t.isEmpty else { return err("match is required") }
            return act(ipc, "input", ["text": "done \(t)"]) { _ in "Open to-dos now:\n" + MorganFiles.todos(includeDone: false) }
        },
        MCPTool(name: "morgan_todo_list", description: "List the user's to-dos from Morgan.", properties: ["include_done": b("Also list completed ones (default false).")], required: []) { a, _ in
            ok(MorganFiles.todos(includeDone: a["include_done"] as? Bool ?? false))
        },
        MCPTool(name: "morgan_remind", description: "Set a reminder. Give in_minutes, or at as ISO 8601 (\"2026-09-24T15:00:00+05:30\"), or at in plain words the pet understands (\"3pm\", \"tomorrow at 9am\", \"every weekday at 6pm\", \"every hour\").", properties: ["text": s("What to remind the user of."), "in_minutes": n("Minutes from now."), "at": s("ISO 8601 date-time, or words like \"3pm\", \"tomorrow at 10am\", \"every Monday at 10am\".")], required: ["text"]) { a, ipc in
            let t = str(a, "text"); guard !t.isEmpty else { return err("text is required") }
            if let mins = a["in_minutes"] as? Double, mins > 0 {
                return act(ipc, "input", ["text": "remind me to \(t) in \(Int(mins.rounded())) minutes"]) { _ in "Reminders now:\n" + MorganFiles.reminders() }
            }
            let at = str(a, "at"); guard !at.isEmpty else { return err("Give in_minutes or at.") }
            let iso = ISO8601DateFormatter(); let isoF = ISO8601DateFormatter(); isoF.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let d = iso.date(from: at) ?? isoF.date(from: at) {
                return act(ipc, "remind", ["text": t, "at": d.timeIntervalSince1970]) { _ in "Reminders now:\n" + MorganFiles.reminders() }
            }
            let lower = at.lowercased()
            let phrase = lower.hasPrefix("tomorrow") || lower.hasPrefix("every") || lower.hasPrefix("in ") || lower.hasPrefix("at ") ? at : "at \(at)"
            return act(ipc, "input", ["text": "remind me to \(t) \(phrase)"]) { _ in "Reminders now:\n" + MorganFiles.reminders() }
        },
        MCPTool(name: "morgan_reminders", description: "List pending reminders.", properties: [:], required: []) { _, _ in ok(MorganFiles.reminders()) },
        MCPTool(name: "morgan_reminder_cancel", description: "Cancel reminders whose text contains the match.", properties: ["match": s("Part of the reminder's text.")], required: ["match"]) { a, ipc in
            let t = str(a, "match"); guard !t.isEmpty else { return err("match is required") }
            return act(ipc, "input", ["text": "cancel reminder \(t)"]) { _ in "Reminders now:\n" + MorganFiles.reminders() }
        },
        MCPTool(name: "morgan_remember", description: "Give Morgan a fact to remember about the user or their work (it brings these up later and feeds them to its LLM).", properties: ["fact": s("The fact, in one line.")], required: ["fact"]) { a, ipc in
            let t = str(a, "fact"); guard !t.isEmpty else { return err("fact is required") }
            return act(ipc, "input", ["text": "remember \(t)"]) { _ in "Remembered." }
        },
        MCPTool(name: "morgan_memories", description: "Everything Morgan remembers.", properties: [:], required: []) { _, _ in ok(MorganFiles.memories()) },
        MCPTool(name: "morgan_forget", description: "Forget remembered facts containing the match.", properties: ["match": s("Part of the fact.")], required: ["match"]) { a, ipc in
            let t = str(a, "match"); guard !t.isEmpty else { return err("match is required") }
            return act(ipc, "input", ["text": "forget \(t)"]) { _ in "Now remembering:\n" + MorganFiles.memories() }
        },
        MCPTool(name: "morgan_note", description: "Quick-capture a note into Morgan's inbox.md (a plain Markdown log the user reads later).", properties: ["text": s("The note.")], required: ["text"]) { a, ipc in
            let t = str(a, "text"); guard !t.isEmpty else { return err("text is required") }
            return act(ipc, "input", ["text": "note: \(t)"]) { _ in "Noted in inbox.md." }
        },
        MCPTool(name: "morgan_notify", description: "Report a result to the user through Morgan: a build finished, tests failed, a deploy went out. Shows a bubble, a macOS notification and the hero's reaction.", properties: ["status": ["type": "string", "enum": ["ok", "fail"], "description": "ok or fail"], "text": s("What happened, in one line.")], required: ["status", "text"]) { a, ipc in
            let t = str(a, "text"); guard !t.isEmpty else { return err("text is required") }
            return act(ipc, "notify", ["status": str(a, "status") == "fail" ? "fail" : "ok", "text": t]) { _ in "Reported." }
        },
        MCPTool(name: "morgan_focus", description: "Start a focus block: Morgan goes quiet, counts down in the menu bar and celebrates at the end. Omit minutes for the user's default.", properties: ["minutes": n("Length in minutes."), "label": s("What the block is for.")], required: []) { a, ipc in
            var args: [String: Any] = [:]
            if let m = a["minutes"] as? Double { args["minutes"] = Int(m) }
            if let l = a["label"] as? String, !l.isEmpty { args["label"] = l }
            return act(ipc, "focus.start", args) { _ in "Focus started." }
        },
        MCPTool(name: "morgan_focus_stop", description: "Stop the running focus block or break.", properties: [:], required: []) { _, ipc in act(ipc, "focus.stop", [:]) { _ in "Stopped." } },
        MCPTool(name: "morgan_draw", description: """
            Draw with MORGAN's light, on the pet or across the whole screen. Send 1-12 keyframes; Morgan morphs dot-to-dot between them and returns to its sphere. \
            Each frame is one of: `points` [[x,y],…] (2-1500 pairs joined in order as an outline, closed when the last returns to the first; any box you like, origin top-left, y down; add `size` [w,h] to fix the box across frames; a third value is depth), \
            `text` (up to 5 characters per line, "\\n" breaks a line), or `shape` (a name: rocket, check, warning, heart, bolt, terminal, branch, globe, helix, torus, mobius, tesseract, human, human:wave, hourglass, lock, eye, star, list, brain, bulb, coffee, clock, gear, magnifier, house, tree, crown, fish…). \
            Per frame: `hold` seconds (default 2.5), `caption` (one short line MORGAN says with it), `colour` (blue mint gold violet cyan amber orange-red indigo rose grey, red green yellow purple pink white, or #RRGGBB), `sound` (pop beep whoosh charge spark thud hiss clang thunder glug). \
            Top level: `screen` true for the full screen (the light flies out, draws, flies back), `colour` for every frame, `loop` 1-5, `scale` 0.5-2.5 (pet only). \
            Use it to show what this session is doing, from its context: the shape of a data flow, a bar chart of test results, a rocket for a deploy, the letters of a branch, a warning for a failing check, a tick when a task lands. Keep a drawing under ~20 seconds; captions under 12 words.
            """, properties: [
                "frames": ["type": "array", "description": "Keyframes in order", "items": ["type": "object", "properties": [
                    "points": ["type": "array", "description": "[[x,y],…] or [[x,y,z],…]", "items": ["type": "array", "items": ["type": "number"]]],
                    "size": ["type": "array", "description": "[w,h] of the box the points were drawn in (optional)", "items": ["type": "number"]],
                    "text": s("Short text spelled in dots instead of points"), "shape": s("A named shape instead of points"),
                    "hold": n("Seconds to hold this frame (default 2.5)"), "caption": s("What MORGAN says with this frame"), "colour": s("Colour name or #RRGGBB"), "sound": s("Sound effect name")]]],
                "screen": b("Draw across the whole screen instead of on the pet"), "colour": s("Colour for every frame unless a frame sets its own"),
                "loop": n("Play the frames this many times (1-5)"), "scale": n("Size on the pet's canvas, 0.5-2.5 (default 1)")], required: ["frames"]) { a, ipc in
            var args = a
            args["frames"] = a["frames"] ?? []
            return act(ipc, "draw", args) { r in "Drawing: \(r["frames"] ?? 0) frames, ~\(r["seconds"] ?? 0) s\((r["screen"] as? Bool) == true ? ", full screen" : "").\((r["note"] as? String).map { " (\($0))" } ?? "")" }
        },
        MCPTool(name: "morgan_trick", description: "Play an animation: a hero's special (snap, thunder, shield, web, claws…) or one of MORGAN's (boot, scan, orbit, idea, helix, a movie line by keyword). Omit for a random one.", properties: ["name": s("Trick keyword, or empty for random.")], required: []) { a, ipc in
            act(ipc, "trick", ["name": str(a, "name")]) { _ in "Playing." }
        },
        MCPTool(name: "morgan_quote", description: "A movie line, in character (MORGAN acts it out in light).", properties: [:], required: []) { _, ipc in act(ipc, "quote", [:]) { _ in "" } },
        MCPTool(name: "morgan_claude_done", description: "Call this when you (Claude) finish a task or a session: Morgan tells the user in its own voice with a Claude-shaped animation, a notification and a button back to the terminal. Keep the summary to one short line about what was done.", properties: ["summary": s("One line: what you did / what changed."), "project": s("Project or folder name (optional)."), "terminal": s("TERM_PROGRAM of your terminal, if known (optional): Apple_Terminal, iTerm.app, WarpTerminal, vscode…")], required: ["summary"]) { a, ipc in
            let t = str(a, "summary"); guard !t.isEmpty else { return err("summary is required") }
            return act(ipc, "claude.done", ["text": t, "project": str(a, "project"), "term": str(a, "terminal")]) { _ in "Announced." }
        },
        MCPTool(name: "morgan_claude_usage", description: "Call this when you notice tokens going fast, or at a natural checkpoint, so the user hears it from Morgan: give the percentage of the session budget and of the weekly budget still left (0-100) and the pace in a few words. Morgan says it with attitude and an animation (bars for session and week, an hourglass, the number), amber under 40%, red under 15%, and gets a little cross when it's nearly dry.", properties: [
                "session_left": n("Percent of the session's token budget still left (0-100)"), "week_left": n("Percent of the weekly budget still left (0-100)"),
                "pace": s("How fast it's going, in a few words: 'fast', 'steady', 'about 40k tokens a minute'"), "reset": s("When the budget resets, if known: 'in 3 hours', 'Tuesday' (optional)"),
                "note": s("One short line of context, e.g. what is eating the tokens (optional)")], required: ["session_left"]) { a, ipc in
            var args: [String: Any] = ["pace": str(a, "pace"), "reset": str(a, "reset"), "text": str(a, "note")]
            if let v = a["session_left"] { args["session"] = v }
            if let v = a["week_left"] { args["week"] = v }
            return act(ipc, "claude.usage", args) { _ in "Told the user." }
        },
        MCPTool(name: "morgan_claude_question", description: "Call this when you (Claude) need the user's answer or a decision: Morgan forms the Claude mark and a question mark, zooms to its core and points the user to the terminal, showing your question with a Go-to-terminal button.", properties: ["question": s("The question or decision you need, in one or two lines."), "project": s("Project or folder name (optional)."), "terminal": s("TERM_PROGRAM of your terminal, if known (optional).")], required: ["question"]) { a, ipc in
            let t = str(a, "question"); guard !t.isEmpty else { return err("question is required") }
            return act(ipc, "claude.question", ["text": t, "project": str(a, "project"), "term": str(a, "terminal")]) { _ in "Asked on screen." }
        },
        MCPTool(name: "morgan_day", description: "What the user has been doing today (or on a date): Morgan reads their daily apps every 30 s, classifies every activity (intent, project, what it was about, who with) and the deep model threads the day into goals. Returns the narrative, the goals with steps and people, the people and things of the day, and what was typed or copied. Use it to pick up context (\"what were you doing this morning?\"), draft a standup, or answer \"what did I do today\". Works with the app closed.",
                properties: ["date": s("yyyy-MM-dd, or 'yesterday'; default today")], required: []) { a, _ in
            ok(MorganFiles.day(str(a, "date")))
        },
        MCPTool(name: "morgan_recall", description: "Ask the day map a question (\"when did I last work on the SDK fallback?\", \"what did I ask Claude about embeddings?\", \"what did I search for yesterday?\"): a nearest-neighbour search over every recorded activity and typed input in Morgan's embedded vector database. Returns the closest activities with time, app, summary, intent, project and people. Works with the app closed.",
                properties: ["query": s("What to look for"), "k": n("How many results (default 8)")], required: ["query"]) { a, _ in
            ok(MorganFiles.recall(str(a, "query"), k: Int((a["k"] as? NSNumber)?.intValue ?? 8)))
        },
        MCPTool(name: "morgan_home", description: "Send Morgan to the notch (quiet, hidden) or bring it back.", properties: ["action": ["type": "string", "enum": ["go", "back"], "description": "go = park in the notch, back = return"]], required: ["action"]) { a, ipc in
            act(ipc, "home", ["action": str(a, "action")]) { _ in str(a, "action") == "back" ? "Coming back." : "Going home." }
        },
    ]
}

// MARK: - Resources

struct MCPResource { let uri: String; let name: String; let description: String; let read: () -> String }

enum MCPResources {
    static let all: [MCPResource] = [
        MCPResource(uri: "morgan://todos", name: "To-dos", description: "The user's to-do list (open and done).") { MorganFiles.todos(includeDone: true) },
        MCPResource(uri: "morgan://reminders", name: "Reminders", description: "Pending reminders with their times.") { MorganFiles.reminders() },
        MCPResource(uri: "morgan://memories", name: "Memories", description: "Facts the user asked Morgan to remember.") { MorganFiles.memories() },
        MCPResource(uri: "morgan://inbox", name: "Inbox notes", description: "inbox.md, the quick-capture log.") { MorganFiles.inbox() },
        MCPResource(uri: "morgan://day", name: "Today's day map", description: "What the user has been doing today, by topic, from the day map.") { MorganFiles.day("") },
    ]
}
