import Foundation
import Combine

struct SettingsData: Codable {
    // Identity
    var petName = "Morgan"
    var userName = ""                 // empty -> character's default ("Boss", "Bub", ...)
    var characterID = "morgan"
    /// Heroes kept in the code but off the menus, the cycle and "switch to" (edit here in settings.json to bring one back).
    var fullScreenEffects = true      // MORGAN may take the whole screen (water/stretch nags, drawings, the trip home)
    var customPersonality = ""        // empty -> character default
    var aboutYou = ""                 // free text bio for the LLM
    var primaryColor: String? = nil   // hex overrides (nil = character default)
    var secondaryColor: String? = nil
    var accentColor: String? = nil
    var scale: Double = 4             // coarse pixel size in points (sprite = 20×scale wide)

    // Behaviour
    var greetOnLaunch = true
    var idleChatterEnabled = true
    var idleChatterMinMinutes = 15
    var idleChatterMaxMinutes = 45
    var quietHoursEnabled = false
    var quietStartHour = 22
    var quietEndHour = 8
    var bubbleSeconds: Double = 8
    var bubbleOpacity: Double = 0.78   // translucency of the speech bubble and news panel (0.4 … 1.0)
    var overFullscreen = true
    var sleepAfterMinutes = 5
    var reactToDrag = true

    // Interval reminders (minutes)
    var waterEnabled = true
    var waterMinutes = 45
    var stretchEnabled = false
    var stretchMinutes = 60
    var eyesEnabled = false
    var eyesMinutes = 20
    var postureEnabled = false
    var postureMinutes = 30
    var standupEnabled = false
    var standupMinutes = 90

    // Sounds
    var soundsEnabled = true
    var chatterSound = "Pop"
    var reminderSound = "Glass"
    var soundVolume: Double = 0.6


    // LLM
    var llmProvider = "off"           // off | openai | anthropic
    var llmAPIKey = ""                // kept here (settings.json is readable only by you), not in the Keychain: no prompts after rebuilds
    var llmKeyMigrated = false
    var llmBaseURL = "http://localhost:11434/v1"
    var llmModel = "llama3.2"
    var llmDeepModel = ""             // the heavier model for day-level reasoning (blank = same as llmModel)
    var llmAdminKey = ""              // optional Anthropic Admin API key (sk-ant-admin…) for the account's own usage and cost report
    var llmPriceTable = "claude-opus-5-5=5/25, claude-sonnet-5=3/15, claude-haiku-4-5=1/5, claude-fable-5-1=5/25, gemini-3.8-flash=0.3/2.5, gemini=0.1/0.4"   // USD per million tokens, in/out; estimates you can edit
    var llmMaxTokens = 800
    var llmTemperature: Double = 0.8
    var llmHistoryTurns = 8

    // Tricks
    var tricksEnabled = true
    var trickMinMinutes = 6
    var trickMaxMinutes = 20
    var trickSounds = true
    var trickGain: Double = 0.25   // perceptual slider; actual gain = value²
    var trickSlow: Double = 1.7    // >1 = trick animations play slower (time-stretch)

    // Global shortcuts (Carbon hotkeys). Format: ctrl+alt+space
    var hotkeysEnabled = true
    var hotkeyChat = "ctrl+alt+space"
    var hotkeyTrick = "ctrl+alt+t"
    var hotkeyHome = "ctrl+alt+g"     // go home / come back
    var hotkeyFocus = "ctrl+alt+f"    // start / stop a focus block
    var hotkeyClipboard = "ctrl+alt+c" // run the clipboard through the brain

    // Focus timer
    var focusMinutes = 25
    var breakMinutes = 5
    var focusInMenuBar = true         // countdown next to the menu bar icon

    // Notes / to-dos / morning brief
    var briefEnabled = true           // one morning brief per calendar day

    // Dev buddy
    var devBuddyEnabled = false
    var gitWatchEnabled = false
    var watchedRepos: [String] = []
    var gitCheckMinutes = 20          // how often to scan the repos
    var gitIdleMinutes = 120          // uncommitted-and-idle nudge threshold
    var prRadarEnabled = false
    var prPollMinutes = 15
    var logWatchEnabled = false
    var logWatchPath = ""

    // Claude Code session watcher (hooks call `Morgan --claude`)
    var claudeWatchEnabled = false
    var claudeNotifyWaiting = true    // Claude is asking / needs input
    var claudeNotifyDone = true       // a session finished a turn
    var claudeNagMinutes = 5          // escalate if a session waits on you this long
    var claudeSystemNotifications = false   // macOS notification banners for Claude sessions (the bubble is enough)
    var claudeCLIPath = ""            // Morgan asks Claude through this `claude` binary (blank = find it)
    var claudeAskFolder = ""          // the project Claude answers from (blank = where Morgan last saw a session)
    var claudeAskContinue = true      // continue that folder's latest conversation, so Claude has context
    var claudeAskTools = "Read,Grep,Glob"   // what Claude may do while answering (read-only by default)

