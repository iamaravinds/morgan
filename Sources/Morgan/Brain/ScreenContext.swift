import AppKit
import ScreenCaptureKit
import CoreGraphics
import Vision

/// What Morgan can tell about the screen it's sitting on.
struct ScreenSnapshot {
    var app: String = "the desktop"
    var bundleID: String = ""
    var windowTitle: String = ""
    var text: [String] = []          // OCR lines, already redacted (may be empty)
    var ocrAllowed: Bool = true      // false = Screen Recording permission not granted
    var sensitive = false            // a window Morgan refuses to read (password manager, banking, sign-in…)

    /// One compact line for a bubble.
    var oneLine: String {
        var s = app
        if !windowTitle.isEmpty { s += " — \(windowTitle)" }
        return s
    }

    /// A block for the LLM system prompt / a contextual remark.
    var forPrompt: String {
        if sensitive { return "Frontmost app: \(app) (a private window: its contents are not read)." }
        var s = "Frontmost app: \(app)."
        if !windowTitle.isEmpty { s += " Window: \"\(windowTitle)\"." }
        if !text.isEmpty { s += " Visible text: " + text.prefix(10).joined(separator: " · ") }
        return s
    }
}

enum ScreenContext {
    /// The app in front right now.
    static func frontApp() -> (name: String, bundleID: String) {
        let a = NSWorkspace.shared.frontmostApplication
        return (a?.localizedName ?? "the desktop", a?.bundleIdentifier ?? "")
    }

    /// Screen-recording permission (required for window titles of other apps and for OCR).
    static func hasCapturePermission() -> Bool { CGPreflightScreenCaptureAccess() }
    @discardableResult static func requestCapturePermission() -> Bool { CGRequestScreenCaptureAccess() }

