import SwiftUI
import AVFoundation
import ServiceManagement

struct SettingsView: View {
    @ObservedObject var settings: Settings
    @ObservedObject var memory: MemoryStore
    @ObservedObject var presets: Presets
    unowned let brain: Brain

    var body: some View {
        TabView {
            GeneralTab(settings: settings, brain: brain).tabItem { Label("General", systemImage: "gearshape") }
            CharacterTab(settings: settings).tabItem { Label("Character", systemImage: "person.crop.square") }
            RemindersTab(settings: settings, memory: memory).tabItem { Label("Reminders", systemImage: "bell") }
            SoundsTab(settings: settings).tabItem { Label("Sounds", systemImage: "speaker.wave.2") }
            BrainTab(settings: settings, brain: brain).tabItem { Label("Brain", systemImage: "brain") }
            MemoryTab(settings: settings, memory: memory).tabItem { Label("Memory", systemImage: "archivebox") }
            PresetsTab(settings: settings, presets: presets, brain: brain).tabItem { Label("Presets", systemImage: "text.bubble") }
            FunTab(settings: settings, memory: memory, brain: brain).tabItem { Label("Fun", systemImage: "sparkles") }
        }
        .frame(width: 600, height: 540)
    }
}

// MARK: - General

private struct GeneralTab: View {
    @ObservedObject var settings: Settings
    unowned let brain: Brain
    @State private var loginError = ""

