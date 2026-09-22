import AppKit
import SwiftUI

enum IconRenderer {
    /// Rasterises a pose at an integer device scale, then sizes the NSImage to `pixel` points per fine cell (no seams, no blur).
    static func image(for c: PetCharacter, pose: Pose = .idle, pixel: CGFloat, rows: Range<Int>? = nil,
                      primary: String? = nil, secondary: String? = nil, accent: String? = nil, padding: CGFloat = 0, smooth: Bool = true) -> NSImage {
        var grid = SpriteBuilder.frame(pose, for: c).grid
        var cellPt = pixel
        var rowRange = rows ?? 0..<grid.count
        if smooth {
            grid = Smoother.scale2x(grid); cellPt /= 2
            rowRange = (rowRange.lowerBound * 2)..<(rowRange.upperBound * 2)
        }
        let palette = c.nsColors(primary: primary, secondary: secondary, accent: accent)
        var minC = grid[0].count, maxC = -1
        for r in rowRange { for (col, ch) in grid[r].enumerated() where ch != "." { minC = min(minC, col); maxC = max(maxC, col) } }
        if maxC < 0 { minC = 0; maxC = grid[0].count - 1 }
        let cols = maxC - minC + 1
        let K = max(1, Int((cellPt * 2).rounded(.up)))                 // device pixels per cell (≥ 2x)
        let padPx = Int((padding / cellPt * CGFloat(K)).rounded())
        let pw = cols * K + padPx * 2, ph = rowRange.count * K + padPx * 2
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pw, pixelsHigh: ph, bitsPerSample: 8, samplesPerPixel: 4,
                                         hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else {
            return NSImage(size: .zero)
        }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        for r in rowRange {
            for col in minC...maxC {
                let ch = grid[r][col]
                guard ch != ".", let color = palette[ch] else { continue }
                color.setFill()
                // bitmap origin is bottom-left: flip rows
                let y = ph - padPx - (r - rowRange.lowerBound + 1) * K
                NSRect(x: padPx + (col - minC) * K, y: y, width: K, height: K).fill()
            }
        }
        NSGraphicsContext.restoreGraphicsState()
        let img = NSImage(size: NSSize(width: CGFloat(cols) * cellPt + padding * 2, height: CGFloat(rowRange.count) * cellPt + padding * 2))
        img.addRepresentation(rep)
        return img
    }

    static func headImage(for c: PetCharacter, pixel: CGFloat, primary: String?, secondary: String?, accent: String?) -> NSImage {
        image(for: c, pixel: pixel, rows: SpriteBuilder.headRange(c), primary: primary, secondary: secondary, accent: accent)
    }

