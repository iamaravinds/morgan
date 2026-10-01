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
        guard let appName = Brain.terminalName(t.term) else {
            if !t.cwd.isEmpty { NSWorkspace.shared.open(URL(fileURLWithPath: t.cwd)) }
            return "unknown terminal \(t.term); opened the folder"
        }
        switch appName {
        case "Terminal": return script(appleTerminal(tty: t.tty, cwd: t.cwd), app: appName)
        case "iTerm": return script(iTerm(tty: t.tty, cwd: t.cwd), app: appName)
        case "Warp": return warp(t)
        default:
            activate(appName); return "activated \(appName)"
        }
    }

    private static func activate(_ app: String) {
        if let a = NSWorkspace.shared.runningApplications.first(where: { $0.localizedName == app }) { a.activate(options: [.activateAllWindows]) }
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

    private static func warp(_ t: Target) -> String {
        activate("Warp")
        guard AXIsProcessTrusted(), let app = NSWorkspace.shared.runningApplications.first(where: { $0.localizedName == "Warp" }) else { return "Warp activated (no Accessibility to pick the tab)" }
        let ax = AXUIElementCreateApplication(app.processIdentifier)
        // the needles: the project folder's name (Claude Code puts it in the tab title), then the words it last said
        let project = (t.cwd as NSString).lastPathComponent.lowercased()
        let words = t.hint.lowercased().split(separator: " ").prefix(6).joined(separator: " ")
        enum Match: Int { case none = 0, screen = 1, title = 2 }
        func match(_ w: AXUIElement) -> Match {
            let title = str(w, kAXTitleAttribute).lowercased()
            if project.count > 2, title.contains(project) { return .title }
            let screen = children(w).compactMap { attr($0, kAXValueAttribute) as? String }.joined(separator: "\n").lowercased()
            if project.count > 2, screen.contains("/" + project + "\n") || screen.contains("/" + project + " ") || screen.hasSuffix("/" + project) { return .screen }
            if words.count > 12, screen.contains(words) { return .screen }
            return .none
        }
        func nextTabItem() -> AXUIElement? {
            guard let bar = attr(ax, kAXMenuBarAttribute) else { return nil }
            for item in children(bar as! AXUIElement) where str(item, kAXTitleAttribute) == "Window" {
                for menu in children(item) { for mi in children(menu) where str(mi, kAXTitleAttribute) == "Show Next Tab" { return mi } }
            }
            return nil
        }
        guard let windows = attr(ax, kAXWindowsAttribute) as? [AXUIElement], !windows.isEmpty else { return "Warp activated (no window)" }
        guard let next = nextTabItem() else { return "Warp activated (no tab menu)" }
        func press(_ n: Int = 1) { for _ in 0..<n { AXUIElementPerformAction(next, kAXPressAction as CFString); usleep(170_000) } }
        // one pass over each window's tabs: a title match wins at once, a screen match is remembered and returned to
        for (wi, win) in windows.prefix(4).enumerated() {
            if wi > 0 { AXUIElementPerformAction(win, kAXRaiseAction as CFString); usleep(200_000) }
            let start = str(win, kAXTitleAttribute)
            switch match(win) {
            case .title: return "Warp: front tab already matches “\(start)”"
            case .screen where t.cwd.isEmpty: return "Warp: front tab already matches"
            default: break
            }
            var screenHit: Int? = match(win) == .screen ? 0 : nil
            var steps = 0
            for _ in 0..<24 {
                press(); steps += 1
                let title = str(win, kAXTitleAttribute)
                let m = match(win)
                if m == .title { return "Warp: switched to tab “\(title)”" }
                if m == .screen, screenHit == nil { screenHit = steps }
                if title == start, steps > 0 { break }                              // back where this window started
            }
            if let hit = screenHit {                                                  // walk round again to the remembered tab
                press(hit); return "Warp: switched to the tab whose screen mentions “\(project)” (\(str(win, kAXTitleAttribute)))"
            }
            if windows.count > 1, wi + 1 < min(windows.count, 4) { continue }
        }
        if windows.count > 1 { AXUIElementPerformAction(windows[0], kAXRaiseAction as CFString) }
        return "Warp: no tab matched “\(project)”; left on “\(str(windows[0], kAXTitleAttribute))”"
    }
}
