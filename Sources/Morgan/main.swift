import AppKit

let args = CommandLine.arguments
if let i = args.firstIndex(of: "--render-icon"), i + 1 < args.count {
    IconRenderer.validateAll()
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
if let i = args.firstIndex(of: "--render-heads"), i + 1 < args.count {
    IconRenderer.renderHeads(to: args[i + 1])
    print("heads written")
    exit(0)
}
if let i = args.firstIndex(of: "--render-sheet"), i + 1 < args.count {
    IconRenderer.validateAll()
    IconRenderer.renderSheet(to: args[i + 1])
    print("sheet written")
    exit(0)
}
if let i = args.firstIndex(of: "--claude"), i + 1 < args.count {
    DistributedNotificationCenter.default().postNotificationName(Notification.Name("com.aravind.morgan.claude"), object: nil,
                                                                 userInfo: ["text": args[i + 1]], deliverImmediately: true)
    exit(0)
}
if let i = args.firstIndex(of: "--notify"), i + 2 < args.count {
    // Morgan --notify ok|fail "text"
    DistributedNotificationCenter.default().postNotificationName(Notification.Name("com.aravind.morgan.notify"), object: nil,
                                                                 userInfo: ["status": args[i + 1], "text": args[i + 2]], deliverImmediately: true)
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
for (flag, name) in [("--send", "com.aravind.morgan.input"), ("--say", "com.aravind.morgan.say")] {
    if let i = args.firstIndex(of: flag), i + 1 < args.count {
        DistributedNotificationCenter.default().postNotificationName(Notification.Name(name), object: nil,
                                                                     userInfo: ["text": args[i + 1]], deliverImmediately: true)
        print("sent")
        exit(0)
    }
}
if let i = args.firstIndex(of: "--render-tricks"), i + 1 < args.count {
    IconRenderer.validateAll()
    IconRenderer.renderTricks(to: args[i + 1])
    print("tricks sheet written")
    exit(0)
}
if let i = args.firstIndex(of: "--render-trick"), i + 2 < args.count {
    IconRenderer.renderTrick(args[i + 1], to: args[i + 2])
    exit(0)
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
if let i = args.firstIndex(of: "--render-journey"), i + 3 < args.count {
    // Debug: --render-journey <hero> <up|down> <out.png>
    MainActor.assumeIsolated { Journeys.renderPreview(hero: args[i + 1], up: args[i + 2] == "up", to: args[i + 3]) }
    print("journey preview written")
    exit(0)
}
if args.contains("--validate") {
    IconRenderer.validateAll()
    print("all sprites OK")
    exit(0)
}

let app = NSApplication.shared
let delegate = MainActor.assumeIsolated { AppDelegate() }
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