    /// 1024x1024 PNG app icon: rounded dark tile with the current default character.
    static func renderIcon(to path: String) {
        let c = Characters.get(Settings.shared.data.characterID)
        let size = NSSize(width: 1024, height: 1024)
        let sprite = image(for: c, pose: .wave0, pixel: 8)
        let img = NSImage(size: size, flipped: false) { rect in
            let tile = NSBezierPath(roundedRect: rect.insetBy(dx: 60, dy: 60), xRadius: 200, yRadius: 200)
            NSColor(hex: "#1E1E2E")!.setFill()
            tile.fill()
            let x = (rect.width - sprite.size.width) / 2
            let y = (rect.height - sprite.size.height) / 2 - 20
            sprite.draw(in: NSRect(x: x, y: y, width: sprite.size.width, height: sprite.size.height))
            return true
        }
        guard let tiff = img.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff), let png = rep.representation(using: .png, properties: [:]) else {
            fputs("icon render failed\n", stderr); return
        }
        try? FileManager.default.createDirectory(at: URL(fileURLWithPath: path).deletingLastPathComponent(), withIntermediateDirectories: true)
        try? png.write(to: URL(fileURLWithPath: path))
    }

    /// Renders every character in every pose and every trick frame; crashes early if any sprite row is malformed.
    static func validateAll() {
        for c in Characters.all {
            for p: Pose in [.idle, .blink, .talkOpen, .talkClosed, .wave0, .wave1, .armUp, .armOut, .cheer, .clawsUp, .land, .wolf, .drink0, .drink1, .eat0, .eat1, .sit0, .sit1, .watch, .palms, .angry, .hangPhone, .hangPhoneOff, .sleep, .held, .happy, .lookLeft, .lookRight] {
                _ = SpriteBuilder.compose(SpriteBuilder.sprite(p, for: c), dy: 1)
            }
            for t in Tricks.all { for i in 0..<t.totalTicks { _ = t.frame(at: i, for: c) } }
        }
        for c in Characters.parked { _ = SpriteBuilder.compose(SpriteBuilder.sprite(.cheer, for: c)) }
    }

    static func savePNG(_ img: NSImage, to path: String) {
        guard let tiff = img.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff), let png = rep.representation(using: .png, properties: [:]) else { return }
        try? FileManager.default.createDirectory(at: URL(fileURLWithPath: path).deletingLastPathComponent(), withIntermediateDirectories: true)
        try? png.write(to: URL(fileURLWithPath: path))
    }

    /// Debug: one trick, every step, big pixels, 6 per row.
    static func renderTrick(_ id: String, to path: String) {
        guard let t = Tricks.named(id) else { fputs("no trick \(id)\n", stderr); return }
        let c = t.characterID.flatMap { id in (Characters.all + Characters.parked).first { $0.id == id } } ?? Characters.parker
        let palette = c.nsColors()
        let px: CGFloat = 2
        let perRow = 6
        let cellW = CGFloat(SpriteConst.fineCanvasWidth) * px + 8
        let cellH = CGFloat(SpriteConst.fineCanvasHeight) * px + 8
        let rows = (t.steps.count + perRow - 1) / perRow
        let size = NSSize(width: cellW * CGFloat(min(perRow, t.steps.count)), height: cellH * CGFloat(rows))
        let img = NSImage(size: size, flipped: true) { rect in
            NSColor(hex: "#DDE3EA")!.setFill(); rect.fill()
            var tick = 0
            for (si, step) in t.steps.enumerated() {
                guard let f = t.frame(at: tick, for: c) else { continue }
                tick += step.ticks
                let ox = CGFloat(si % perRow) * cellW + 4, oy = CGFloat(si / perRow) * cellH + 4
                NSColor.white.withAlphaComponent(0.6).setFill()
                NSRect(x: ox, y: oy, width: cellW - 8, height: cellH - 8).fill()
                for (r, row) in f.grid.enumerated() {
                    for (col, ch) in row.enumerated() where ch != "." {
                        (palette[ch] ?? .magenta).setFill()
                        NSRect(x: ox + CGFloat(col) * px, y: oy + CGFloat(r) * px, width: px, height: px).fill()
                    }
                }
            }
            return true
        }
        savePNG(img, to: path)
    }

    /// Debug: every trick, one row per trick, one cell per step (full 44×36 canvas).
    static func renderTricks(to path: String) {
        let px: CGFloat = 1
        let cellW = CGFloat(SpriteConst.fineCanvasWidth) * px + 6
        let cellH = CGFloat(SpriteConst.fineCanvasHeight) * px + 6
        let tricks = Tricks.all
        let maxSteps = tricks.map { $0.steps.count }.max() ?? 1
        let size = NSSize(width: cellW * CGFloat(maxSteps), height: cellH * CGFloat(tricks.count))
        let img = NSImage(size: size, flipped: true) { rect in
            NSColor(hex: "#DDE3EA")!.setFill(); rect.fill()
            for (ti, t) in tricks.enumerated() {
                let c = t.characterID.flatMap { id in (Characters.all + Characters.parked).first { $0.id == id } } ?? Characters.parker
                let palette = c.nsColors()
                var tick = 0
                for (si, step) in t.steps.enumerated() {
                    guard let f = t.frame(at: tick, for: c) else { continue }
                    tick += step.ticks
                    let ox = CGFloat(si) * cellW + 3, oy = CGFloat(ti) * cellH + 3
                    NSColor.white.withAlphaComponent(0.5).setFill()
                    NSRect(x: ox, y: oy, width: cellW - 6, height: cellH - 6).fill()
                    for (r, row) in f.grid.enumerated() {
                        for (col, ch) in row.enumerated() where ch != "." {
                            (palette[ch] ?? .magenta).setFill()
                            NSRect(x: ox + CGFloat(col) * px, y: oy + CGFloat(r) * px, width: px, height: px).fill()
                        }
                    }
                }
            }
            return true
        }
        savePNG(img, to: path)
    }
}

