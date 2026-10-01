import Foundation

enum Command {
    case remember(String)
    case forget(String)
    case forgetAll
    case listMemories
    case remind(text: String, at: Date, recur: String?)
    case remindBad
    case listReminders
    case cancelReminder(String)
    case callMe(String)
    case renamePet(String)
    case time
    case date
    case greeting
    case joke
    case help
    case waterDone
    case snooze(minutes: Int)
    case wave
    case goodbye
    case thanks
    case openSettings
    case trick(String?)
    case quote
    case news(String?)
    case openLink
    case history(String?)
    case goHome
    case comeBack
    case note(String)
    case addTodo(String)
    case listTodos
    case completeTodo(String)
    case watchRepo(String)
    case unwatchRepo(String)
    case checkRepos
    case pullRequests
    case watchLog(String?)
    case stopLog
    case watchClaude(Bool)
    case claudeSessions
    case scanScreen
    case focus(minutes: Int?, label: String?)
    case focusStop
    case focusStatus
    case breakTimer(minutes: Int?)
    case clip(ClipMode)
    case temper(Double?)          // nil = report the mood, >0 heat up, <0 cool down
    case fullScreen(Bool)         // allow / forbid the full-screen light effects
    case askClaude(String)        // Morgan asks Claude Code (headless) and shows the answer
    case dayMap(String)           // "today" | "yesterday": what Goldfish saw you doing
    case goldfishNow              // take one day-map sample right now
    case freeText(String)
}

