import AppKit
import ApplicationServices

/// What you type, anywhere: the focused text field of the front app is read through the Accessibility API once a
/// second while you are active. The field's value is tracked until you pause, submit (the field empties) or move on,
/// then saved with what was around it: the field's label or placeholder, its parents' titles, the window, the page URL
/// for browsers, the app. Secure fields (passwords, one-time codes, card numbers) are never read; everything saved goes
/// through the PII redactor first.
struct TypedInput {
    var ts: Double
    var app: String
    var window: String
    var field: String
    var url: String
    var text: String
}

final class TypingWatcher {
    /// Where the eye is, and what the field said last.
    private struct Tracking {
        var key: String
        var app: String
        var window: String
        var field: String
        var url: String
        var text: String
        var lastChange: Date
        var rowID: Int64 = 0          // the saved row, so a longer version replaces it instead of adding another
    }
    private var current: Tracking?
    /// Called when a field empties after typing: the message was sent (or the draft thrown away).
    var onSent: ((TypedInput) -> Void)?
    private var lastCommitted: [String: String] = [:]    // field key → last text saved (no duplicates)

    static let textRoles: Set<String> = ["AXTextField", "AXTextArea", "AXComboBox", "AXSearchField"]
    static let terminalApps = ["terminal", "warp", "iterm", "ghostty", "kitty", "alacritty", "stable"]
    static let secretWords = ["password", "passcode", "passphrase", "otp", "one-time", "verification code", "cvv", "cvc", "card number", "pin", "ssn", "secret", "token", "api key"]

