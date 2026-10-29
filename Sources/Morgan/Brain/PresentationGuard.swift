import AppKit
import CoreGraphics

/// Is a meeting or a presentation on? Then nothing of Morgan's takes the whole screen: a meeting app in front, a call in
/// a browser tab, any app in full screen (a talk, a shared window, a film), Keynote or PowerPoint on stage. Reads only
/// the front app and the window list; nothing is clicked or captured.
enum PresentationGuard {
    static let meetingApps: Set<String> = ["zoom.us", "zoom", "zoom workplace", "microsoft teams", "teams", "ms teams", "webex", "cisco webex meetings", "google meet", "meet", "facetime", "keynote",
                                           "microsoft powerpoint", "powerpoint", "around", "whereby", "loom", "obs", "obs studio", "screenflow", "quicktime player", "slack huddle", "gather"]
    static let meetingTitleMarks = ["meet.google.com", "meet - ", "google meet", "zoom meeting", "zoom webinar", "webex", "huddle", "is sharing", "sharing your screen", "teams meeting", "microsoft teams",
                                    "whereby", "around.co", "gather.town", "livestorm", "slideshow", "presenter view", "presenting", "screen share", "share screen"]

    static func isMeetingApp(_ name: String) -> Bool { meetingApps.contains(name.lowercased().trimmingCharacters(in: .whitespaces)) }
    static func isMeetingTitle(_ title: String) -> Bool { let l = title.lowercased(); return meetingTitleMarks.contains { l.contains($0) } }

    /// The windows of one process that are on screen at the normal level: title and bounds (top-left based).
    static func windows(of pid: pid_t, allSpaces: Bool = false) -> [(title: String, bounds: CGRect)] {
        guard let list = CGWindowListCopyWindowInfo(allSpaces ? [.optionAll, .excludeDesktopElements] : [.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else { return [] }
        return list.compactMap { w in
            guard (w[kCGWindowOwnerPID as String] as? Int32) == pid, (w[kCGWindowLayer as String] as? Int) == 0,
                  let dict = w[kCGWindowBounds as String] as? NSDictionary, let r = CGRect(dictionaryRepresentation: dict), r.width >= 200, r.height >= 100 else { return nil }
            return ((w[kCGWindowName as String] as? String) ?? "", r)
        }
    }
    /// Every window of a process the window server knows, any Space and any layer: for diagnosis.
    static func describeWindows(of pid: pid_t) -> String {
        guard let list = CGWindowListCopyWindowInfo([.optionAll], kCGNullWindowID) as? [[String: Any]] else { return "no window list" }
        let mine = list.filter { ($0[kCGWindowOwnerPID as String] as? Int32) == pid }
        return mine.map { w in
            let r = (w[kCGWindowBounds as String] as? NSDictionary).flatMap { CGRect(dictionaryRepresentation: $0) } ?? .zero
            return "“\((w[kCGWindowName as String] as? String) ?? "")” layer \((w[kCGWindowLayer as String] as? Int) ?? -1) \(Int(r.width))×\(Int(r.height)) on=\((w[kCGWindowIsOnscreen as String] as? Bool) ?? false)"
        }.joined(separator: "; ")
    }
    /// A window the size of a display: a full-screen app, a slideshow, a shared screen.
    static func fillsAScreen(_ r: CGRect, screens: [CGSize]) -> Bool { screens.contains { abs(r.width - $0.width) <= 2 && abs(r.height - $0.height) <= 2 } }

    @MainActor static func presenting() -> Bool {
        guard let app = NSWorkspace.shared.frontmostApplication, app.processIdentifier != getpid() else { return false }
        let name = app.localizedName ?? ""
        if isMeetingApp(name) { return true }
        let ws = windows(of: app.processIdentifier)
        if ws.contains(where: { isMeetingTitle($0.title) }) { return true }
        if name != "Finder", ws.contains(where: { fillsAScreen($0.bounds, screens: NSScreen.screens.map { $0.frame.size }) }) { return true }
        return false
    }
}
