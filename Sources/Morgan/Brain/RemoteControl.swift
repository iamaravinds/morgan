import AppKit

/// Structured control of the running pet, used by the MCP server (`Morgan --mcp`) and available to any script:
/// post `com.aravind.morgan.rpc` with userInfo ["id": …, "json": {"op": …}]; the answer comes back on
/// `com.aravind.morgan.rpc.reply` with the same id and {"ok": …, "said": [what Morgan said], …}.
extension Brain {
    func rpc(id: String, json: String) {
        var result: [String: Any] = ["ok": true]
        func finish(_ extra: [String: Any] = [:]) {
            for (k, v) in extra { result[k] = v }
            result["said"] = rpcSaid ?? []
            rpcSaid = nil
            let data = (try? JSONSerialization.data(withJSONObject: result)) ?? Data("{\"ok\":false}".utf8)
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
        case "daymap.rebuild":                                                  // re-read every activity with the current readers
            result["rebuild"] = goldfish.rebuild()
        case "daymap.think":                                                    // thread today (or d=yyyy-MM-dd) with the deep model now
            let day = GoldfishReport.dayFormat.date(from: text("d")) ?? Date()
            goldfish.think(day: day, force: true) { [weak self] r in self?.rpcSaid?.append("think: " + r) }
            result["think"] = "started"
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
        case "claude.focus":                                                   // bring a session's terminal tab forward (tests, scripts)
            result["focus"] = focusTerminal(term: text("term").isEmpty ? "WarpTerminal" : text("term"), cwd: text("cwd"), tty: text("tty"), hint: text("text"))
        case "claude.usage":
            func pct(_ k: String) -> Int? { (req[k] as? NSNumber).map { max(0, min(100, Int($0.doubleValue.rounded()))) } }
            announceUsage(session: pct("session"), week: pct("week"), pace: text("pace"), reset: text("reset"), note: text("text"))
        case "claude.done", "claude.question":
            let project = text("project").isEmpty ? "your session" : text("project")
            announceClaude(question: op == "claude.question", project: project, detail: text("text"), asking: true, term: text("term").isEmpty ? nil : text("term"))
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
