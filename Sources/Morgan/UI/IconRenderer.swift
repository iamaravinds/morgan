import AppKit
import SwiftUI

enum IconRenderer {
    /// Rasterises a pose at an integer device scale, then sizes the NSImage to `pixel` points per fine cell (no seams, no blur).

    static func headImage(for c: PetCharacter, pixel: CGFloat, primary: String?, secondary: String?, accent: String?) -> NSImage {
        HoloPreview.icon(colors: HoloColors(hex: c.hexPalette(primary: primary, secondary: secondary, accent: accent)), size: 18)
    }

    /// 1024x1024 PNG app icon: rounded dark tile with the current default character.
    /// 1024x1024 PNG app icon: rounded dark tile with MORGAN's lattice.
    static func renderIcon(to path: String) {
        let c = Characters.morgan
        let size = NSSize(width: 1024, height: 1024)
        let img = NSImage(size: size, flipped: false) { rect in
            let tile = NSBezierPath(roundedRect: rect.insetBy(dx: 60, dy: 60), xRadius: 200, yRadius: 200)
            NSColor(hex: "#1E1E2E")!.setFill()
            tile.fill()
            if let ctx = NSGraphicsContext.current?.cgContext {
                let f = HoloPreview.staticFrame(center: CGPoint(x: rect.midX, y: rect.midY + 20), R: 300, px: 8, count: 220)
                HologramRenderer.draw(f, colors: HoloColors(hex: c.hexPalette()), in: ctx)
            }
            return true
        }
        savePNG(img, to: path)
    }

    /// Renders every character in every pose and every trick frame; crashes early if any sprite row is malformed.
    /// Builds every formation every scene uses; a malformed shape fails here, not on screen.
    @MainActor static func validateAll() { HoloPreview.validateAll() }

    static func savePNG(_ img: NSImage, to path: String) {
        guard let tiff = img.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff), let png = rep.representation(using: .png, properties: [:]) else { return }
        try? FileManager.default.createDirectory(at: URL(fileURLWithPath: path).deletingLastPathComponent(), withIntermediateDirectories: true)
        try? png.write(to: URL(fileURLWithPath: path))
    }

    /// Debug: one trick, every step, big pixels, 6 per row.

    /// Debug: every trick, one row per trick, one cell per step (full 44×36 canvas).
}

extension IconRenderer {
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

}