    /// The top-most ordinary window at a screen point (CoreGraphics top-left coords), skipping our own windows.
    static func windowUnder(_ p: CGPoint, excludingPID pid: pid_t) -> (owner: String, title: String, bounds: CGRect)? {
        guard let infos = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] else { return nil }
        for w in infos {
            let layer = w[kCGWindowLayer as String] as? Int ?? 0
            let opid = pid_t(w[kCGWindowOwnerPID as String] as? Int ?? 0)
            let owner = w[kCGWindowOwnerName as String] as? String ?? ""
            if layer != 0 || opid == pid || owner == "Morgan" { continue }        // only normal app windows, not ours
            guard let b = w[kCGWindowBounds as String] as? [String: CGFloat],
                  let x = b["X"], let y = b["Y"], let width = b["Width"], let height = b["Height"] else { continue }
            let rect = CGRect(x: x, y: y, width: width, height: height)
            if rect.contains(p) {
                let title = w[kCGWindowName as String] as? String ?? ""            // often empty without capture permission
                return (owner, title, rect)
            }
        }
        return nil
    }

    /// Capture a screen region (CG top-left coords) with ScreenCaptureKit, leaving Morgan's own windows out. Needs Screen
    /// Recording permission. Called off the main thread (it waits for the capture); nil when permission or the display is missing.
    static func capture(_ rect: CGRect, belowWindow: CGWindowID = kCGNullWindowID) -> CGImage? {
        guard !Thread.isMainThread else { return nil }
        let sem = DispatchSemaphore(value: 0)
        nonisolated(unsafe) var result: CGImage?
        Task {
            defer { sem.signal() }
            do {
                let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
                guard let display = content.displays.first(where: { $0.frame.intersects(rect) }) ?? content.displays.first else { return }
                let mine = content.windows.filter { $0.owningApplication?.processID == getpid() }
                let filter = SCContentFilter(display: display, excludingWindows: mine)
                let cfg = SCStreamConfiguration()
                let local = CGRect(x: rect.minX - display.frame.minX, y: rect.minY - display.frame.minY, width: rect.width, height: rect.height)
                    .intersection(CGRect(origin: .zero, size: display.frame.size))
                guard local.width > 8, local.height > 8 else { return }
                let scale = NSScreen.screens.first { ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID) == display.displayID }?.backingScaleFactor ?? 2
                cfg.sourceRect = local
                cfg.width = Int(local.width * scale); cfg.height = Int(local.height * scale)
                cfg.showsCursor = false
                cfg.captureResolution = .best
                result = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: cfg)
            } catch { }
        }
        _ = sem.wait(timeout: .now() + 4)
        return result
    }

    /// One window of ours as a PNG, through ScreenCaptureKit, whatever Space it is on (for scripted checks). Off the main thread.
    static func snapshot(windowNumber: Int, to path: String) -> String {
        guard !Thread.isMainThread else { return "call off the main thread" }
        let sem = DispatchSemaphore(value: 0)
        nonisolated(unsafe) var outcome = "no capture"
        Task {
            defer { sem.signal() }
            do {
                let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
                guard let win = content.windows.first(where: { Int($0.windowID) == windowNumber }) else { outcome = "window \(windowNumber) not found"; return }
                let filter = SCContentFilter(desktopIndependentWindow: win)
                let cfg = SCStreamConfiguration()
                cfg.width = Int(win.frame.width * 2); cfg.height = Int(win.frame.height * 2); cfg.showsCursor = false; cfg.captureResolution = .best
                let img = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: cfg)
                let rep = NSBitmapImageRep(cgImage: img)
                guard let png = rep.representation(using: .png, properties: [:]) else { outcome = "no png"; return }
                try png.write(to: URL(fileURLWithPath: path))
                outcome = "saved \(img.width)×\(img.height) to \(path)"
            } catch { outcome = "failed: \(error.localizedDescription)" }
        }
        _ = sem.wait(timeout: .now() + 8)
        return outcome
    }

    /// The frontmost app's front window (owner, title, bounds). Titles are empty without Screen Recording permission.
    static func frontWindow(excludingPID pid: pid_t) -> (owner: String, title: String, bounds: CGRect)? {
        let front = NSWorkspace.shared.frontmostApplication
        guard let fpid = front?.processIdentifier, fpid != pid,
              let infos = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] else { return nil }
        for w in infos {
            let layer = w[kCGWindowLayer as String] as? Int ?? 0
            let opid = pid_t(w[kCGWindowOwnerPID as String] as? Int ?? 0)
            guard layer == 0, opid == fpid,
                  let b = w[kCGWindowBounds as String] as? [String: CGFloat], let x = b["X"], let y = b["Y"], let width = b["Width"], let height = b["Height"],
                  width > 80, height > 60 else { continue }
            let owner = front?.localizedName ?? (w[kCGWindowOwnerName as String] as? String ?? "")
            return (owner, w[kCGWindowName as String] as? String ?? "", CGRect(x: x, y: y, width: width, height: height))
        }
        return nil
    }

    /// The topmost normal window on each display (owner, title, bounds), for what is on the other monitors while you
    /// work. Global CG coordinates (top-left of the main display), so every screen is covered.
    static func topWindowPerDisplay(excludingPID pid: pid_t) -> [(owner: String, title: String, bounds: CGRect)] {
        guard let infos = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] else { return [] }
        let mainH = NSScreen.screens.first?.frame.height ?? 0
        let displays = NSScreen.screens.map { CGRect(x: $0.frame.minX, y: mainH - $0.frame.maxY, width: $0.frame.width, height: $0.frame.height) }
        var out: [(owner: String, title: String, bounds: CGRect)] = []
        var taken = Set<Int>()
        for w in infos {
            guard (w[kCGWindowLayer as String] as? Int ?? 0) == 0, pid_t(w[kCGWindowOwnerPID as String] as? Int ?? 0) != pid,
                  let b = w[kCGWindowBounds as String] as? [String: CGFloat], let x = b["X"], let y = b["Y"], let width = b["Width"], let height = b["Height"],
                  width > 200, height > 120 else { continue }
            let r = CGRect(x: x, y: y, width: width, height: height)
            guard let d = displays.indices.first(where: { !taken.contains($0) && displays[$0].intersects(r) }) else { continue }
            taken.insert(d)
            out.append((w[kCGWindowOwnerName as String] as? String ?? "", w[kCGWindowName as String] as? String ?? "", r))
            if taken.count == displays.count { break }
        }
        return out
    }

    /// Capture a window's area and read its text, redacted. Pure CoreGraphics + Vision: safe off the main thread.
    static func readText(in rect: CGRect, belowWindow: CGWindowID) -> [String] {
        guard let img = capture(rect, belowWindow: belowWindow) else { return [] }
        return PIIRedactor.scrub(lines: ocr(img, max: 60, accurate: true))
    }

    /// Read text from an image (a fast pass by default; `accurate` for a whole window).
    static func ocr(_ image: CGImage, max: Int = 14, accurate: Bool = false) -> [String] {
        let req = VNRecognizeTextRequest()
        req.recognitionLevel = accurate ? .accurate : .fast
        req.usesLanguageCorrection = false
        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        try? handler.perform([req])
        let obs = (req.results ?? [])
            .sorted { ($0.boundingBox.origin.y, $0.boundingBox.origin.x) > ($1.boundingBox.origin.y, $1.boundingBox.origin.x) }   // top-to-bottom
        var lines: [String] = []
        for o in obs {
            guard let t = o.topCandidates(1).first?.string.trimmingCharacters(in: .whitespaces), t.count > 1 else { continue }
            lines.append(t)
            if lines.count >= max { break }
        }
        return lines
    }

    /// Build a snapshot of what's under/around the pet. `petPoint` is in CG top-left coords; `belowWindow` is the
    /// pet panel's window number so the capture excludes Morgan. OCR runs only if `ocr` and permission allow it.
    static func snapshot(petPoint: CGPoint, selfPID: pid_t, belowWindow: CGWindowID, ocr wantOCR: Bool, blocked: [String] = []) -> ScreenSnapshot {
        var snap = ScreenSnapshot()
        let front = frontApp()
        snap.app = front.name; snap.bundleID = front.bundleID
        let win = windowUnder(petPoint, excludingPID: selfPID)
        if let win, !win.owner.isEmpty { snap.app = win.owner }
        snap.ocrAllowed = hasCapturePermission()
        if PIIRedactor.isSensitive(app: snap.app, title: win?.title ?? "", blocked: blocked) { snap.sensitive = true; return snap }
        snap.windowTitle = PIIRedactor.scrub(win?.title ?? "")
        guard wantOCR, snap.ocrAllowed else { return snap }
        // capture the window under the pet, else a box around the pet
        let region = win?.bounds ?? CGRect(x: petPoint.x - 260, y: petPoint.y - 200, width: 520, height: 300)
        if let img = capture(region, belowWindow: belowWindow) {
            snap.text = PIIRedactor.scrub(lines: ocr(img))
            if snap.windowTitle.isEmpty, let first = snap.text.first, first.count <= 60 { snap.windowTitle = first }   // fall back to the top line
        }
        return snap
    }
}