extension IconRenderer {
    /// Debug: all characters × poses on one PNG.
    /// Debug: render the chat-history panel with sample entries (layout check without a screen).
    @MainActor static func renderHistoryPreview(to path: String) {
        let m = HistoryPanelModel()
        let long = "This text is a standard functional test payload. It combines a classic English pangram, a phrase containing all 26 letters of the alphabet, traditionally used to verify typography, encoding, or text transmission, with an explicit test harness instruction. The secondary sentence defines the input's purpose: validating that your system's clipboard processing pipeline correctly ingests, routes, and executes analysis or summarization tasks on raw text buffers without truncation, formatting errors, or processing failures."
        m.entries = [
            ChatEntry(user: "[Explain] clipboard: The quick brown fox jumps over the lazy dog. This sentence is copied to test the clipboard brain feature of Morgan.", assistant: long),
            ChatEntry(user: "focus 1 on the smoke test", assistant: "Okay okay, 1 minutes on the smoke test, no distractions. I'll be very quiet. Starting… now."),
            ChatEntry(user: "hi", assistant: "Good to see you, Aravind. I kept the desktop warm."),
            ChatEntry(user: "go home", assistant: "See you. I'll be here. Literally. I can't leave."),
        ]
        m.total = m.entries.count
        // ImageRenderer skips text fields and scroll views, so render the row list itself at the panel width
        let view = HistoryList(model: m, accent: Color(hex: "#C1272D") ?? .red, petName: "Morgan")
            .frame(width: 430)
            .background(Color(nsColor: .windowBackgroundColor))
        let r = ImageRenderer(content: view)
        r.scale = 2
        guard let img = r.nsImage else { print("render failed"); return }
        savePNG(img, to: path)
    }

    /// Debug: Claude sessions dashboard.
    @MainActor static func renderClaudePreview(to path: String) {
        let m = ClaudePanelModel()
        m.sessions = [
            ClaudeSession(id: "1", project: "sse-automation", cwd: "/x", term: "WarpTerminal", state: .waiting, detail: "Should I run the full test suite or just the changed specs?", asking: true, updatedAt: Date(), waitingSince: Date()),
            ClaudeSession(id: "2", project: "morgan", cwd: "/y", term: "WarpTerminal", state: .working, detail: "Refactoring the sprite compositor and wiring the new panel…", asking: false, updatedAt: Date()),
            ClaudeSession(id: "3", project: "brainstormer", cwd: "/z", term: "iTerm.app", state: .waiting, detail: "Needs your permission to run: rm -rf build", asking: false, updatedAt: Date(), waitingSince: Date(), nagged: true),
            ClaudeSession(id: "4", project: "alvin", cwd: "/w", term: "vscode", state: .idle, detail: "Done. Shipped the release and updated the changelog.", asking: false, updatedAt: Date()),
        ]
        let view = ClaudeList(model: m, accent: Color(hex: "#B3181C") ?? .red).frame(width: 420).background(Color(nsColor: .windowBackgroundColor))
        let r = ImageRenderer(content: view); r.scale = 2
        guard let img = r.nsImage else { print("render failed"); return }
        savePNG(img, to: path)
    }

    /// Debug: to-do list with open and done items.
    @MainActor static func renderTodoPreview(to path: String) {
        let m = TodoPanelModel()
        m.todos = [
            Todo(text: "Ship the release build and update the README with the new features"),
            Todo(text: "Reply to the PR review comments"),
            Todo(text: "Buy coffee beans", done: true, doneAt: Date()),
            Todo(text: "Book the standup room"),
        ]
        let view = TodoList(model: m, accent: Color(hex: "#2B4C9B") ?? .blue).frame(width: 400).background(Color(nsColor: .windowBackgroundColor))
        let r = ImageRenderer(content: view); r.scale = 2
        guard let img = r.nsImage else { print("render failed"); return }
        savePNG(img, to: path)
    }

    /// Debug: news list with long and short headlines.
    @MainActor static func renderNewsPreview(to path: String) {
        let m = NewsPanelModel()
        m.items = [
            NewsItem(id: "1", title: "Apple releases a new open-weights model family for on-device inference with a 128k context window and tool calling", url: "https://example.com", source: "Hacker News", score: 812),
            NewsItem(id: "2", title: "Show HN: A terminal UI for reviewing pull requests", url: "https://example.com", source: "Hacker News", score: 214),
            NewsItem(id: "3", title: "Gemini 3.8 Flash pricing cut in half for batch requests", url: "https://example.com", source: "r/artificial", score: 96),
            NewsItem(id: "4", title: "The Verge: The best laptops of 2026, tested", url: "https://example.com", source: "The Verge"),
        ]
        m.unread = ["1", "3"]
        let view = NewsList(model: m, accent: Color(hex: "#2B4C9B") ?? .blue).frame(width: 400).background(Color(nsColor: .windowBackgroundColor))
        let r = ImageRenderer(content: view); r.scale = 2
        guard let img = r.nsImage else { print("render failed"); return }
        savePNG(img, to: path)
    }