    var body: some View {
        Form {
            Section("Names") {
                TextField("Pet name", text: $settings.data.petName, prompt: Text("Morgan"))
                TextField("How should it call you?", text: $settings.data.userName, prompt: Text(settings.character.callsYou + " (character default)"))
            }
            Section("Behaviour") {
                Toggle("Greet me on launch", isOn: $settings.data.greetOnLaunch)
                Toggle("Occasional comments", isOn: $settings.data.idleChatterEnabled)
                HStack {
                    Text("Every")
                    TextField("", value: $settings.data.idleChatterMinMinutes, format: .number).frame(width: 50)
                    Text("to")
                    TextField("", value: $settings.data.idleChatterMaxMinutes, format: .number).frame(width: 50)
                    Text("minutes")
                }.disabled(!settings.data.idleChatterEnabled)
                Toggle("React when dragged", isOn: $settings.data.reactToDrag)
                HStack {
                    Text("Bubble stays at least")
                    Slider(value: $settings.data.bubbleSeconds, in: 3...20, step: 1)
                    Text("\(Int(settings.data.bubbleSeconds))s").frame(width: 30)
                }
                HStack {
                    Text("Bubble & news opacity")
                    Slider(value: $settings.data.bubbleOpacity, in: 0.4...1.0)
                    Text("\(Int(settings.data.bubbleOpacity * 100))%").frame(width: 40)
                }
                HStack {
                    Text("Sleep after")
                    TextField("", value: $settings.data.sleepAfterMinutes, format: .number).frame(width: 50)
                    Text("min of no keyboard/mouse")
                }
            }
            Section("Quiet hours") {
                Toggle("Enable quiet hours (no chatter, no health nags)", isOn: $settings.data.quietHoursEnabled)
                HStack {
                    Text("From")
                    Picker("", selection: $settings.data.quietStartHour) { ForEach(0..<24, id: \.self) { Text(hourLabel($0)).tag($0) } }.frame(width: 90)
                    Text("to")
                    Picker("", selection: $settings.data.quietEndHour) { ForEach(0..<24, id: \.self) { Text(hourLabel($0)).tag($0) } }.frame(width: 90)
                }.disabled(!settings.data.quietHoursEnabled)
            }
            Section("Global shortcuts") {
                Toggle("Enable shortcuts", isOn: $settings.data.hotkeysEnabled)
                shortcutRow("Focus chat", $settings.data.hotkeyChat)
                shortcutRow("Do a trick", $settings.data.hotkeyTrick)
                shortcutRow("Go home / back", $settings.data.hotkeyHome)
                shortcutRow("Focus / stop", $settings.data.hotkeyFocus)
                shortcutRow("Clipboard brain", $settings.data.hotkeyClipboard)
                Text("Format: ctrl+alt+space, cmd+shift+t, ctrl+opt+f5. Keys: a–z, 0–9, space, return, tab, esc, f1–f12, arrows.").font(.caption).foregroundStyle(.secondary)
            }
            Section("Focus timer") {
                Stepper("Focus block: \(settings.data.focusMinutes) min", value: $settings.data.focusMinutes, in: 5...120, step: 5)
                Stepper("Break: \(settings.data.breakMinutes) min", value: $settings.data.breakMinutes, in: 1...30)
                Toggle("Show the countdown next to the menu bar icon", isOn: $settings.data.focusInMenuBar)
                Text("Say “focus 25 on the PR”, “break”, “stop focus”. Chatter, quotes, news, tricks and health nags pause while you focus; your own reminders still fire.").font(.caption).foregroundStyle(.secondary)
            }
            Section("Notes & to-dos") {
                Toggle("Show a morning brief once a day", isOn: $settings.data.briefEnabled)
                Text("Capture with “note: …” (also appended to inbox.md) and “todo: …”. Say “todos” for the list, “done <task>” to tick one off. Recurring reminders: “remind me to stand up every hour”, “… every weekday at 9am”.").font(.caption).foregroundStyle(.secondary)
            }
            Section("Dev buddy") {
                Toggle("Enable dev buddy", isOn: $settings.data.devBuddyEnabled)
                Toggle("Watch git repos (nudge on stale/behind)", isOn: $settings.data.gitWatchEnabled).disabled(!settings.data.devBuddyEnabled)
                if settings.data.watchedRepos.isEmpty {
                    Text("Add repos with “watch repo ~/code/thing”.").font(.caption).foregroundStyle(.secondary)
                } else {
                    ForEach(settings.data.watchedRepos, id: \.self) { r in
                        HStack {
                            Text((r as NSString).lastPathComponent).font(.system(.body, design: .rounded))
                            Text(r).font(.caption2).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                            Spacer()
                            Button(action: { settings.data.watchedRepos.removeAll { $0 == r } }) { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }.buttonStyle(.plain)
                        }
                    }
                }
                Stepper("Nudge after idle: \(settings.data.gitIdleMinutes) min", value: $settings.data.gitIdleMinutes, in: 15...480, step: 15).disabled(!settings.data.gitWatchEnabled)
                Toggle("Track my GitHub PRs (via gh)", isOn: $settings.data.prRadarEnabled).disabled(!settings.data.devBuddyEnabled)
                Text("Needs the gh CLI, logged in (gh auth login). Nudges when your PR is approved, gets changes requested, fails checks, or conflicts. Say “prs” to check now.").font(.caption).foregroundStyle(.secondary)
                HStack {
                    TextField("Log file to watch (optional)", text: $settings.data.logWatchPath)
                    Button(settings.data.logWatchEnabled ? "Stop" : "Watch") {
                        settings.data.logWatchEnabled ? brain.stopLogWatch() : brain.startLogWatch(settings.data.logWatchPath)
                    }.disabled(settings.data.logWatchPath.isEmpty && !settings.data.logWatchEnabled)
                }
                Text("Flinches and offers an Explain on ERROR/Traceback lines.").font(.caption).foregroundStyle(.secondary)
                Divider()
                Toggle("Watch Claude Code sessions", isOn: $settings.data.claudeWatchEnabled)
                Toggle("  · when one finishes", isOn: $settings.data.claudeNotifyDone).disabled(!settings.data.claudeWatchEnabled)
                Toggle("  · when one is waiting / asking", isOn: $settings.data.claudeNotifyWaiting).disabled(!settings.data.claudeWatchEnabled)
                Stepper("  · nag again after \(settings.data.claudeNagMinutes) min waiting", value: $settings.data.claudeNagMinutes, in: 1...60).disabled(!settings.data.claudeWatchEnabled)
                Toggle("  · also post macOS notification banners", isOn: $settings.data.claudeSystemNotifications).disabled(!settings.data.claudeWatchEnabled)
                Text("Ask Claude from Morgan: say “ask claude …” or “claude, …”. Runs `claude -p` in the folder Morgan last saw a session in.").font(.caption).foregroundStyle(.secondary)
                TextField("claude command (blank = find it: ~/.local/bin, Homebrew, PATH)", text: $settings.data.claudeCLIPath)
                TextField("Project folder Claude answers from (blank = last seen)", text: $settings.data.claudeAskFolder)
                Toggle("Continue that folder's latest conversation (Claude keeps its context)", isOn: $settings.data.claudeAskContinue)
                TextField("Tools Claude may use while answering", text: $settings.data.claudeAskTools)
                Text("Run scripts/install-claude-hooks.sh once to wire Claude's hooks. Say “claude sessions” for the dashboard. Morgan tells you what a session is asking and jumps you to its terminal.").font(.caption).foregroundStyle(.secondary)
            }
            Section("Day map") {
                Toggle("Watch what I do in my daily apps and build a day map", isOn: $settings.data.goldfishEnabled)
                HStack {
                    Text("A sample every")
                    TextField("", value: $settings.data.goldfishIntervalSeconds, format: .number).frame(width: 50)
                    Text("seconds while active")
                }.disabled(!settings.data.goldfishEnabled)
                TextField("Apps to watch (comma separated; matched by name)", text: $settings.data.goldfishApps).disabled(!settings.data.goldfishEnabled)
                Toggle("Let the models summarise each activity (everyday model) and thread the day into goals (deep model)", isOn: $settings.data.goldfishLLM).disabled(!settings.data.goldfishEnabled)
                Toggle("Spin up in light yellow, beam for a second and say “Work log noted.” on every sample", isOn: $settings.data.goldfishAnnounce).disabled(!settings.data.goldfishEnabled)
                Toggle("Save what I type, anywhere (Slack, Claude, browser address bar and search boxes, any text field), with what is around it", isOn: $settings.data.goldfishInputs).disabled(!settings.data.goldfishEnabled)
                Toggle("Save what I copy (clipboard text, with the app it came from; never anything that looks like a key or password)", isOn: $settings.data.goldfishClipboard).disabled(!settings.data.goldfishEnabled)
                HStack {
                    Button("Grant Accessibility…") { TypingWatcher.requestTrust() }
                    Text(TypingWatcher.trusted ? "Accessibility: granted" : "Accessibility: not granted (needed to read text fields)").font(.caption).foregroundStyle(.secondary)
                }
                HStack {
                    Button("Open the day map") { (NSApp.delegate as? AppDelegate)?.openDayMap() }
                    Button("Grant Screen Recording…") { CGRequestScreenCaptureAccess() }
                    Text(ScreenContext.hasCapturePermission() ? "Screen Recording: granted" : "Screen Recording: not granted (titles and text stay empty)").font(.caption).foregroundStyle(.secondary)
                }
                Text("Stored: app, window title, a one-line summary, tags, keywords and an embedding per activity; the people and things seen; what you typed with its field, window and page. Never the raw screen text, never password or code fields, and emails, phone numbers and ids are scrubbed. Say “what did I do today”.").font(.caption).foregroundStyle(.secondary)
            }
            Section("Screen awareness") {
                Toggle("Know which app and window is in front (context for chat)", isOn: $settings.data.screenAwareEnabled)
                Toggle("Read the text on screen when scanning (needs Screen Recording)", isOn: $settings.data.screenOCR).disabled(!settings.data.screenAwareEnabled)
                Toggle("Offer an insight after staying on one screen", isOn: $settings.data.screenChatter).disabled(!settings.data.screenAwareEnabled)
                HStack {
                    Text("After")
                    TextField("", value: $settings.data.screenDwellSeconds, format: .number).frame(width: 50)
                    Text("seconds · at most every")
                    TextField("", value: $settings.data.screenInsightMinutes, format: .number).frame(width: 50)
                    Text("minutes")
                }.disabled(!settings.data.screenChatter)
                TextField("Never read these apps or windows (comma separated)", text: $settings.data.screenBlockedApps)
                Text("Before anything leaves the screen, emails, phone / card / ID numbers, keys, links and @handles are masked and lines mentioning passwords, tokens or account numbers are dropped. Sign-in, banking, payment and private-browsing windows are skipped entirely. Nothing read is stored.")
                    .font(.caption).foregroundStyle(.secondary)
                HStack {
                    Text(ScreenContext.hasCapturePermission() ? "Screen Recording: allowed" : "Screen Recording: not allowed yet (app and window names only)").font(.caption)
                    Spacer()
                    Button("Open Privacy settings") {
                        ScreenContext.requestCapturePermission()
                        if let u = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") { NSWorkspace.shared.open(u) }
                    }
                }
            }
            Section("Window") {
                Toggle("Stay visible over fullscreen apps", isOn: $settings.data.overFullscreen)
                Toggle("Launch at login", isOn: Binding(
                    get: { settings.data.launchAtLogin },
                    set: { on in
                        settings.data.launchAtLogin = on
                        do { if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }; loginError = "" }
                        catch { loginError = "Needs the app in /Applications (run scripts/install.sh). \(error.localizedDescription)" }
                    }))
                if !loginError.isEmpty { Text(loginError).font(.caption).foregroundStyle(.red) }
                Button("Bring pet back to bottom-right corner") { (NSApp.delegate as? AppDelegate)?.pet.resetPosition() }
            }
        }
        .formStyle(.grouped)
    }

    @ObservedObject private var hotkeys = HotKeyManager.shared

    private func shortcutRow(_ title: String, _ binding: Binding<String>) -> some View {
        HStack {
            Text(title).frame(width: 90, alignment: .leading)
            TextField("", text: binding).frame(width: 150)
            Text(HotKeyManager.pretty(binding.wrappedValue)).font(.system(.body, design: .rounded)).foregroundStyle(.secondary)
            Spacer()
            if let err = hotkeys.status[binding.wrappedValue], !err.isEmpty {
                Text(err).font(.caption).foregroundStyle(.red)
            } else if settings.data.hotkeysEnabled, hotkeys.status[binding.wrappedValue] != nil {
                Image(systemName: "checkmark.circle").foregroundStyle(.green)
            }
        }.disabled(!settings.data.hotkeysEnabled)
    }

    private func hourLabel(_ h: Int) -> String {
        let f = DateFormatter(); f.dateFormat = "h a"
        return f.string(from: Calendar.current.date(bySettingHour: h, minute: 0, second: 0, of: Date()) ?? Date())
    }
}

