import AppKit

/// Structured control of the running pet, used by the MCP server (`Morgan --mcp`) and available to any script:
/// post `com.aravind.morgan.rpc` with userInfo ["id": …, "json": {"op": …}]; the answer comes back on
/// `com.aravind.morgan.rpc.reply` with the same id and {"ok": …, "said": [what Morgan said], …}.
extension Brain {
    /// A request over the local message port: answered at once; an op that finishes later says "pending" and posts its result on the notification.
    func rpcSync(json: String) -> Data {
        var out: Data?
        let id = ((try? JSONSerialization.jsonObject(with: Data(json.utf8))) as? [String: Any])?["id"] as? String ?? ""
        rpc(id: id, json: json) { data in if out == nil { out = data } }
        return out ?? Data("{\"ok\":true,\"pending\":true}".utf8)
    }
    func rpc(id: String, json: String, reply: ((Data) -> Void)? = nil) {
        var result: [String: Any] = ["ok": true]
        var replied = false
        func finish(_ extra: [String: Any] = [:]) {
            for (k, v) in extra { result[k] = v }
            result["said"] = rpcSaid ?? []
            rpcSaid = nil
            let data = (try? JSONSerialization.data(withJSONObject: result)) ?? Data("{\"ok\":false}".utf8)
            if let reply, !replied { replied = true; reply(data); return }                 // the port's synchronous answer
            DistributedNotificationCenter.default().postNotificationName(Notification.Name("com.aravind.morgan.rpc.reply"), object: nil,
                                                                         userInfo: ["id": id, "json": String(data: data, encoding: .utf8) ?? "{}"], deliverImmediately: true)
        }
        guard let data = json.data(using: .utf8), let req = try? JSONSerialization.jsonObject(with: data) as? [String: Any], let op = req["op"] as? String else {
            result = ["ok": false, "error": "bad request"]; finish(); return
        }
        func text(_ k: String) -> String { (req[k] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }
        rpcSaid = []
        memory.bump("rpc")
        switch op {
        case "status":
            result["status"] = statusForRPC()
        case "say":
            guard !text("text").isEmpty else { result = ["ok": false, "error": "text is required"]; break }
            say(text("text"), wave: true, sound: settings.data.chatterSound)
        case "input":
            guard !text("text").isEmpty else { result = ["ok": false, "error": "text is required"]; break }
            handleInput(text("text"))
        case "remind":
            let t = text("text")
            guard !t.isEmpty else { result = ["ok": false, "error": "text is required"]; break }
            if let epoch = req["at"] as? Double {
                let d = Date(timeIntervalSince1970: epoch)
                memory.addReminder(t, at: d)
                let f = DateFormatter(); f.dateStyle = .medium; f.timeStyle = .short
                say(line("reminder_set", vars: ["text": t, "time": f.string(from: d)]) ?? "Set for \(f.string(from: d)).", sound: settings.data.chatterSound)
                pet?.vm.happy()
            } else {
                handleInput("remind me to \(t) \(text("when"))")
            }
        case "notify":
            notify(status: text("status"), text: text("text"))
        case "focus.start":
            startFocus(minutes: req["minutes"] as? Int, label: req["label"] as? String)
        case "focus.stop":
            stopFocus()
        case "draw":
            switch HoloDrawing.parse(req) {
            case .failure(let p): result = ["ok": false, "error": p.why]
            case .success(let spec):
                if let why = playDrawing(spec) { result = ["ok": false, "error": why] }
                else {
                    let onScreen = spec.screen && settings.data.fullScreenEffects
                    result["seconds"] = Int(spec.seconds.rounded()); result["frames"] = spec.frames.count; result["screen"] = onScreen
                    if spec.screen && !onScreen { result["note"] = "full-screen light is off in Settings; drawn on the pet instead" }
                }
            }
        case "trick":
            let name = text("name")
            pet?.hideBubble()
            playTrick(name.isEmpty ? nil : name)
        case "quote":
            sayQuote()
        case "home":
            if text("action") == "back" { comeBack() } else { goHome() }
        case "daymap.open":                                                     // the Day Map window; pane=overview|map|goals|timeline|people|things|typed
            (NSApp.delegate as? AppDelegate)?.openDayMap(pane: DayMapModel.Pane(rawValue: text("pane")), activate: (req["quiet"] as? Bool) != true)
            if let sc = DayMapModel.Scope(rawValue: text("scope")) { (NSApp.delegate as? AppDelegate)?.dayMapWindow?.model.set(scope: sc) }
            if let flat = req["flat"] as? Bool { (NSApp.delegate as? AppDelegate)?.dayMapWindow?.model.flat = flat }
            if let all = req["all"] as? Bool { (NSApp.delegate as? AppDelegate)?.dayMapWindow?.model.showContext = all }   // the Everything switch
            if !text("select").isEmpty { (NSApp.delegate as? AppDelegate)?.dayMapWindow?.model.select(text("select")) }
            result["selected"] = (NSApp.delegate as? AppDelegate)?.dayMapWindow?.model.selection ?? ""
            result["nodes"] = (NSApp.delegate as? AppDelegate)?.dayMapWindow?.model.nodes.count ?? 0
            result["scope"] = (NSApp.delegate as? AppDelegate)?.dayMapWindow?.model.scope.rawValue ?? ""
            result["visible"] = (NSApp.delegate as? AppDelegate)?.dayMapWindow?.window?.isVisible ?? false
            result["policy"] = NSApp.activationPolicy() == .regular ? "regular" : "accessory"            // regular only while the window is open
            result["desktopWindow"] = (NSApp.delegate as? AppDelegate)?.dayMapWindow?.window.map { $0.collectionBehavior.contains(.fullScreenPrimary) && !$0.collectionBehavior.contains(.fullScreenAuxiliary) } ?? false
        case "daymap.plan":                                                     // to-dos, goals and reminders from everything recorded
            goldfish.plan(force: true) { [weak self] r in self?.rpcSaid?.append("plan: " + r) }
            result["plan"] = "started"
        case "daymap.agenda":
            result["agenda"] = MorganFiles.agenda()
        case "daymap.backfill":                                                 // summaries and whys for older activities the models never read
            result["backfill"] = goldfish.backfill(days: Int(text("days")) ?? 3, missingActions: text("missing") == "actions")
        case "daymap.close":                                                    // put the window away (scripted checks leave nothing on screen)
            (NSApp.delegate as? AppDelegate)?.dayMapWindow?.window?.close()
            result["closed"] = true
        case "daymap.snapshot":                                                 // the window as a PNG at "path" (scripted checks, any Space)
            let path = text("path").isEmpty ? NSTemporaryDirectory() + "morgan-window.png" : text("path")
            if let num = (NSApp.delegate as? AppDelegate)?.dayMapWindow?.window?.windowNumber {
                Task.detached { let r = ScreenContext.snapshot(windowNumber: num, to: path); await MainActor.run { NSLog("[daymap] snapshot %@", r) } }
                result["snapshot"] = "writing \(path)"
            } else { result["snapshot"] = "no window" }
        case "daymap.maintain":                                                 // retention, archives, compaction, now
            result["maintain"] = goldfish.maintain()
        case "daymap.footprint":                                                // sizes and row counts
            if let f = goldfish.store?.footprint() { result["footprint"] = ["database": f.database, "journal": f.journal, "archive": f.archive, "rows": f.rows] as [String: Any] } else { result["footprint"] = "no store" }
        case "daymap.tidy":                                                     // merge duplicate people, drop junk, keep goals
            result["tidy"] = goldfish.store?.tidy() ?? "no store"
        case "daymap.probe":                                                    // click-test every sphere of the open 3D map
            result["probe"] = DayMapSceneView.current?.probeClickability() ?? "no 3D map open"
            result["flat"] = DayMapFlatView.current?.probe() ?? "no 2D map open"
        case "daymap.rebuild":                                                  // re-read every activity with the current readers
            result["rebuild"] = goldfish.rebuild()
        case "daymap.think":                                                    // thread today (or d=yyyy-MM-dd) with the deep model now
            let day = GoldfishReport.dayFormat.date(from: text("d")) ?? Date()
            goldfish.think(day: day, force: true) { [weak self] r in self?.rpcSaid?.append("think: " + r) }
            result["think"] = "started"
        case "daymap.promise":                                                  // read one message as if you had just sent it (text, app, window, field); reminders it finds land in Reminders
            let input = TypedInput(ts: Date().timeIntervalSince1970, app: text("app").isEmpty ? "Slack" : text("app"), window: text("window"), field: text("field").isEmpty ? "Message" : text("field"), url: "", text: text("text"))
            guard !input.text.isEmpty else { result = ["ok": false, "error": "text is required"]; break }
            result["worth"] = PromiseWatcher.worth(input)
            goldfish.promises.consider(input)
        case "daymap.report":                                                   // what=report|entity|activities + period/date/from/to/section/entity/kind/query/app/intent/project/limit/offset/format
            result["report"] = goldfish.store.map { DayMapReport.run(req, store: $0) } ?? "The day map is off."
        case "daymap.day":
            result["day"] = goldfish.report(for: GoldfishReport.dayFormat.date(from: text("d")) ?? Date())
        case "llm.configure":                                                   // provider / models / key, without the key crossing a shell
            if !text("provider").isEmpty { settings.data.llmProvider = text("provider") }
            if !text("baseURL").isEmpty { settings.data.llmBaseURL = text("baseURL") }
            if !text("model").isEmpty { settings.data.llmModel = text("model") }
            if req["deepModel"] != nil { settings.data.llmDeepModel = text("deepModel") }
            if req["apiKeyFromClipboard"] as? Bool == true {
                let k = (NSPasteboard.general.string(forType: .string) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                if k.count >= 20, !k.contains(" "), !k.contains("\n") { settings.data.llmAPIKey = k; result["key"] = "set from clipboard (\(k.count) chars, \(k.prefix(7))…)" }
                else { result = ["ok": false, "error": "the clipboard does not look like an API key"] }
            }
            result["llm"] = ["provider": settings.data.llmProvider, "baseURL": settings.data.llmBaseURL, "model": settings.data.llmModel,
                             "deepModel": settings.data.llmDeepModel, "key": settings.data.llmAPIKey.isEmpty ? "empty" : "set"]
        case "llm.usage":
            let all = LLMUsage.shared.totals(since: nil, table: settings.data.llmPriceTable)
            result["usage"] = ["calls": all.calls, "input": all.input, "output": all.output, "cost": (all.cost * 100).rounded() / 100,
                               "models": LLMUsage.shared.byModel(table: settings.data.llmPriceTable).map { ["model": $0.model, "calls": $0.calls, "tokens": $0.tokens, "cost": $0.cost ?? -1] },
                               "rateLimit": LLMUsage.shared.rateLimit]
        case "llm.test":                                                        // one ping per tier, with the model and latency
            Task { [weak self] in
                guard let self else { return }
                var r: [String: Any] = [:]
                for (tier, deep) in [("model", false), ("deep", true)] where !deep || !settings.data.llmDeepModel.isEmpty {
                    let cfg = llmConfig(deep: deep); let t0 = Date()
                    do {
                        let a = try await llm.chat(config: cfg, system: "Reply with exactly: pong", turns: [ChatTurn(role: "user", content: "ping")])
                        r[tier] = ["model": cfg.model, "reply": String(a.prefix(80)), "ms": Int(Date().timeIntervalSince(t0) * 1000)]
                    } catch { r[tier] = ["model": cfg.model, "error": error.localizedDescription] }
                }
                finish(["test": r])
            }
            return
        case "claude.sessions":                                                // the tracked Claude Code sessions, as the dashboard sees them
            result["sessions"] = claudeSessions.values.sorted { $0.updatedAt > $1.updatedAt }.map {
                ["id": $0.id, "project": $0.project, "cwd": $0.cwd, "term": $0.term, "tty": $0.tty, "state": $0.state.rawValue, "detail": $0.detail] as [String: Any]
            }
        case "claude.event":                                                   // a hook event (`Morgan --claude '<json>'`) over the port
            claudeEvent(text("text"))
        case "claude.focus":                                                   // bring a session's terminal tab forward (tests, scripts)
            let target = TerminalFocus.Target(term: text("term"), cwd: text("cwd"), tty: text("tty"), hint: text("text"))
            if (req["dry"] as? Bool) == true { result["focus"] = TerminalFocus.inspect(target) }                          // look, never press
            else { result["focus"] = focusTerminal(term: target.term, cwd: target.cwd, tty: target.tty, hint: target.hint) }
        case "claude.usage":
            func pct(_ k: String) -> Int? { (req[k] as? NSNumber).map { max(0, min(100, Int($0.doubleValue.rounded()))) } }
            announceUsage(session: pct("session"), week: pct("week"), pace: text("pace"), reset: text("reset"), note: text("text"))
        case "claude.done", "claude.question":
            let project = text("project").isEmpty ? "your session" : text("project")
            announceClaude(question: op == "claude.question", project: project, detail: text("text"), asking: true, term: text("term").isEmpty ? nil : text("term"), cwd: text("cwd"), tty: text("tty"))
        default:
            result = ["ok": false, "error": "unknown op \(op)"]
        }
        finish()
    }

    private func statusForRPC() -> [String: Any] {
        var s: [String: Any] = [
            "character": settings.data.characterID,
            "atHome": settings.data.atHome,
            "asleep": pet?.vm.sleeping ?? false,
            "openTodos": memory.openTodos.count,
            "reminders": memory.data.reminders.count,
            "facts": memory.data.facts.count,
            "llm": settings.data.llmProvider,
            "quietHours": settings.isQuietHours,
        ]
        if let f = focus { s["focus"] = "\(f.isBreak ? "break" : "focus") \(Int(f.remaining / 60))m\(Int(f.remaining) % 60)s left" + (f.label.isEmpty ? "" : " on \(f.label)") }
        do {
            s["temper"] = String(format: "%.2f (%@)", temper, temperLabel)
            if let t = pet?.vm.holo.currentTint { s["light"] = t.amount < 0.08 ? "blue" : String(format: "%@ %d%%", t.hex ?? t.mood.colourName, Int(t.amount * 100)) }
            if let playing = pet?.vm.holoTrick { s["playing"] = "\(playing.name) (\(playing.id))" }
        s["screenRecording"] = ScreenContext.hasCapturePermission()
        s["accessibility"] = TypingWatcher.trusted
        s["heartbeats"] = heartbeats
        s["travelling"] = pet?.travelling ?? false
        s["atHome"] = settings.data.atHome
        s["dayMap"] = goldfish.enabled ? "on (\(goldfish.store == nil ? "no store" : "recording"))" : "off"
        }
        if let sc = lastScreen { s["frontApp"] = sc.app }
        return s
    }
}
