import AppKit
import ApplicationServices

/// Bring the *right* terminal tab forward for a Claude session, not just the app.
/// Terminal.app and iTerm2 are scriptable: the tab is picked by its tty. Warp is not, and exposes no tabs through
/// Accessibility, only the front tab's title and screen; so Warp is walked with its own "Show Next Tab" menu item until
/// the front tab matches the session (Claude's ✳ title, the project folder, or the words it last said), stopping back
/// where it started if nothing matches.
@MainActor
enum TerminalFocus {
    struct Target { var term: String; var cwd: String; var tty: String; var hint: String }

    /// Returns a short description of what happened, for logs and tests.
    @discardableResult
    static func focus(_ t: Target) -> String {
        guard let appName = Brain.terminalName(t.term) ?? guess(t) else { return "no terminal known or running for the session" }
        switch appName {
        case "Terminal": return script(appleTerminal(tty: t.tty, cwd: t.cwd), app: appName)
        case "iTerm": return script(iTerm(tty: t.tty, cwd: t.cwd), app: appName)
        case "Warp": return warp(t)
        default:
            activate(appName); return "activated \(appName)"
        }
    }

    nonisolated static let knownTerminals = ["Warp", "iTerm", "Terminal", "Ghostty", "kitty", "Alacritty", "WezTerm", "Hyper", "Tabby"]
    /// No terminal named for the session: the running terminal whose window names the project, else the first running one we know. Never the Finder.
    static func guess(_ t: Target) -> String? {
        let running = NSWorkspace.shared.runningApplications.compactMap { a -> (name: String, titles: [String])? in
            guard let n = a.localizedName else { return nil }
            return (n, PresentationGuard.windows(of: a.processIdentifier).map(\.title))
        }
        return guess(project: (t.cwd as NSString).lastPathComponent, running: running)
    }
    nonisolated static func guess(project: String, running: [(name: String, titles: [String])]) -> String? {
        let known = knownTerminals.compactMap { k in running.first { $0.name.hasPrefix(k) }.map { (k, $0.titles) } }
        if project.count > 2, let hit = known.first(where: { $0.1.contains { $0.lowercased().contains(project.lowercased()) } }) { return hit.0 }
        return known.first?.0
    }
    /// What the walker would see, without pressing anything (RPC claude.focus with "dry": true).
    static func inspect(_ t: Target) -> String {
        let appName = Brain.terminalName(t.term) ?? guess(t) ?? "none"
        var out = "trusted=\(AXIsProcessTrusted()) · term=\(t.term.isEmpty ? "(none)" : t.term) → \(appName) · tty=\(t.tty.isEmpty ? "(none)" : t.tty)"
        guard let app = NSWorkspace.shared.runningApplications.first(where: { $0.localizedName == appName && $0.activationPolicy == .regular })
                ?? NSWorkspace.shared.runningApplications.first(where: { ($0.localizedName ?? "").hasPrefix(appName) }) else { return out + " · not running" }
        out += " · pid=\(app.processIdentifier)"
        let ax = AXUIElementCreateApplication(app.processIdentifier)
        var v: CFTypeRef?
        let err = AXUIElementCopyAttributeValue(ax, kAXWindowsAttribute as CFString, &v)
        out += " · ax windows=\(((v as? [AXUIElement]) ?? []).count) (err \(err.rawValue))"
        let cg = PresentationGuard.windows(of: app.processIdentifier, allSpaces: true).map(\.title)
        out += " · window titles=[" + cg.map { "“\($0)”" }.joined(separator: ", ") + "] · all=\(PresentationGuard.describeWindows(of: app.processIdentifier))"
        var fv: CFTypeRef?
        let ferr = AXUIElementCopyAttributeValue(AXUIElementCreateSystemWide(), kAXFocusedUIElementAttribute as CFString, &fv)
        if ferr == .success, let f = fv, CFGetTypeID(f) == AXUIElementGetTypeID() { var fp: pid_t = 0; AXUIElementGetPid(f as! AXUIElement, &fp); out += " · focused element pid=\(fp)" } else { out += " · focused element err \(ferr.rawValue)" }
        let project = (t.cwd as NSString).lastPathComponent.lowercased()
        if let f = cg.first { out += " · front names “\(project)”: \(f.lowercased().contains(project))" }
        return out
    }