    static var trusted: Bool { AXIsProcessTrusted() }
    static func requestTrust() { _ = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary) }

    /// One look at the focused field. Returns an input to save (or update) when something is ready.
    func tick(now: Date, excludingPID pid: pid_t, save: (TypedInput, _ replacing: Int64) -> Int64) {
        guard Self.trusted else { return }
        guard let (el, info) = Self.focusedField(excludingPID: pid) else {
            if let c = current { commit(c, at: now, save: save) }                   // focus left the field: save what was there
            current = nil
            return
        }
        let key = info.key
        var text = (Self.attr(el, kAXValueAttribute) as? String) ?? ""
        if Self.terminalApps.contains(where: { info.app.lowercased().contains($0) }) {            // a terminal's "field" is its whole screen: keep the line being typed
            text = text.split(separator: "\n").last(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty }).map(String.init) ?? ""
        }
        if text.count > 4000 { text = String(text.prefix(4000)) }
        if var c = current, c.key == key {
            if text.isEmpty && !c.text.isEmpty {                                   // submitted / cleared
                commit(c, at: now, save: save); current = nil
                let sent = c.text.trimmingCharacters(in: .whitespacesAndNewlines)
                if sent.count >= 2 { onSent?(TypedInput(ts: now.timeIntervalSince1970, app: c.app, window: c.window, field: c.field, url: c.url, text: sent)) }
                return
            }
            if text != c.text { c.text = text; c.lastChange = now; if !c.text.isEmpty && c.rowID != 0 && !text.hasPrefix(c.text) { c.rowID = 0 } }
            else if !c.text.isEmpty && now.timeIntervalSince(c.lastChange) >= 3 && lastCommitted[key] != c.text {   // paused: save, replacing the earlier save
                c.rowID = save(TypedInput(ts: now.timeIntervalSince1970, app: c.app, window: c.window, field: c.field, url: c.url, text: c.text), c.rowID)
                lastCommitted[key] = c.text
                if lastCommitted.count > 200 { lastCommitted = [key: c.text] }               // a day of fields, not a month of them
            }
            current = c
        } else {
            if let c = current { commit(c, at: now, save: save) }
            current = Tracking(key: key, app: info.app, window: info.window, field: info.field, url: info.url, text: text, lastChange: now)
        }
    }

    private func commit(_ c: Tracking, at now: Date, save: (TypedInput, Int64) -> Int64) {
        let t = c.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard t.count >= 2, lastCommitted[c.key] != t else { return }
        _ = save(TypedInput(ts: now.timeIntervalSince1970, app: c.app, window: c.window, field: c.field, url: c.url, text: t), c.rowID)
        lastCommitted[c.key] = t
        if lastCommitted.count > 200 { lastCommitted = [c.key: t] }
    }

    // MARK: accessibility

    static func attr(_ el: AXUIElement, _ name: String) -> AnyObject? {
        var v: CFTypeRef?
        return AXUIElementCopyAttributeValue(el, name as CFString, &v) == .success ? v : nil
    }
    private static func string(_ el: AXUIElement, _ name: String) -> String { (attr(el, name) as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "" }

    /// The focused element if it is a text input we may read, with its surroundings.
    static func focusedField(excludingPID pid: pid_t) -> (AXUIElement, (key: String, app: String, window: String, field: String, url: String))? {
        let system = AXUIElementCreateSystemWide()
        var focusedRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(system, kAXFocusedUIElementAttribute as CFString, &focusedRef) == .success, let f = focusedRef,
              CFGetTypeID(f) == AXUIElementGetTypeID() else { return nil }
        let el = f as! AXUIElement
        var owner: pid_t = 0
        AXUIElementGetPid(el, &owner)
        guard owner != pid else { return nil }
        let role = string(el, kAXRoleAttribute), subrole = string(el, kAXSubroleAttribute)
        guard textRoles.contains(role) || subrole == "AXSearchField" else { return nil }
        if role == "AXSecureTextField" || subrole == "AXSecureTextField" { return nil }
        let app = NSRunningApplication(processIdentifier: owner)?.localizedName ?? "an app"
        // labels around the field: its own title / description / placeholder, then two parents up
        var labels: [String] = [string(el, kAXTitleAttribute), string(el, kAXDescriptionAttribute), string(el, kAXPlaceholderValueAttribute)]
        var p: AXUIElement? = attr(el, kAXParentAttribute).map { $0 as! AXUIElement }
        var url = ""
        for _ in 0..<6 {
            guard let parent = p else { break }
            if labels.count < 6 { labels.append(string(parent, kAXTitleAttribute)); labels.append(string(parent, kAXDescriptionAttribute)) }
            if url.isEmpty, string(parent, kAXRoleAttribute) == "AXWebArea" {
                if let u = attr(parent, "AXURL") as? URL { url = u.absoluteString } else if let d = attr(parent, "AXDocument") as? String { url = d }
            }
            p = attr(parent, kAXParentAttribute).map { $0 as! AXUIElement }
        }
        let field = labels.filter { !$0.isEmpty }.first ?? role.replacingOccurrences(of: "AX", with: "")
        let joined = (labels.joined(separator: " ") + " " + field).lowercased()
        if secretWords.contains(where: { joined.contains($0) }) { return nil }                // it says password / code / card: never
        let window = attr(el, kAXWindowAttribute).map { string($0 as! AXUIElement, kAXTitleAttribute) } ?? ""
        if PIIRedactor.isSensitive(app: app, title: window, blocked: []) { return nil }
        if url.isEmpty, let wAny = attr(el, kAXWindowAttribute), let u = attr(wAny as! AXUIElement, "AXDocument") as? String { url = u }
        let key = "\(owner)|\(CFHash(el))|\(field)"
        return (el, (key, app, PIIRedactor.scrub(window), PIIRedactor.scrub(String(field.prefix(80))), TypingWatcher.cleanURL(url)))
    }

    /// A page address without its query string or fragment (tokens and session ids live there); file URLs keep only the file name.
    static func cleanURL(_ raw: String) -> String {
        guard !raw.isEmpty, let u = URL(string: raw) else { return "" }
        if u.isFileURL { return u.lastPathComponent }
        guard let host = u.host else { return "" }
        let path = u.path == "/" ? "" : u.path
        return String((host + path).prefix(200))
    }
    /// Debug: describe the focused field right now (`Morgan --ax-focus`).
    static func describeFocus() -> String {
        guard trusted else { return "Accessibility not granted to this process" }
        guard let (el, info) = focusedField(excludingPID: getpid()) else { return "focused element is not a readable text field" }
        let value = (attr(el, kAXValueAttribute) as? String) ?? ""
        return "app=\(info.app) window=\(info.window) field=\(info.field) url=\(info.url) value=\(PIIRedactor.scrub(String(value.prefix(120))))"
    }
}