// MARK: - Character

private struct CharacterTab: View {
    @ObservedObject var settings: Settings

    var body: some View {
        Form {
            Section("Colours") {
                ColorPicker("Dots", selection: colorBinding(\.primaryColor, "p"), supportsOpacity: false)
                ColorPicker("Links & far side", selection: colorBinding(\.secondaryColor, "s"), supportsOpacity: false)
                ColorPicker("Core & near dots", selection: colorBinding(\.accentColor, "a"), supportsOpacity: false)
                Toggle("Colour follows its mood (blue at rest; mint, gold, violet, amber, rose… as it feels)", isOn: $settings.data.holoMoodColours)
                Toggle("Full-screen light (water & stretch nags, Claude's drawings, the trip to the notch)", isOn: $settings.data.fullScreenEffects)
                HStack {
                    Button("Reset colours") { settings.data.primaryColor = nil; settings.data.secondaryColor = nil; settings.data.accentColor = nil }
                    Spacer()
                    HologramPreview(palette: settings.character.colors(primary: settings.data.primaryColor, secondary: settings.data.secondaryColor, accent: settings.data.accentColor), size: CGSize(width: 90, height: 100))
                }
            }
            Section("Size & look") {
                HStack {
                    Text("Small")
                    Slider(value: $settings.data.scale, in: 2...8, step: 0.5)
                    Text("Large")
                }
            }
            Section("Personality (used by the LLM brain)") {
                TextEditor(text: $settings.data.customPersonality)
                    .font(.body)
                    .frame(height: 60)
                    .overlay(alignment: .topLeading) {
                        if settings.data.customPersonality.isEmpty {
                            Text(settings.character.personality).foregroundStyle(.tertiary).padding(6).allowsHitTesting(false)
                        }
                    }
                Text("Leave empty to use the character's default.").font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    private func colorBinding(_ key: WritableKeyPath<SettingsData, String?>, _ paletteKey: Character) -> Binding<Color> {
        Binding<Color>(
            get: {
                let hex = settings.data[keyPath: key] ?? settings.character.palette[paletteKey] ?? PetCharacter.fallbackPalette[paletteKey]!
                return Color(hex: hex) ?? .gray
            },
            set: { c in settings.data[keyPath: key] = NSColor(c).hexString }
        )
    }
}

// MARK: - Reminders

private struct RemindersTab: View {
    @ObservedObject var settings: Settings
    @ObservedObject var memory: MemoryStore

    var body: some View {
        Form {
            Section("Health nags (every N minutes)") {
                row("💧 Drink water", $settings.data.waterEnabled, $settings.data.waterMinutes)
                row("🧘 Stretch", $settings.data.stretchEnabled, $settings.data.stretchMinutes)
                row("👀 Eye break (20-20-20)", $settings.data.eyesEnabled, $settings.data.eyesMinutes)
                row("🪑 Posture check", $settings.data.postureEnabled, $settings.data.postureMinutes)
                row("🚶 Stand up & walk", $settings.data.standupEnabled, $settings.data.standupMinutes)
                Text("Say \"drank water\" to the pet to reset the water timer early.").font(.caption).foregroundStyle(.secondary)
            }
            Section("Your reminders (\(memory.data.reminders.count))") {
                if memory.data.reminders.isEmpty {
                    Text("None. Tell the pet: \"remind me to call mom in 30 minutes\" or \"remind me to stand up at 3pm\".").foregroundStyle(.secondary)
                }
                ForEach(memory.data.reminders) { r in
                    HStack {
                        VStack(alignment: .leading) {
                            Text(r.text)
                            Text(r.fireAt, style: .relative).font(.caption).foregroundStyle(.secondary) + Text(" · " + r.fireAt.formatted(date: .abbreviated, time: .shortened)).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button(role: .destructive) { memory.removeReminder(id: r.id) } label: { Image(systemName: "trash") }.buttonStyle(.borderless)
                    }
                }
            }
        }
        .formStyle(.grouped)
    }

    private func row(_ title: String, _ on: Binding<Bool>, _ minutes: Binding<Int>) -> some View {
        HStack {
            Toggle(title, isOn: on)
            Spacer()
            TextField("", value: minutes, format: .number).frame(width: 50).multilineTextAlignment(.trailing).disabled(!on.wrappedValue)
            Text("min").foregroundStyle(.secondary)
        }
    }
}

// MARK: - Sounds

private struct SoundsTab: View {
    @ObservedObject var settings: Settings

    var body: some View {
        Form {
            Section("Sound effects") {
                Toggle("Enable sounds", isOn: $settings.data.soundsEnabled)
                soundPicker("Chatter sound", $settings.data.chatterSound)
                soundPicker("Reminder sound", $settings.data.reminderSound)
                HStack {
                    Text("Volume")
                    Slider(value: $settings.data.soundVolume, in: 0...1)
                }
            }
            Section("Trick sounds (synthesised: plasma blast, thrusters, shield clang, web thwip, claws…)") {
                Toggle("Play trick sounds", isOn: $settings.data.trickSounds)
                HStack {
                    Text("Trick volume")
                    Slider(value: $settings.data.trickGain, in: 0...1)
                    Text("\(Int(settings.data.trickGain * 100))%").frame(width: 40)
                }.disabled(!settings.data.trickSounds)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6), spacing: 6) {
                    ForEach(SFX.names, id: \.self) { n in
                        Button(n) { SFX.shared.play(n, volume: settings.data.trickGain) }.font(.caption)
                    }
                }
            }
        }
        .formStyle(.grouped)
    }

    private func soundPicker(_ title: String, _ sel: Binding<String>) -> some View {
        HStack {
            Picker(title, selection: sel) {
                Text("None").tag("None")
                ForEach(SoundPlayer.systemSounds, id: \.self) { Text($0).tag($0) }
            }
            Button { SoundPlayer.shared.play(sel.wrappedValue, volume: settings.data.soundVolume) } label: { Image(systemName: "play.fill") }
                .buttonStyle(.borderless)
        }
    }
}

// MARK: - Brain (LLM)

private struct BrainTab: View {
    @ObservedObject var settings: Settings
    unowned let brain: Brain
    @State private var testResult = ""
    @State private var testing = false

    private struct Quick: Identifiable { let id: String; let provider: String; let url: String; let model: String; let note: String }
    private let quicks: [Quick] = [
        Quick(id: "Ollama", provider: "openai", url: "http://localhost:11434/v1", model: "llama3.2", note: "Free, local. brew install ollama && ollama run llama3.2"),
        Quick(id: "LM Studio", provider: "openai", url: "http://localhost:1234/v1", model: "local-model", note: "Free, local GUI."),
        Quick(id: "Groq", provider: "openai", url: "https://api.groq.com/openai/v1", model: "llama-3.1-8b-instant", note: "Free tier, very fast. Key from console.groq.com"),
        Quick(id: "OpenRouter", provider: "openai", url: "https://openrouter.ai/api/v1", model: "meta-llama/llama-3.2-3b-instruct:free", note: "Many free ':free' models."),
        Quick(id: "Gemini", provider: "gemini", url: "https://generativelanguage.googleapis.com/v1beta", model: "gemini-3.8-flash", note: "Gemini 3.8 Flash, native API. Key from aistudio.google.com → paste below."),
        Quick(id: "Anthropic", provider: "anthropic", url: "https://api.anthropic.com", model: "claude-sonnet-5", note: "Claude Sonnet 5 for everyday replies; Opus 5.5 as the deep model for the day map's reasoning. Key from console.anthropic.com → paste below."),
    ]

    var body: some View {
        Form {
            Section("Provider") {
                Picker("Mode", selection: $settings.data.llmProvider) {
                    Text("Off (presets only)").tag("off")
                    Text("Google Gemini (native API)").tag("gemini")
                    Text("OpenAI-compatible (Ollama, Groq, OpenRouter, LM Studio…)").tag("openai")
                    Text("Anthropic (Claude)").tag("anthropic")
                }
                .pickerStyle(.radioGroup)
            }
            Section("Quick setup") {
                HStack {
                    ForEach(quicks) { q in
                        Button(q.id) {
                            settings.data.llmProvider = q.provider
                            settings.data.llmBaseURL = q.url
                            settings.data.llmModel = q.model
                            settings.data.llmDeepModel = q.provider == "anthropic" ? "claude-opus-5-5" : ""
                            testResult = q.note
                        }
                    }
                }
            }
            Section("Connection") {
                TextField("Base URL", text: $settings.data.llmBaseURL)
                SecureField("API key (kept in settings.json, readable only by you; blank for Ollama)", text: $settings.data.llmAPIKey)
                HStack {
                    TextField("Model", text: $settings.data.llmModel)
                    Menu("Pick…") {
                        Section("Gemini") {
                            ForEach(["gemini-3.8-flash", "gemini-3.7-flash", "gemini-3.5-flash", "gemini-3.5-flash-lite", "gemini-2.5-flash", "gemini-3.1-pro-preview"], id: \.self) { m in
                                Button(m) { settings.data.llmModel = m }
                            }
                        }
                        Section("Anthropic") {
                            ForEach(["claude-sonnet-5", "claude-opus-5-5", "claude-haiku-4-5-20251001"], id: \.self) { m in Button(m) { settings.data.llmModel = m } }
                        }
                        Section("Groq / OpenRouter / Ollama") {
                            ForEach(["llama-3.1-8b-instant", "meta-llama/llama-3.2-3b-instruct:free", "llama3.2"], id: \.self) { m in Button(m) { settings.data.llmModel = m } }
                        }
                    }.frame(width: 90)
                }
                TextField("Deep model for the day map's intentions and workflows (blank = same model)", text: $settings.data.llmDeepModel)
                HStack {
                    Text("Max tokens")
                    TextField("", value: $settings.data.llmMaxTokens, format: .number).frame(width: 70)
                    Spacer()
                    Text("Temperature")
                    Slider(value: $settings.data.llmTemperature, in: 0...1.5).frame(width: 120)
                    Text(String(format: "%.1f", settings.data.llmTemperature)).frame(width: 28)
                }
                HStack {
                    Text("Remember last")
                    TextField("", value: $settings.data.llmHistoryTurns, format: .number).frame(width: 50)
                    Text("exchanges as chat context")
                }
                HStack {
                    Button(testing ? "Testing…" : "Test connection") {
                        testing = true
                        Task { testResult = await brain.testLLM(); testing = false }
                    }.disabled(testing || settings.data.llmProvider == "off")
                    Text(testResult).font(.caption).foregroundStyle(.secondary).lineLimit(3)
                }
            }
            Section("About you (sent to the model so it knows you)") {
                TextEditor(text: $settings.data.aboutYou).frame(height: 70).font(.body)
                Text("e.g. \"I'm a frontend engineer, I like chai, I'm learning Swift.\"").font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - Memory

private struct MemoryTab: View {
    @ObservedObject var settings: Settings
    @ObservedObject var memory: MemoryStore
    @State private var newFact = ""

    var body: some View {
        Form {
            Section("Things \(settings.petName) remembers (\(memory.data.facts.count))") {
                HStack {
                    TextField("Add a fact…", text: $newFact).onSubmit(add)
                    Button("Add", action: add).disabled(newFact.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                if memory.data.facts.isEmpty { Text("Nothing yet. Tell the pet: \"remember I like chai\".").foregroundStyle(.secondary) }
                ForEach(memory.data.facts.reversed()) { f in
                    HStack {
                        VStack(alignment: .leading) {
                            Text(f.text)
                            Text(f.createdAt.formatted(date: .abbreviated, time: .shortened)).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button(role: .destructive) { memory.forget(id: f.id) } label: { Image(systemName: "trash") }.buttonStyle(.borderless)
                    }
                }
            }
            Section("Chat history & stats") {
                HStack {
                    Text("\(memory.data.history.count / 2) exchanges kept for LLM context")
                    Spacer()
                    Button("Clear chat history") { memory.clearHistory() }
                }
                let s = memory.data.stats
                Text("Inputs: \(s["inputs"] ?? 0) · Facts saved: \(s["facts"] ?? 0) · Reminders set: \(s["reminders"] ?? 0) · Water nags: \(s["waterReminders"] ?? 0) · Since \(memory.data.firstLaunch.formatted(date: .abbreviated, time: .omitted))")
                    .font(.caption).foregroundStyle(.secondary)
                Button("Forget everything", role: .destructive) { memory.forgetAll() }
                Text("Stored at \(MemoryStore.file.path)").font(.caption2).foregroundStyle(.tertiary).textSelection(.enabled)
            }
        }
        .formStyle(.grouped)
    }

    private func add() {
        let t = newFact.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty else { return }
        memory.remember(t)
        newFact = ""
    }
}

// MARK: - Presets

private struct PresetsTab: View {
    @ObservedObject var settings: Settings
    @ObservedObject var presets: Presets
    unowned let brain: Brain
    @State private var status = ""

    var body: some View {
        Form {
            Section("Message presets") {
                Text("\(presets.totalLines) lines across \(presets.categoryNames.count) categories. Defaults are built in; load your own JSON to add or override lines.")
                    .foregroundStyle(.secondary)
                HStack {
                    Button("Export defaults as JSON…") {
                        let p = NSSavePanel()
                        p.nameFieldStringValue = "morgan-presets.json"
                        if p.runModal() == .OK, let url = p.url {
                            do { try presets.exportDefaults(to: url); status = "Exported to \(url.path)" } catch { status = error.localizedDescription }
                        }
                    }
                    Button("Load presets file…") {
                        let p = NSOpenPanel()
                        p.allowedContentTypes = [.json]
                        p.allowsMultipleSelection = false
                        if p.runModal() == .OK, let url = p.url {
                            settings.data.presetsPath = url.path
                            presets.load(userPath: url.path)
                            status = presets.loadError ?? "Loaded \(url.lastPathComponent)"
                        }
                    }
                    Button("Reload") { presets.load(userPath: settings.data.presetsPath); status = presets.loadError ?? "Reloaded" }
                    Button("Use defaults only") { settings.data.presetsPath = nil; presets.load(userPath: nil); status = "Defaults only" }
                }
                if let path = settings.data.presetsPath { Text("Custom file: \(path)").font(.caption).textSelection(.enabled) }
                if !status.isEmpty { Text(status).font(.caption).foregroundStyle(presets.loadError == nil ? Color.secondary : Color.red) }
            }
            Section("Format") {
                Text("""
                {
                  "categories": { "idle": ["Line with {user} and {pet}", "..."], "water": ["..."] },
                  "personas":   { "wade": { "greeting": ["Character-specific line"] } }
                }
                Templates: {user} {pet} {time} {date} {fact} {text} {n}
                Categories: \(presets.categoryNames.joined(separator: ", "))
                """)
                .font(.system(.caption, design: .monospaced))
                .textSelection(.enabled)
            }
            Section("Try it") {
                HStack {
                    ForEach(["greeting", "idle", "water", "joke", "callback"], id: \.self) { cat in
                        Button(cat) { brain.say(brain.line(cat, vars: ["fact": "you like chai"]) ?? "(empty)") }
                    }
                }
            }
        }
        .formStyle(.grouped)
    }
}


// MARK: - Fun (tricks + news)

private struct FunTab: View {
    @ObservedObject var settings: Settings
    @ObservedObject var memory: MemoryStore
    unowned let brain: Brain
    @State private var newsStatus = ""
    @State private var fetching = false

    var body: some View {
        Form {
            Section("Tricks") {
                Toggle("Do random tricks", isOn: $settings.data.tricksEnabled)
                HStack {
                    Text("Every")
                    TextField("", value: $settings.data.trickMinMinutes, format: .number).frame(width: 50)
                    Text("to")
                    TextField("", value: $settings.data.trickMaxMinutes, format: .number).frame(width: 50)
                    Text("minutes")
                }.disabled(!settings.data.tricksEnabled)
                Toggle("Trick sound effects", isOn: $settings.data.trickSounds)
                HStack {
                    Text("Trick volume")
                    Slider(value: $settings.data.trickGain, in: 0...1)
                    Text("\(Int(settings.data.trickGain * 100))%").frame(width: 40)
                    Button("Test") { SFX.shared.play("blast", volume: settings.data.trickGain) }
                }.disabled(!settings.data.trickSounds)
                Group {
                    Text("Set pieces").font(.caption).foregroundStyle(.secondary)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 6) {
                        ForEach(HoloTricks.all) { t in Button(t.name) { brain.playTrick(id: t.id) }.font(.caption) }
                    }
                    Text("Movie lines (also: say “quote”)").font(.caption).foregroundStyle(.secondary)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 6) {
                        ForEach(HoloQuotes.all) { t in Button(t.name) { brain.playTrick(id: t.id) }.font(.caption) }
                    }
                    Text("Reactions (what it does while it speaks)").font(.caption).foregroundStyle(.secondary)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 6) {
                        ForEach(HoloActions.demo) { t in Button(t.name) { brain.playTrick(id: t.id) }.font(.caption) }
                    }
                }
                Text("Double-click the pet for a random trick. Say \"do a trick\", \"shield\", \"web\", \"blast\", \"smash\", \"dance\"…").font(.caption).foregroundStyle(.secondary)
            }
            Section("Tips") {
                Toggle("Occasionally mention shortcuts and commands", isOn: $settings.data.tipsEnabled)
                Text("e.g. \"Tip: press ⌃⌥SPACE anywhere to talk to me.\" Uses your current shortcut bindings.").font(.caption).foregroundStyle(.secondary)
            }
            Section("Movie lines") {
                Toggle("Idle chatter is mostly famous film lines (off = generic small talk)", isOn: $settings.data.quotesEnabled)
                HStack {
                    Text("About every")
                    TextField("", value: $settings.data.quoteMinutes, format: .number).frame(width: 50)
                    Text("minutes")
                    Spacer()
                    Button("Say one now") { brain.sayQuote() }
                }.disabled(!settings.data.quotesEnabled)
                Text("58 movie lines, acted out in light (presets → personas → morgan, plus HoloQuotes.swift)").font(.caption).foregroundStyle(.secondary)
            }
            Section("Tech news") {
                Toggle("Occasionally tell me tech / AI news", isOn: $settings.data.newsEnabled)
                HStack {
                    Text("About every")
                    TextField("", value: $settings.data.newsMinutes, format: .number).frame(width: 50)
                    Text("minutes · refresh sources every")
                    TextField("", value: $settings.data.newsRefreshMinutes, format: .number).frame(width: 50)
                    Text("min")
                }.disabled(!settings.data.newsEnabled)
                Toggle("Hacker News front page", isOn: $settings.data.newsHN)
                Toggle("Reddit", isOn: $settings.data.newsReddit)
                TextField("Subreddits (comma separated)", text: $settings.data.newsSubreddits).disabled(!settings.data.newsReddit)
                VStack(alignment: .leading, spacing: 2) {
                    Text("RSS / Atom feeds (one per line)")
                    TextEditor(text: $settings.data.newsRSS).font(.system(.caption, design: .monospaced)).frame(height: 64)
                }
                TextField("Prefer headlines containing (comma separated)", text: $settings.data.newsKeywords)
                Toggle("Let the LLM brain add an in-character comment (uses a small API call per headline)", isOn: $settings.data.newsLLMSpin)
                    .disabled(settings.data.llmProvider == "off")
                HStack {
                    Button(fetching ? "Fetching…" : "Fetch now") {
                        fetching = true
                        Task {
                            let errs = await brain.refreshNews()
                            newsStatus = "\(memory.data.newsCache.count) headlines cached, \(memory.unseenNews.count) unread" + (errs.isEmpty ? "" : " · errors: " + errs.joined(separator: "; "))
                            fetching = false
                        }
                    }.disabled(fetching)
                    Button("Open news panel") { brain.openNewsPanel() }
                    Button("Mark all read") { for n in memory.unseenNews { memory.markNewsSeen(n.id) } }
                }
                if let last = memory.data.lastNewsFetch {
                    Text("Last fetch \(last.formatted(date: .abbreviated, time: .shortened)) · \(memory.data.newsCache.count) cached · \(memory.unseenNews.count) unread").font(.caption).foregroundStyle(.secondary)
                }
                if !newsStatus.isEmpty { Text(newsStatus).font(.caption).foregroundStyle(.secondary) }
            }
        }
        .formStyle(.grouped)
    }
}
