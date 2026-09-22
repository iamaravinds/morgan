import Foundation
import Combine

struct PresetFile: Codable {
    var version: Int? = 1
    var categories: [String: [String]] = [:]
    var personas: [String: [String: [String]]]? = [:]
}

/// Message presets. Defaults are embedded; a user JSON file (Settings → Presets) is merged on top.
final class Presets: ObservableObject {
    static let shared = Presets()

    @Published private(set) var base: PresetFile = Presets.defaults()
    @Published private(set) var user: PresetFile? = nil
    @Published private(set) var loadError: String? = nil
    private var lastLine: [String: String] = [:]

    static func defaults() -> PresetFile {
        let data = Data(DefaultPresets.json.utf8)
        return (try? JSONDecoder().decode(PresetFile.self, from: data)) ?? PresetFile()
    }

    func load(userPath: String?) {
        loadError = nil
        guard let path = userPath, !path.isEmpty else { user = nil; return }
        do {
            let data = try Data(contentsOf: URL(fileURLWithPath: path))
            user = try JSONDecoder().decode(PresetFile.self, from: data)
        } catch {
            user = nil
            loadError = error.localizedDescription
        }
    }

    var categoryNames: [String] {
        var s = Set(base.categories.keys)
        if let u = user { s.formUnion(u.categories.keys) }
        return s.sorted()
    }

    var totalLines: Int {
        var n = base.categories.values.reduce(0) { $0 + $1.count }
        n += base.personas?.values.reduce(0) { $0 + $1.values.reduce(0) { $0 + $1.count } } ?? 0
        if let u = user {
            n += u.categories.values.reduce(0) { $0 + $1.count }
            n += u.personas?.values.reduce(0) { $0 + $1.values.reduce(0) { $0 + $1.count } } ?? 0
        }
        return n
    }

    func pool(_ category: String, character: String) -> [String] {
        var lines: [String] = []
        lines += base.categories[category] ?? []
        if let p = base.personas?[character]?[category] { lines += p; lines += p } // persona lines weighted 2x
        if let u = user {
            lines += u.categories[category] ?? []
            if let p = u.personas?[character]?[category] { lines += p; lines += p }
        }
        return lines
    }

    /// Random line for a category with template substitution. Avoids repeating the last line.
    func line(_ category: String, character: String, vars: [String: String]) -> String? {
        var p = pool(category, character: character)
        guard !p.isEmpty else { return nil }
        if p.count > 1, let last = lastLine[category] { p.removeAll { $0 == last } }
        guard let pick = p.randomElement() else { return nil }
        lastLine[category] = pick
        return Presets.substitute(pick, vars)
    }

    static func substitute(_ s: String, _ vars: [String: String]) -> String {
        var out = s
        for (k, v) in vars { out = out.replacingOccurrences(of: "{\(k)}", with: v) }
        return out
    }

    func exportDefaults(to url: URL) throws {
        try Data(DefaultPresets.json.utf8).write(to: url, options: .atomic)
    }
}