    /// Debug: the message bubble with a medium-length answer and an action button.
    @MainActor static func renderBubblePreview(to path: String) {
        let m = BubbleModel()
        m.mode = .message
        m.text = "This text is a standard functional test payload. It combines a classic English pangram, a phrase containing all 26 letters of the alphabet, with an explicit test harness instruction.\n\nThe secondary sentence defines the input's purpose: validating that the clipboard pipeline ingests raw text without truncation.\n\nNot bad, bub."
        m.actionLabel = "Copy"
        let view = BubbleView(model: m, accent: Color(hex: "#F2C31B") ?? .yellow).background(Color(nsColor: .windowBackgroundColor))
        let r = ImageRenderer(content: view); r.scale = 2
        guard let img = r.nsImage else { print("render failed"); return }
        savePNG(img, to: path)
    }

    /// Debug: every head variant (idle, talking, unmasked, angry, profile) per hero at 6×, head rows only.
    static func renderHeads(to path: String) {
        let poses: [Pose] = [.idle, .talkOpen, .eat0, .angry, .side, .lookLeft]
        let px: CGFloat = 6
        let cellW = 80 * px + 12, cellH = 52 * px + 12
        let size = NSSize(width: cellW * CGFloat(poses.count), height: cellH * CGFloat(Characters.all.count))
        let img = NSImage(size: size, flipped: true) { _ in
            NSColor(hex: "#D9DEE6")!.setFill(); NSRect(origin: .zero, size: size).fill()
            for (r, c) in Characters.all.enumerated() {
                for (k, p) in poses.enumerated() {
                    let im = image(for: c, pose: p, pixel: px, rows: 0..<52, smooth: false)
                    im.draw(in: NSRect(x: CGFloat(k) * cellW + 6, y: CGFloat(r) * cellH + 6, width: im.size.width, height: im.size.height), from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
                }
            }
            return true
        }
        savePNG(img, to: path)
    }

    static func renderSheet(to path: String) {
        let table: [String: Pose] = ["idle": .idle, "blink": .blink, "talk": .talkOpen, "wave0": .wave0, "wave1": .wave1, "armUp": .armUp, "armOut": .armOut, "cheer": .cheer,
                                     "clawsUp": .clawsUp, "sleep": .sleep, "held": .held, "happy": .happy, "lookLeft": .lookLeft, "lookRight": .lookRight, "land": .land,
                                     "wolf": .wolf, "drink0": .drink0, "drink1": .drink1, "eat0": .eat0, "eat1": .eat1, "sit0": .sit0, "sit1": .sit1, "watch": .watch,
                                     "palms": .palms, "angry": .angry, "hangPhone": .hangPhone, "side": .side, "climb0": .climb0, "climb1": .climb1, "crawl0": .crawl0, "crawl1": .crawl1]
        // MORGAN_POSES="idle,wave1,..." picks the columns; default is a broad set
        let names = (ProcessInfo.processInfo.environment["MORGAN_POSES"] ?? "idle,wave1,armOut,cheer,drink1,eat1,watch,palms,land,wolf,sit0,sleep,side,climb0,climb1,crawl0,crawl1,angry,hangPhone").split(separator: ",")
        let poses: [Pose] = names.compactMap { table[String($0).trimmingCharacters(in: .whitespaces)] }
        let px: CGFloat = 2
        let cellW = CGFloat(SpriteConst.fineWidth) * px + 12
        let cellH = CGFloat(SpriteConst.fineHeight + 1) * px + 12
        let size = NSSize(width: cellW * CGFloat(poses.count), height: cellH * CGFloat(Characters.all.count))
        let img = NSImage(size: size, flipped: true) { rect in
            NSColor(hex: "#DDE3EA")!.setFill(); rect.fill()
            for (ci, c) in Characters.all.enumerated() {
                for (pi, p) in poses.enumerated() {
                    let sprite = image(for: c, pose: p, pixel: px)
                    let origin = NSPoint(x: CGFloat(pi) * cellW + 6, y: CGFloat(ci) * cellH + 6)
                    sprite.draw(in: NSRect(origin: origin, size: sprite.size), from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
                }
            }
            return true
        }
        guard let tiff = img.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff), let png = rep.representation(using: .png, properties: [:]) else { return }
        try? png.write(to: URL(fileURLWithPath: path))
    }
}