    private static func activate(_ app: String) {
        if let a = NSWorkspace.shared.runningApplications.first(where: { ($0.localizedName ?? "").hasPrefix(app) }) { a.activate(options: [.activateAllWindows]) }
        else { let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/bin/open"); p.arguments = ["-a", app]; try? p.run() }
    }

    // MARK: Terminal.app / iTerm2 by tty (falls back to the window whose tab's cwd shows in its title)

    private static func appleTerminal(tty: String, cwd: String) -> String {
        """
        tell application "Terminal"
          activate
          repeat with w in windows
            repeat with t in tabs of w
              if (tty of t) is "\(tty)" then
                set selected tab of w to t
                set index of w to 1
                return "tab by tty"
              end if
            end repeat
          end repeat
        end tell
        return "no tab with tty"
        """
    }
    private static func iTerm(tty: String, cwd: String) -> String {
        """
        tell application "iTerm"
          activate
          repeat with w in windows
            repeat with t in tabs of w
              repeat with s in sessions of t
                if (tty of s) is "\(tty)" then
                  select t
                  select w
                  return "tab by tty"
                end if
              end repeat
            end repeat
          end repeat
        end tell
        return "no tab with tty"
        """
    }
    private static func script(_ source: String, app: String) -> String {
        var err: NSDictionary?
        let out = NSAppleScript(source: source)?.executeAndReturnError(&err).stringValue ?? "script failed: \(err?["NSAppleScriptErrorMessage"] ?? "?")"
        if out.hasPrefix("no tab") || out.hasPrefix("script failed") { activate(app) }
        return out
    }

    // MARK: Warp, by walking its tabs

    private static func attr(_ el: AXUIElement, _ name: String) -> AnyObject? {
        var v: CFTypeRef?
        return AXUIElementCopyAttributeValue(el, name as CFString, &v) == .success ? v : nil
    }
    private static func str(_ el: AXUIElement, _ n: String) -> String { (attr(el, n) as? String) ?? "" }
    private static func children(_ el: AXUIElement) -> [AXUIElement] { (attr(el, kAXChildrenAttribute) as? [AXUIElement]) ?? [] }

    /// Warp shows nothing of its windows or menus through Accessibility, so its tabs are walked with its own shortcut
    /// (⌘⇧] next tab, ⌘` next window) while the window title, read from the window server, is checked for the project
    /// (Claude Code titles the tab "✳ project") or the words it last said; the walk stops back where it started.
    private static func warp(_ t: Target) -> String {
        guard let app = NSWorkspace.shared.runningApplications.first(where: { $0.localizedName == "Warp" && $0.activationPolicy == .regular })
                ?? NSWorkspace.shared.runningApplications.first(where: { ($0.localizedName ?? "").hasPrefix("Warp") }) else { activate("Warp"); return "Warp launched" }
        app.activate(options: [.activateAllWindows])
        usleep(250_000)
        let pid = app.processIdentifier
        let project = (t.cwd as NSString).lastPathComponent.lowercased()
        let words = t.hint.lowercased().split(separator: " ").prefix(6).joined(separator: " ")
        func titles() -> [String] { let on = PresentationGuard.windows(of: pid).map(\.title); return on.isEmpty ? PresentationGuard.windows(of: pid, allSpaces: true).map(\.title) : on }
        func front() -> String { titles().first ?? "" }
        func matches(_ s: String) -> Bool { let l = s.lowercased(); return (project.count > 2 && l.contains(project)) || (words.count > 12 && l.contains(words)) }
        if matches(front()) { return "Warp: front tab already shows “\(front())”" }
        guard AXIsProcessTrusted() else { return "Warp activated (no Accessibility to switch tabs)" }
        guard !titles().isEmpty else { return "Warp activated (no window titles readable; Screen Recording lets Morgan read them)" }
        func key(_ code: CGKeyCode, _ flags: CGEventFlags) {
            for down in [true, false] {
                guard let e = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: down) else { continue }
                e.flags = flags; e.postToPid(pid)
            }
            usleep(200_000)
        }
        let windowCount = max(1, titles().count)
        for _ in 0..<windowCount {
            let start = front()
            for step in 0..<24 {
                key(30, [.maskCommand, .maskShift])                                      // ⌘⇧]  next tab
                let now = front()
                if matches(now) { return "Warp: switched to tab “\(now)”" }
                if now == start, step > 0 { break }                                     // back where this window started
            }
            if windowCount > 1 { key(50, [.maskCommand]) }                              // ⌘`  next window
        }
        return "Warp: no tab names “\(project)”; left on “\(front())”"
    }
}