enum CommandParser {
    static func parse(_ raw: String, petName: String) -> Command {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        // strip "hey morgan," style prefixes
        let pet = NSRegularExpression.escapedPattern(for: petName.lowercased())
        text = replace(text, "^(?:hey|ok|okay|yo|hi|hello)?\\s*(?:\(pet)|morgan)[,!:]?\\s+", with: "")
        text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = text.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: ".!? "))
        if lower.isEmpty { return .freeText(raw) }

        if let g = match(text, "^(?:please )?remember (?:that )?(.+)$") { return .remember(g[1]) }
        if matches(lower, "^(?:forget|delete|clear) (?:everything|all|it all)$") { return .forgetAll }
        if let g = match(text, "^forget (?:about |that )?(.+)$") { return .forget(g[1]) }
        if matches(lower, "^(?:what do you (?:remember|know)(?: about me)?|what have i told you|list (?:memories|facts)|memories|show memory)$") { return .listMemories }

        // focus timer
        if matches(lower, "^(?:stop|end|cancel|quit|finish|kill) (?:the |my )?(?:focus|focusing|pomodoro|timer|session|break)$|^(?:done focusing|focus off|stop timer|unfocus)$") { return .focusStop }
        if matches(lower, "^(?:focus status|how long(?: is)? left|time left|how much time(?: is)? left|timer|timer status|focus\\?|where am i)$") { return .focusStatus }
        if let g = match(lower, "^(?:take a |start a |start |go on )?break(?: time)?(?: for)?(?: (\\d+)(?: ?min(?:ute)?s?)?)?$") { return .breakTimer(minutes: Int(g[1])) }
        if let g = match(text, "^(?:start |begin |let'?s )?(?:focus|pomodoro|deep work|focus mode|focus session|focus time)(?: for)?(?: (\\d+)(?: ?min(?:ute)?s?)?)?(?: on (.+))?$") {
            return .focus(minutes: Int(g[1]), label: g[2].isEmpty ? nil : g[2])
        }
        if let g = match(text, "^(?:focus|pomodoro) on (.+?)(?: for (\\d+)(?: ?min(?:ute)?s?)?)?$") { return .focus(minutes: Int(g[2]), label: g[1]) }
        // clipboard brain
        if matches(lower, "^(?:explain (?:the )?(?:clipboard|clip|this|that)|explain)$") { return .clip(.explain) }
        if matches(lower, "^(?:summari[sz]e (?:the )?(?:clipboard|clip|this|that)|tl;?dr(?: (?:the )?clipboard)?|summari[sz]e|summary)$") { return .clip(.summarise) }
        if matches(lower, "^(?:fix|proofread|correct|polish) (?:the )?(?:clipboard|clip|this|that|grammar|my text|my english)$|^(?:fix grammar|proofread|fix it)$") { return .clip(.fix) }
        if let g = match(text, "^translate(?: (?:the )?(?:clipboard|clip|this|that))?(?: (?:to|into) (.+))?$") { return .clip(.translate(g[1].isEmpty ? "English" : g[1])) }
        if matches(lower, "^(?:reply to (?:the )?(?:clipboard|clip|this|that)|draft (?:a )?reply|reply|answer this)$") { return .clip(.reply) }
        if matches(lower, "^(?:regex(?: for)?(?: (?:the )?(?:clipboard|clip|this|that))?|make (?:a|me a) regex|regex it)$") { return .clip(.regex) }
        if let g = match(text, "^(?:clip|clipboard|with (?:the )?clipboard|on (?:the )?clipboard)[:,]? (.+)$") { return .clip(.custom(g[1])) }
        // temper
        if matches(lower, "^(?:what did i do(?: today)?|what have i (?:been doing|done)(?: today)?|my day|today'?s work|day map|goldfish|what was i doing|show (?:me )?(?:the |my )?day(?: map)?)$") { return .dayMap("today") }
        if matches(lower, "^(?:what did i do yesterday|yesterday'?s work|day map yesterday)$") { return .dayMap("yesterday") }
        if matches(lower, "^(?:goldfish now|sample now|look now|take a sample)$") { return .goldfishNow }
        if let g = match(text, "^(?i:(?:ask|tell|check with|go ask) claude(?: to)?[:,]?\\s+)(.+)$") { return .askClaude(g[1]) }
        if let g = match(text, "^(?i:(?:hey |ok |yo )?claude[:,]\\s+)(.+)$") { return .askClaude(g[1]) }
        if matches(lower, "^(?:what did claude do(?: today| last| in the last session)?|claude,? what did you do|claude status)$") { return .askClaude("In three short lines, what did you do in your most recent session in this folder, and is anything left unfinished?") }
        if matches(lower, "^(?:(?:enable|allow|turn on) full ?screen|full ?screen (?:on|back)|fullscreen on)$") { return .fullScreen(true) }
        if matches(lower, "^(?:(?:disable|stop|turn off|no) full ?screen|full ?screen off|fullscreen off|stay in your corner)$") { return .fullScreen(false) }
        if matches(lower, "^(?:mood|temper|how are you(?: feeling| doing)?|how do you feel|are you (?:angry|mad|ok|okay|upset))$") { return .temper(nil) }
        if matches(lower, "^(?:get angry|get mad|rage|temper up|be angry|angry mode|heat up|run hot)$") { return .temper(0.6) }
        if matches(lower, "^(?:calm down|chill|relax|cool it|cool down|calm|easy)$") { return .temper(-1) }

        // notes and to-dos
        if let g = match(text, #"^note[:\-]?\s+(.+)$"#) { return .note(g[1]) }
        if let g = match(text, #"^(?:jot|capture)(?: down)?[:\-]?\s+(.+)$"#) { return .note(g[1]) }
        if let g = match(text, #"^(?:todo|to-do|task)[:\-]?\s+(.+)$"#) { return .addTodo(g[1]) }
        if let g = match(text, #"^add (?:a )?(?:todo|to-do|task)(?: to)?[:\-]?\s+(.+)$"#) { return .addTodo(g[1]) }
        if matches(lower, #"^(?:todos|to-dos|tasks|my (?:todos|tasks)|list (?:todos|tasks)|what(?:'s| is) on my list|to-?do list|show (?:todos|tasks))$"#) { return .listTodos }
        if let g = match(text, #"^(?:done|did|finished|completed|complete|check off|tick(?: off)?)[:\-]?\s+(.+)$"#) { return .completeTodo(g[1]) }

        // dev buddy
        if let g = match(text, #"^(?:watch|track) (?:repo|repository|git) (.+)$"#) { return .watchRepo(g[1]) }
        if let g = match(text, #"^(?:unwatch|untrack|stop watching) (?:repo|repository|git) (.+)$"#) { return .unwatchRepo(g[1]) }
        if matches(lower, #"^(?:repos|repositories|check repos|check git|repo status|git status|scan repos)$"#) { return .checkRepos }
        if matches(lower, #"^(?:prs|pull requests|pull-requests|prs\?|reviews|my prs|review queue|any prs)$"#) { return .pullRequests }
        if let g = match(text, #"^(?:watch|tail) (?:the )?log(?: file)?(?: at)? (.+)$"#) { return .watchLog(g[1]) }
        if matches(lower, #"^(?:watch|tail)(?: the)? log$"#) { return .watchLog(nil) }
        if matches(lower, #"^(?:stop (?:watching )?(?:the )?log|unwatch log|stop tail)$"#) { return .stopLog }
        if matches(lower, #"^(?:claude sessions|sessions|claude dashboard|claude panel|show claude|my sessions|claude status)$"#) { return .claudeSessions }
        if matches(lower, #"^(?:scan|scan (?:the |my )?screen|read (?:the |my )?screen|what(?:'s| is) on (?:my |the )?screen|what am i looking at|look at (?:my |the )?screen|context)$"#) { return .scanScreen }
        if matches(lower, #"^(?:watch|track|monitor) claude(?: (?:code|sessions))?$"#) { return .watchClaude(true) }
        if matches(lower, #"^(?:stop (?:watching )?claude|unwatch claude|ignore claude)$"#) { return .watchClaude(false) }

        // recurring reminders: every day / weekday / <weekday> / N hours
        if let g = match(text, #"^(?:please )?remind me (?:to |about |that )?(.+?) every ?day(?: at (\d{1,2})(?::(\d{2}))? ?(am|pm|a\.m\.|p\.m\.)?)?$"#),
           let d = nextTimed(hour: Int(g[2]) ?? 9, minute: Int(g[3]) ?? 0, ampm: g[4], weekdayOnly: false, dow: nil) {
            return .remind(text: g[1], at: d, recur: "daily")
        }
        if let g = match(text, #"^(?:please )?remind me (?:to |about |that )?(.+?) every weekday(?: at (\d{1,2})(?::(\d{2}))? ?(am|pm|a\.m\.|p\.m\.)?)?$"#),
           let d = nextTimed(hour: Int(g[2]) ?? 9, minute: Int(g[3]) ?? 0, ampm: g[4], weekdayOnly: true, dow: nil) {
            return .remind(text: g[1], at: d, recur: "weekday")
        }
        if let g = match(text, #"^(?:please )?remind me (?:to |about |that )?(.+?) every (sun|mon|tue|tues|wed|thu|thur|thurs|fri|sat)(?:day|nesday|rsday|urday)?(?: at (\d{1,2})(?::(\d{2}))? ?(am|pm|a\.m\.|p\.m\.)?)?$"#) {
            let dow = ["sun": 1, "mon": 2, "tue": 3, "tues": 3, "wed": 4, "thu": 5, "thur": 5, "thurs": 5, "fri": 6, "sat": 7][g[2].lowercased()] ?? 2
            if let d = nextTimed(hour: Int(g[3]) ?? 9, minute: Int(g[4]) ?? 0, ampm: g[5], weekdayOnly: false, dow: dow) {
                return .remind(text: g[1], at: d, recur: "dow:\(dow)")
            }
        }
        if let g = match(text, #"^(?:please )?remind me (?:to |about |that )?(.+?) every (\d+) ?(hour|hr|minute|min)s?$"#) {
            let n = max(1, Int(g[2]) ?? 1)
            if g[3].hasPrefix("m") {                                          // minutes: store as whole-hour recurrence, first fire now+n min
                return .remind(text: g[1], at: Date().addingTimeInterval(Double(n) * 60), recur: "hours:\(max(1, n / 60))")
            }
            return .remind(text: g[1], at: Date().addingTimeInterval(Double(n) * 3600), recur: "hours:\(n)")
        }
        if let g = match(text, #"^(?:please )?remind me (?:to |about |that )?(.+?) every hour$"#) {
            return .remind(text: g[1], at: Date().addingTimeInterval(3600), recur: "hours:1")
        }

        // remind me to X in N units
        if let g = match(text, "^(?:please )?remind me (?:to |about |that )?(.+?) (?:in|after) (\\d+(?:\\.\\d+)?) ?(sec(?:ond)?s?|s|min(?:ute)?s?|m|h(?:ou)?rs?|h)$") {
            if let d = relative(Double(g[2]) ?? 0, unit: g[3]) { return .remind(text: g[1], at: d, recur: nil) }
            return .remindBad
        }
        // in N units remind me to X
        if let g = match(text, "^in (\\d+(?:\\.\\d+)?) ?(sec(?:ond)?s?|s|min(?:ute)?s?|m|h(?:ou)?rs?|h),? remind me (?:to |about |that )?(.+)$") {
            if let d = relative(Double(g[1]) ?? 0, unit: g[2]) { return .remind(text: g[3], at: d, recur: nil) }
            return .remindBad
        }
        // remind me to X tomorrow [at H[:MM] [am|pm]]
        if let g = match(text, "^(?:please )?remind me (?:to |about |that )?(.+?) tomorrow(?: at (\\d{1,2})(?::(\\d{2}))? ?(am|pm|a\\.m\\.|p\\.m\\.)?)?$") {
            let h = Int(g[2]) ?? 9, m = Int(g[3]) ?? 0
            if let d = absolute(hour: h, minute: m, ampm: g[4], dayOffset: 1) { return .remind(text: g[1], at: d, recur: nil) }
            return .remindBad
        }
        // remind me to X at H[:MM] [am|pm]
        if let g = match(text, "^(?:please )?remind me (?:to |about |that )?(.+?) at (\\d{1,2})(?::(\\d{2}))? ?(am|pm|a\\.m\\.|p\\.m\\.)?$") {
            if let d = absolute(hour: Int(g[2]) ?? -1, minute: Int(g[3]) ?? 0, ampm: g[4], dayOffset: 0) { return .remind(text: g[1], at: d, recur: nil) }
            return .remindBad
        }
        // at H remind me to X
        if let g = match(text, "^at (\\d{1,2})(?::(\\d{2}))? ?(am|pm)?,? remind me (?:to |about |that )?(.+)$") {
            if let d = absolute(hour: Int(g[1]) ?? -1, minute: Int(g[2]) ?? 0, ampm: g[3], dayOffset: 0) { return .remind(text: g[4], at: d, recur: nil) }
            return .remindBad
        }
        if matches(lower, "^remind me") { return .remindBad }
        if matches(lower, "^(?:what(?:'s| is| are) my reminders|list reminders|reminders|show reminders|any reminders)$") { return .listReminders }
        if let g = match(text, "^(?:cancel|remove|delete|drop) (?:the )?reminder (?:about |for |to )?(.+)$") { return .cancelReminder(g[1]) }

        if let g = match(text, "^(?:please )?call me (.+)$") { return .callMe(g[1]) }
        if let g = match(text, "^(?:your name is|i(?:'ll| will) call you|you are now|rename yourself(?: to)?) (.+)$") { return .renamePet(g[1]) }

        if matches(lower, "^(?:what(?:'s| is) the time|what time is it|time|current time)$") { return .time }
        if matches(lower, "^(?:what(?:'s| is) (?:today's |the )?date|what day is it|date|today)$") { return .date }
        if matches(lower, "^(?:hi|hello|hey|yo|sup|hiya|howdy|good (?:morning|afternoon|evening)|morning)$") { return .greeting }
        if matches(lower, "^(?:tell me a joke|joke|another joke|make me laugh)$") { return .joke }
        if matches(lower, "^(?:who are you|what are you|what can you do|help|commands|\\?)$") { return .help }
        if matches(lower, "^(?:i(?:'m| am| just)? ?(?:drinking|drank|had) (?:some )?water|drank water|water done|hydrated|done drinking)$") { return .waterDone }
        if let g = match(lower, "^(?:be quiet|shut up|mute|silence|hush|quiet)(?: for (\\d+) ?(min(?:ute)?s?|h(?:ou)?rs?))?$") {
            var mins = 60
            if let n = Int(g[1]) { mins = g[2].hasPrefix("h") ? n * 60 : n }
            return .snooze(minutes: mins)
        }
        if matches(lower, "^(?:wave|hi5|high five)$") { return .wave }
        if matches(lower, "^(?:do (?:a|another|some) trick|trick|do something|entertain me|show me something|surprise me)$") { return .trick(nil) }
        if matches(lower, "^(?:quote|movie quote|say a line|say something from the movie|another quote|famous line|catchphrase|say your line)$") { return .quote }
        if let g = match(lower, "^(?:do (?:a|the) )?(snap|gauntlet|gems|finish the job|suit ?up|suit|transform|assemble|armou?r|thunder|lightning|thor|bolt|charge ?up|power ?up|storm|boot|reboot|online|scan|diagnos(?:e|tics)|audit|orbit|solar|planets|idea|eureka|suggest(?:ion)?|helix|dna|genome|inevitable|assemble|all day|iron ?man|great power|language|on your left|3000|whatever it takes|always angry|puny god|reference|hulk smash|groot|wakanda|dormammu|bargain|endgame|feel so good|friend from work|balanced|hal|dave|strings|ultron|jarvis|age of ultron|vision|origin(?: story)?|reactor|arc reactor|palladium|nano ?tech|nanobots|mark (?:50|fifty)|portal|sling ring|(?:doctor )?strange|bifrost|asgard|heimdall|rainbow bridge|pym|ant-? ?man|quantum(?: realm)?|shrink|giant-? ?man|multiverse|timeline|tva|loki|variant|kang|nexus|he who remains|moods?|colou?rs|palette|show your colou?rs|what do the colou?rs mean|for you sir|working on it|humou?r|tars|marvin|odds|baymax|smith|spoon|matrix|tron|need input|force|saber|be back|terminator|hasta|houston|great scott|phone home|infinity|elementary|precious|bond|yippee|swimming|no place like home|little friend|forrest|king of the world|shall not pass|so serious|(?:mock|do|impersonate) (?:stark|tony|iron ?man|cap|captain|rogers|steve|spidey|spider-?man|parker|peter|logan|wolverine|thor|hulk|banner|thanos)|hammer|mj[oö]lnir|worthy|m[oö]bius|time travel|time heist|eigenvalue|gauntlet|shield|throw|block|defend|civil war|stay down|standoff|duel|intro|at me|web|hang|swing|upside down|backflip|flip|pull|grab|fetch|coffee|team ?up|airport|big fan|claws|snikt|close ?up|face|wolf|crouch|prowl|growl|heal|healing|paper|tear|shred|bill|rip|jump|hop|peek|look around|stretch|drink|watch|time check)(?: (?:it|trick|now|please))?$") { return .trick(g[1]) }
        if let g = match(text, "^(?:any |more |next |another |tech |ai |show me )*(?:news|headlines?|what'?s new|what'?s happening|tell me something new)(?: (?:about|on) (.+))?$") {
            return .news(g[1].isEmpty ? nil : g[1])
        }
        if matches(lower, "^(?:open|open it|open that|open link|open the link|link|read more|show me)$") { return .openLink }
        if matches(lower, "^(?:go home|home|go to the notch|hide in the notch|dismiss|go away for now)$") { return .goHome }
        if matches(lower, "^(?:come back|return|come here|get back here)$") { return .comeBack }
        if let g = match(text, "^(?:history|chat history|show history|chat log|what did we talk about|search (?:chat|history)(?: for)?|find in (?:chat|history))(?: (.+))?$") {
            return .history(g[1].isEmpty ? nil : g[1])
        }
        if matches(lower, "^(?:bye|goodbye|good ?night|see you|later|cya|gn)$") { return .goodbye }
        if matches(lower, "^(?:thanks|thank you|thx|ty|cheers)$") { return .thanks }
        if matches(lower, "^(?:open )?settings$") { return .openSettings }

        return .freeText(text)
    }

    // MARK: helpers

    private static func relative(_ n: Double, unit: String) -> Date? {
        guard n > 0 else { return nil }
        let u = unit.lowercased()
        let secs: Double
        if u.hasPrefix("s") { secs = n }
        else if u.hasPrefix("m") { secs = n * 60 }
        else { secs = n * 3600 }
        return Date().addingTimeInterval(secs)
    }


    /// First occurrence at or after now+1s matching a clock time and a day rule.
    /// weekdayOnly skips Sat/Sun; dow (1=Sun…7=Sat) pins one weekday; neither = any day (daily).
    private static func nextTimed(hour: Int, minute: Int, ampm: String, weekdayOnly: Bool, dow: Int?) -> Date? {
        guard hour >= 0, hour <= 24, minute >= 0, minute < 60 else { return nil }
        var h = hour
        let ap = ampm.lowercased().replacingOccurrences(of: ".", with: "")
        if ap == "pm", h < 12 { h += 12 }
        if ap == "am", h == 12 { h = 0 }
        let cal = Calendar.current
        let now = Date()
        for add in 0...370 {
            guard let day = cal.date(byAdding: .day, value: add, to: now),
                  let cand = cal.date(bySettingHour: h % 24, minute: minute, second: 0, of: day) else { continue }
            if cand <= now.addingTimeInterval(1) { continue }
            let wd = cal.component(.weekday, from: cand)
            if let dow, wd != dow { continue }
            if weekdayOnly, wd == 1 || wd == 7 { continue }
            return cand
        }
        return nil
    }

    private static func absolute(hour: Int, minute: Int, ampm: String, dayOffset: Int) -> Date? {
        guard hour >= 0, hour <= 24, minute >= 0, minute < 60 else { return nil }
        var h = hour
        let ap = ampm.lowercased().replacingOccurrences(of: ".", with: "")
        if ap == "pm", h < 12 { h += 12 }
        if ap == "am", h == 12 { h = 0 }
        let cal = Calendar.current
        let now = Date()
        var comps = cal.dateComponents([.year, .month, .day], from: now)
        comps.hour = h; comps.minute = minute; comps.second = 0
        guard var d = cal.date(from: comps) else { return nil }
        if dayOffset > 0 {
            d = cal.date(byAdding: .day, value: dayOffset, to: d) ?? d
            return d
        }
        if d <= now {
            // no am/pm given and a 12h reading in the future? use that
            if ap.isEmpty, h < 12, let alt = cal.date(byAdding: .hour, value: 12, to: d), alt > now { return alt }
            d = cal.date(byAdding: .day, value: 1, to: d) ?? d
        }
        return d
    }

    static func matches(_ s: String, _ pattern: String) -> Bool {
        s.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
    }

    /// Returns capture groups (index 0 = whole match). Missing optional groups are "".
    static func match(_ s: String, _ pattern: String) -> [String]? {
        guard let re = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        let ns = s as NSString
        guard let m = re.firstMatch(in: s, range: NSRange(location: 0, length: ns.length)) else { return nil }
        var groups: [String] = []
        for i in 0..<m.numberOfRanges {
            let r = m.range(at: i)
            groups.append(r.location == NSNotFound ? "" : ns.substring(with: r))
        }
        return groups
    }

    static func replace(_ s: String, _ pattern: String, with repl: String) -> String {
        s.replacingOccurrences(of: pattern, with: repl, options: [.regularExpression, .caseInsensitive])
    }
}
