import AppKit

let args = CommandLine.arguments
if let i = args.firstIndex(of: "--render-icon"), i + 1 < args.count {
    IconRenderer.renderIcon(to: args[i + 1])
    print("icon written to \(args[i + 1])")
    exit(0)
}
if let i = args.firstIndex(of: "--render-claude"), i + 1 < args.count {
    MainActor.assumeIsolated { IconRenderer.renderClaudePreview(to: args[i + 1]) }
    print("claude preview written"); exit(0)
}
if let i = args.firstIndex(of: "--render-todos"), i + 1 < args.count {
    MainActor.assumeIsolated { IconRenderer.renderTodoPreview(to: args[i + 1]) }
    print("todo preview written"); exit(0)
}
if let i = args.firstIndex(of: "--render-news"), i + 1 < args.count {
    MainActor.assumeIsolated { IconRenderer.renderNewsPreview(to: args[i + 1]) }
    print("news preview written"); exit(0)
}
if let i = args.firstIndex(of: "--render-bubble"), i + 1 < args.count {
    MainActor.assumeIsolated { IconRenderer.renderBubblePreview(to: args[i + 1]) }
    print("bubble preview written"); exit(0)
}
if let i = args.firstIndex(of: "--render-history"), i + 1 < args.count {
    MainActor.assumeIsolated { IconRenderer.renderHistoryPreview(to: args[i + 1]) }
    print("history preview written")
    exit(0)
}
/// The running app's message port answers at once; without it (an older app, or none running) the distributed notification goes out as before.
func viaPort(_ op: String, _ args: [String: Any]) -> Bool { MorganIPC.portAvailable && MorganIPC().call(op, args, timeout: 5) != nil }
if let i = args.firstIndex(of: "--claude"), i + 1 < args.count {
    if !viaPort("claude.event", ["text": args[i + 1]]) {
        DistributedNotificationCenter.default().postNotificationName(Notification.Name("com.aravind.morgan.claude"), object: nil,
                                                                     userInfo: ["text": args[i + 1]], deliverImmediately: true)
    }
    exit(0)
}
if let i = args.firstIndex(of: "--notify"), i + 2 < args.count {
    // Morgan --notify ok|fail "text"
    if !viaPort("notify", ["status": args[i + 1], "text": args[i + 2]]) {
        DistributedNotificationCenter.default().postNotificationName(Notification.Name("com.aravind.morgan.notify"), object: nil,
                                                                     userInfo: ["status": args[i + 1], "text": args[i + 2]], deliverImmediately: true)
    }
    print("sent")
    exit(0)
}
if args.contains("--scan") {
    let d = NSScreen.main?.frame ?? .zero
    let snap = ScreenContext.snapshot(petPoint: CGPoint(x: d.midX, y: d.midY), selfPID: getpid(), belowWindow: kCGNullWindowID, ocr: true)
    print("app:", snap.app); print("window:", snap.windowTitle); print("ocrAllowed:", snap.ocrAllowed)
    print("text:", snap.text.prefix(10).joined(separator: " | "))
    exit(0)
}
for (flag, name, op) in [("--send", "com.aravind.morgan.input", "input"), ("--say", "com.aravind.morgan.say", "say")] {
    if let i = args.firstIndex(of: flag), i + 1 < args.count {
        if !viaPort(op, ["text": args[i + 1]]) {
            DistributedNotificationCenter.default().postNotificationName(Notification.Name(name), object: nil,
                                                                         userInfo: ["text": args[i + 1]], deliverImmediately: true)
        }
        print("sent")
        exit(0)
    }
}
if args.contains("--fetch-news") {
    // Debug: fetch with current settings, print headlines + errors.
    let s = Settings.shared
    let sem = DispatchSemaphore(value: 0)
    Task {
        let r = await NewsFetcher.fetchAll(hn: s.data.newsHN, reddit: s.data.newsReddit, subreddits: s.data.newsSubreddits, rss: s.newsRSSList)
        print("items: \(r.items.count)")
        var bySource: [String: Int] = [:]
        for it in r.items { bySource[it.source, default: 0] += 1 }
        for (k, v) in bySource.sorted(by: { $0.key < $1.key }) { print("  \(k): \(v)") }
        for it in r.items.prefix(12) { print("- [\(it.source)] \(it.title) -> \(it.url)") }
        for e in r.errors { print("ERROR: \(e)") }
        sem.signal()
    }
    sem.wait()
    exit(0)
}
if let i = args.firstIndex(of: "--sfx"), i + 1 < args.count {
    // Debug: synthesise + play one effect (or "all"), print duration/peak.
    let names = args[i + 1] == "all" ? SFX.names : [args[i + 1]]
    for n in names {
        if let stats = SFX.shared.debugStats(n) { print("\(n): \(stats)") } else { print("\(n): unknown") }
        SFX.shared.play(n, volume: 0.6)
        Thread.sleep(forTimeInterval: 0.9)
    }
    exit(0)
}
if let i = args.firstIndex(of: "--render-journey"), i + 2 < args.count {
    // Debug: --render-journey <up|down> <out.png>
    MainActor.assumeIsolated { Journeys.renderPreview(up: args[i + 1] == "up", to: args[i + 2]) }
    print("journey preview written")
    exit(0)
}
if args.contains("--ax-focus") {
    // Debug: what the typing watcher sees in the focused text field right now (needs Accessibility for this process)
    print(TypingWatcher.describeFocus())
    exit(0)
}
if args.contains("--daymap-selftest") {
    // Debug: synthetic Slack / editor / browser / terminal screens through entity extraction, the store, KNN, topics, JSON
    print(GoldfishStore.selfTest())
    exit(0)
}
if args.contains("--vec-check") {
    // Debug: is the embedded vector database alive? Prints its version and a nearest-neighbour query over three vectors.
    print(VectorDB.selfTest())
    exit(0)
}
if let i = args.firstIndex(of: "--render-banner"), i + 1 < args.count {
    // Docs: --render-banner docs/morgan.gif (a seamless turn) or .png (one still)
    MainActor.assumeIsolated { HoloPreview.renderBanner(to: args[i + 1]) }
    print("banner written")
    exit(0)
}
if let i = args.firstIndex(of: "--render-holo"), i + 2 < args.count {
    // Debug: --render-holo <trick id|states> <out.png>
    MainActor.assumeIsolated { HoloPreview.render(args[i + 1], to: args[i + 2]) }
    print("hologram preview written")
    exit(0)
}
if let i = args.firstIndex(of: "--render-draw"), i + 2 < args.count {
    // Debug: --render-draw <morgan_draw spec.json> <out.png>
    let problem = MainActor.assumeIsolated { HoloDrawing.renderPreview(specPath: args[i + 1], to: args[i + 2]) }
    if let problem { fputs("draw: \(problem)\n", stderr); exit(1) }
    print("drawing preview written")
    exit(0)
}
if let i = args.firstIndex(of: "--render-spread"), i + 2 < args.count {
    // Debug: --render-spread water|stretch <out.png>
    MainActor.assumeIsolated { Journeys.renderSpreadPreview(water: args[i + 1] == "water", to: args[i + 2]) }
    print("spread preview written")
    exit(0)
}
if args.contains("--mcp") {
    // Model Context Protocol server over stdio for Claude Code / Claude Desktop (scripts/morgan-mcp wraps this).
    MCPServer().run()
}
if args.contains("--test") {                                                   // the test suite (no XCTest in the Command Line Tools)
    exit(MorganTests.run())
}
if args.contains("--validate") {
    MainActor.assumeIsolated { IconRenderer.validateAll() }
    print("all shapes OK")
    exit(0)
}

if let i = args.firstIndex(of: "--rpc"), i + 1 < args.count {                 // raw request to the running app: --rpc '{"op":"status"}'
    let req = (try? JSONSerialization.jsonObject(with: Data(args[i + 1].utf8))) as? [String: Any] ?? [:]
    guard let op = req["op"] as? String else { print("{\"ok\":false,\"error\":\"op is required\"}"); exit(2) }
    let ipc = MorganIPC()                                                        // the reply lands on the main queue: call from a worker, spin the loop here
    var reply: [String: Any]?
    var done = false
    DispatchQueue.global().async {
        reply = ipc.call(op, req.filter { $0.key != "op" }, timeout: 90)
        done = true
    }
    while !done { RunLoop.main.run(until: Date().addingTimeInterval(0.05)) }
    let out = reply ?? ["ok": false, "error": "Morgan is not running"]
    if let d = try? JSONSerialization.data(withJSONObject: out, options: [.prettyPrinted, .sortedKeys]) { print(String(data: d, encoding: .utf8)!) }
    exit(0)
}

let app = NSApplication.shared
let delegate = MainActor.assumeIsolated { AppDelegate() }
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
