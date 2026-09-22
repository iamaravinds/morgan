import AppKit
import Carbon.HIToolbox
import Combine

/// Global keyboard shortcuts via Carbon RegisterEventHotKey (no Accessibility permission needed).
/// Spec format: "ctrl+alt+space", "cmd+shift+t", "ctrl+opt+f5".
@MainActor
final class HotKeyManager: ObservableObject {
    static let shared = HotKeyManager()
    @Published private(set) var status: [String: String] = [:]   // spec -> error (empty = ok)

    private var refs: [UInt32: EventHotKeyRef] = [:]
    private var actions: [UInt32: () -> Void] = [:]
    private var handlerInstalled = false
    private var nextID: UInt32 = 1

    func unregisterAll() {
        for (_, ref) in refs { UnregisterEventHotKey(ref) }
        refs.removeAll(); actions.removeAll(); status.removeAll()
    }

    func register(_ spec: String, action: @escaping () -> Void) {
        let key = spec.trimmingCharacters(in: .whitespaces).lowercased()
        guard !key.isEmpty else { return }
        guard let (mods, code) = HotKeyManager.parse(key) else { status[spec] = "Can't parse"; return }
        installHandler()
        let id = nextID; nextID += 1
        var ref: EventHotKeyRef?
        let hk = EventHotKeyID(signature: 0x4D52_474E, id: id)   // 'MRGN'
        let err = RegisterEventHotKey(code, mods, hk, GetApplicationEventTarget(), 0, &ref)
        guard err == noErr, let ref else { status[spec] = "In use by another app"; return }
        refs[id] = ref; actions[id] = action
        status[spec] = ""
    }

    private func installHandler() {
        guard !handlerInstalled else { return }
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let ptr = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(GetApplicationEventTarget(), { _, event, userData -> OSStatus in
            guard let event, let userData else { return noErr }
            var hk = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
                              MemoryLayout<EventHotKeyID>.size, nil, &hk)
            let mgr = Unmanaged<HotKeyManager>.fromOpaque(userData).takeUnretainedValue()
            DispatchQueue.main.async { MainActor.assumeIsolated { mgr.actions[hk.id]?() } }
            return noErr
        }, 1, &spec, ptr, nil)
        handlerInstalled = true
    }

    static let keyCodes: [String: UInt32] = [
        "a": 0, "s": 1, "d": 2, "f": 3, "h": 4, "g": 5, "z": 6, "x": 7, "c": 8, "v": 9, "b": 11, "q": 12, "w": 13, "e": 14, "r": 15,
        "y": 16, "t": 17, "1": 18, "2": 19, "3": 20, "4": 21, "6": 22, "5": 23, "=": 24, "9": 25, "7": 26, "-": 27, "8": 28, "0": 29,
        "]": 30, "o": 31, "u": 32, "[": 33, "i": 34, "p": 35, "l": 37, "j": 38, "'": 39, "k": 40, ";": 41, "\\": 42, ",": 43, "/": 44,
        "n": 45, "m": 46, ".": 47, "`": 50, "space": 49, "return": 36, "enter": 36, "tab": 48, "delete": 51, "esc": 53, "escape": 53,
        "f1": 122, "f2": 120, "f3": 99, "f4": 118, "f5": 96, "f6": 97, "f7": 98, "f8": 100, "f9": 101, "f10": 109, "f11": 103, "f12": 111,
        "left": 123, "right": 124, "down": 125, "up": 126,
    ]

    static func parse(_ spec: String) -> (UInt32, UInt32)? {
        var mods: UInt32 = 0
        var key: String?
        for raw in spec.split(whereSeparator: { $0 == "+" || $0 == "-" && spec.count > 1 }) {
            let part = raw.trimmingCharacters(in: .whitespaces)
            switch part {
            case "cmd", "command", "⌘": mods |= UInt32(cmdKey)
            case "ctrl", "control", "⌃": mods |= UInt32(controlKey)
            case "alt", "opt", "option", "⌥": mods |= UInt32(optionKey)
            case "shift", "⇧": mods |= UInt32(shiftKey)
            default: key = part
            }
        }
        guard let key, let code = keyCodes[key], mods != 0 else { return nil }
        return (mods, code)
    }

    static func pretty(_ spec: String) -> String {
        spec.lowercased().replacingOccurrences(of: "ctrl", with: "⌃").replacingOccurrences(of: "control", with: "⌃")
            .replacingOccurrences(of: "alt", with: "⌥").replacingOccurrences(of: "opt", with: "⌥").replacingOccurrences(of: "option", with: "⌥")
            .replacingOccurrences(of: "cmd", with: "⌘").replacingOccurrences(of: "command", with: "⌘")
            .replacingOccurrences(of: "shift", with: "⇧").replacingOccurrences(of: "+", with: "").uppercased()
    }
}