    // Screen awareness (Morgan reads the screen it's sitting on)
    var screenAwareEnabled = true     // keep a light read of the front app/window for context
    var screenOCR = true              // when scanning, also OCR the region behind the pet (needs Screen Recording)
    var screenChatter = true          // after a while on one screen, one insight about it
    // Day map: what you are doing, every 30 s, organised into topics
    var goldfishEnabled = true        // watch the daily apps and build the day map
    var goldfishIntervalSeconds = 30
    var goldfishApps = "Slack, Google Chrome, Chrome, Arc, Safari, Warp, Terminal, iTerm, Ghostty, Cursor, Code, Visual Studio Code, Xcode, Zed, IntelliJ, Notion, Figma, Linear"
    var goldfishLLM = true            // one-line summaries and tags from the LLM (spans of 90 s or more)
    var goldfishAskedPermission = false
    var goldfishAnnounce = true       // a short fast spin with a touch of red on every sample
    var goldfishInputs = true         // save what you type (focused text fields, via Accessibility), with its surroundings
    var goldfishPromises = true       // reminders from messages you send ("I'll share the PR by 3", "let's sync at 4")
    var retentionSamplesDays = 30     // raw samples expire after this many days (0 = never)
    var retentionInputsDays = 90      // typed and copied text expires after this many days (0 = never)
    var retentionArchiveDays = 365    // activities older than this are archived to files and leave the database (0 = never)
    var lastMaintenance = ""          // yyyy-MM-dd HH:mm of the last nightly pass
    var goldfishAskedAccessibility = false
    var goldfishClipboard = true      // save what you copy, with the app it came from
    var holoMoodColours = true        // MORGAN's light shifts colour with its mood (blue at rest)
    var screenDwellSeconds = 30       // how long the same window must stay in front first
    var screenInsightMinutes = 10     // at most one insight this often
    var screenBlockedApps = "1Password, Bitwarden, Keychain, Passwords, Messages, WhatsApp, Telegram, Signal, Mail, Outlook, Slack, Discord, Bank, Wallet, PayPal"
    var atHome = false                // pet is parked in the notch (hidden) until brought back
    var fullScreenScale = 0.65        // the drink-water / stretch light show takes this much of the screen

    var tipsEnabled = true            // occasional shortcut / command tips

    // Movie quotes
    var quotesEnabled = true
    var quoteMinutes = 40

    // News
    var newsEnabled = true
    var newsMinutes = 90
    var newsRefreshMinutes = 60
    var newsHN = true
    var newsReddit = true
    var newsSubreddits = "artificial, technology, MachineLearning, LocalLLaMA, gadgets, programming"
    var newsRSS = "https://www.theverge.com/rss/index.xml\nhttps://feeds.arstechnica.com/arstechnica/technology-lab\nhttps://techcrunch.com/category/artificial-intelligence/feed/\nhttps://www.technologyreview.com/topic/artificial-intelligence/feed"
    var newsKeywords = "AI, LLM, OpenAI, Anthropic, Claude, GPT, Gemini, Apple, Google, Nvidia, robot, open source, chip, Swift"
    var newsLLMSpin = true

    // Misc
    var presetsPath: String? = nil
    var windowX: Double? = nil
    var windowY: Double? = nil
    var launchAtLogin = false
}

final class Settings: ObservableObject {
    static let shared = Settings()

    static let dir: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("Morgan", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()
    static let file = dir.appendingPathComponent("settings.json")

    @Published var data: SettingsData {
        didSet { save() }
    }

    private init() {
        data = Settings.load()
        if !data.llmKeyMigrated {                                                    // one last Keychain read, then never again
            if data.llmAPIKey.isEmpty, let k = Keychain.get("llm_api_key"), !k.isEmpty { data.llmAPIKey = k }
            data.llmKeyMigrated = true
            save()                                                                       // property observers don't run in init
        }

    }

    /// Tolerant load: merges saved keys over defaults so new fields never break old files.
    private static func load() -> SettingsData {
        let defaults = SettingsData()
        guard let raw = try? Data(contentsOf: file),
              let saved = try? JSONSerialization.jsonObject(with: raw) as? [String: Any],
              let defData = try? JSONEncoder().encode(defaults),
              var merged = try? JSONSerialization.jsonObject(with: defData) as? [String: Any]
        else { return defaults }
        for (k, v) in saved { merged[k] = v }
        guard let m = try? JSONSerialization.data(withJSONObject: merged),
              var s = try? JSONDecoder().decode(SettingsData.self, from: m) else { return defaults }
        if s.characterID == "mist" { s.characterID = "morgan" }                                  // 2026-09-25: MIST became MORGAN
        return s
    }

    private func save() {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let d = try? enc.encode(data) {
            try? d.write(to: Settings.file, options: .atomic)
            try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: Settings.file.path)   // it holds the API key
        }
    }

    var character: PetCharacter { Characters.morgan }
    var goldfishAppList: [String] { data.goldfishApps.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty } }
    var userName: String { data.userName.isEmpty ? character.callsYou : data.userName }
    var petName: String { data.petName.isEmpty ? "Morgan" : data.petName }

    var newsKeywordList: [String] {
        data.newsKeywords.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces).lowercased() }.filter { !$0.isEmpty }
    }
    var newsRSSList: [String] {
        data.newsRSS.split(whereSeparator: { $0 == "\n" || $0 == "," }).map { $0.trimmingCharacters(in: .whitespaces) }.filter { $0.hasPrefix("http") }
    }

    var screenBlockedList: [String] {
        data.screenBlockedApps.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces).lowercased() }.filter { !$0.isEmpty }
    }

    var isQuietHours: Bool {
        guard data.quietHoursEnabled else { return false }
        let h = Calendar.current.component(.hour, from: Date())
        let s = data.quietStartHour, e = data.quietEndHour
        if s == e { return false }
        return s < e ? (h >= s && h < e) : (h >= s || h < e)
    }
}
