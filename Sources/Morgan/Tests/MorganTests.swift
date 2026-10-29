import Foundation

/// Morgan's test suite, run with `Morgan --test` (and by scripts/test.sh). The Command Line Tools ship no XCTest, so the
/// checks live here: pure logic only (readers, names, the store in memory, the graph, usage maths and report parsing),
/// no screen, no network. Exit code 1 when anything fails.
enum MorganTests {
    private(set) static var passed = 0
    private(set) static var failed: [String] = []

    static func check(_ name: String, _ ok: @autoclosure () -> Bool, _ detail: @autoclosure () -> String = "") {
        if ok() { passed += 1 } else { failed.append(name + (detail().isEmpty ? "" : " — " + detail())) }
    }
    static func equal<T: Equatable>(_ name: String, _ a: T, _ b: T) { check(name, a == b, "\(a) ≠ \(b)") }

    static func run() -> Int32 {
        passed = 0; failed = []
        readers(); names(); store(); maintenance(); agenda(); graph(); report(); promises(); guards(); usage(); llmParsing(); scopes()
        print("\(passed) passed, \(failed.count) failed")
        for f in failed { print("  ✗ " + f) }
        return failed.isEmpty ? 0 : 1
    }

    // MARK: readers

    static func readers() {
        let slack = DayMapParser.read(app: "Slack", title: "morgan-dev (Channel) - Example - 2 new items - Slack", lines: ["Gamma Three  10:42 AM", "ship it after ABC-1234"], typed: ["sure @delta"])
        equal("slack: identity is the channel", slack.cleanTitle, "channel:#morgan-dev")
        check("slack: channel entity", slack.entities.contains { $0.kind == .channel && $0.name == "#morgan-dev" })
        check("slack: poster is a person", slack.entities.contains { $0.kind == .person && $0.name == "Gamma Three" })
        check("slack: @mention is a person", slack.entities.contains { $0.kind == .person && $0.name == "delta" })
        check("slack: ticket seen", slack.entities.contains { $0.kind == .ticket && $0.name == "ABC-1234" })
        check("slack: workspace is context, not an activity link", !slack.entities.contains { $0.kind == .org } && slack.links.contains { $0.b.kind == .org })
        equal("slack: intent", slack.intent, .communicating)

        let bot = DayMapParser.read(app: "Slack", title: "Google Calendar (DM) - Example - Slack", lines: [], typed: [])
        check("slack: a bot's DM is a tool, not a person", bot.entities.contains { $0.kind == .tool && $0.name == "Google Calendar" } && !bot.entities.contains { $0.kind == .person })

        let pr = DayMapParser.read(app: "Arc", title: "Fix mood colours · Pull Request #42 · iamaravinds/morgan", lines: [], typed: [])
        check("github: PR and repo", pr.entities.contains { $0.kind == .pr && $0.name == "#42" } && pr.entities.contains { $0.kind == .repo && $0.name == "iamaravinds/morgan" })
        equal("github: project from the repo", pr.project, "morgan")
        equal("github: reviewing", pr.intent, .reviewing)

        let claude = DayMapParser.read(app: "Warp", title: "◐ morgan", lines: ["⏵⏵ bypass permissions on (shift+tab to cycle)"], typed: ["make the hammer loop shine"], knownProjects: ["morgan"])
        equal("claude code: family", claude.family, .claudeCode)
        equal("claude code: project", claude.project, "morgan")
        check("claude code: footer is not evidence", !claude.evidence.contains { $0.contains("bypass permissions") })
        check("claude code: the prompt is evidence", claude.evidence.contains { $0.hasPrefix("prompt:") })

        let shell = DayMapParser.read(app: "Warp", title: "user@mac:~/code/example-org/example-repo", lines: ["$ gh repo clone example-org/example-repo", "$ swift build", "error: no such module"], typed: [])
        equal("shell: project from the path", shell.project, "example-repo")
        equal("shell: errors mean debugging", shell.intent, .debugging)
        check("shell: commands and repo", shell.entities.contains { $0.kind == .command && $0.name == "swift build" } && shell.entities.contains { $0.kind == .repo && $0.name == "example-org/example-repo" })

        let generic = DayMapParser.read(app: "Warp", title: "user@mac:~/code", lines: [], typed: [])
        equal("shell: a container folder is not a project", generic.project, "")

        let editor = DayMapParser.read(app: "Code", title: "ABC-100.yml — example-org", lines: [], typed: [])
        check("editor: file, project, ticket", editor.entities.contains { $0.kind == .file && $0.name == "ABC-100.yml" } && editor.project == "example-org" && editor.entities.contains { $0.kind == .ticket && $0.name == "ABC-100" })

        let browserTyped = DayMapParser.read(app: "Arc", title: "GitHub", lines: [], typed: ["example-repo", "This is a sample sentence and not a search. gh repo clone example-org/example-repo"])
        check("browser: short typed text is a search, a sentence is not", browserTyped.entities.contains { $0.kind == .search && $0.name == "example-repo" } && !browserTyped.entities.contains { $0.kind == .search && $0.name.hasPrefix("This is") })

        equal("tickets: SHA-256 is not a ticket", DayMapParser.tickets(in: "hash SHA-256 and ABC-12"), ["ABC-12"])
        equal("repos: paths and files are not repos", DayMapParser.repos(in: "see scripts/build.sh and owner/repo and src/main.swift"), ["owner/repo"])
        check("chrome: Claude Code footers", DayMapParser.isChrome("⏵⏵ auto mode on · PR #12") && DayMapParser.isChrome("Esc to cancel") && !DayMapParser.isChrome("ship the mood colours"))
    }

    // MARK: names and folders

    static func names() {
        for (a, b) in [("alpha.one", "Alpha One"), ("Betatwo", "Beta Two"), ("Epsilom", "Epsilon Five"), ("Beta", "Beta Two"), ("@gamma", "Gamma Three"), ("Omicr", "Omicron J")] {
            check("same name: \(a) ~ \(b)", DayMapParser.sameName(a, b))
        }
        for (a, b) in [("Beta Two", "Beta Four"), ("Gamma", "Delta"), ("Alpha One", "Zeta A G"), ("Theta", "Epsilon")] {
            check("different: \(a) ≁ \(b)", !DayMapParser.sameName(a, b))
        }
        for (name, want) in [(".env", false), ("required", false), ("scratch-2026-10-01-25c7f0", false), ("handoffs", false), ("morgan", true), ("QA-framework", true), ("example_automation_suite", true)] {
            equal("folder: \(name)", DayMapParser.looksLikeFolder(name), want)
        }
        equal("project from path", DayMapParser.projectFromPath("~/code/example-org/example-repo"), "example-repo")
        equal("project from a container path", DayMapParser.projectFromPath("~/code"), "")
        equal("people split", DayMapThinker.names(["Beta Two, Iota", "Gamma and Delta", "Google Calendar", "alpha.one", "x"]), ["Beta Two", "Iota", "Gamma", "Delta", "alpha.one"])
        check("not people", !DayMapParser.looksLikePersonName("Google Calendar") && !DayMapParser.looksLikePersonName("ABC-Release Calendar") && DayMapParser.looksLikePersonName("Theta Six"))
        let people = ["Alpha One", "Zeta A G", "KAPPA ONE", "SIGMA K", "gamma", "Upsilon Seven", "Omega R", "Iota", "McCarthy"]
        let places = ["Sample Request", "Sample Daily Standup", "Sample Features", "Sample Release", "JSONPlaceholder REST API", "Aravind S Workspace", "ABC-Backend-Common", "Firefox.com",
                      "README", "Model Context Protocol", "Associate Architect", "SampleOperations", "Sample Analysis Agent", "Ask ChatGPT", "Example Assessments", "Amazon.in", "Example-recovery-codes", "Keka"]
        check("names: real people pass", people.allSatisfy(DayMapParser.looksLikePersonName), "\(people.filter { !DayMapParser.looksLikePersonName($0) })")
        check("names: channels, pages and products are not people", !places.contains(where: DayMapParser.looksLikePersonName), "\(places.filter(DayMapParser.looksLikePersonName))")
    }

    // MARK: the store, in memory

    static func store() {
        guard let store = GoldfishStore(path: ":memory:") else { failed.append("store: open failed"); return }
        let now = Date().timeIntervalSince1970
        let day = GoldfishReport.dayFormat.string(from: Date(timeIntervalSince1970: now))
        // two fragments of one Claude Code activity, a Slack chat, and the model's extra link
        let r1 = DayMapParser.read(app: "Warp", title: "◐ morgan", lines: [], typed: [], knownProjects: ["morgan"])
        let a = store.openSpan(start: now, title: "◐ morgan", reading: r1); store.updateSpan(a, end: now + 60, samples: 2); store.record(r1, on: a)
        let b = store.openSpan(start: now + 100, title: "✳ morgan", reading: r1); store.updateSpan(b, end: now + 200, samples: 3); store.record(r1, on: b)
        let r2 = DayMapParser.read(app: "Slack", title: "Alpha One (DM) - Example - Slack", lines: [], typed: ["this is a sample message"])
        let c = store.openSpan(start: now + 400, title: "Alpha One (DM) - Example - Slack", reading: r2); store.updateSpan(c, end: now + 500, samples: 3); store.record(r2, on: c)
        let modelPerson = store.entityID(DayEntity(kind: .person, name: "alpha.one", rel: "with", weight: 2))     // the model's spelling of the same person
        store.link(span: c, entity: modelPerson, weight: 2, rel: "with")
        let persons = store.entityRows(from: now - 1, to: now + 1000).filter { $0.kind == .person }
        equal("store: one person across spellings", persons.count, 1)
        equal("store: the fuller spelling wins", persons.first?.name, "Alpha One")
        store.replaceGoals(day: day, goals: [GoldfishGoal(id: 0, day: day, title: "Sample goal", intent: "communicating", project: "", summary: "s", steps: [], spanIDs: [b, c], people: ["Alpha One"], contexts: ["Alpha One": "the sample item"])], narrative: "n", sig: "x", model: "t")
        let result = store.rebuild()
        check("rebuild: fragments merged", result.contains("1 fragments merged"), result)
        let goals = store.goals(day: day)
        equal("rebuild: goals kept", goals.count, 1)
        check("rebuild: merged id remapped into the goal", goals.first?.spanIDs.contains(a) == true && goals.first?.spanIDs.contains(b) == false, "\(goals.first?.spanIDs ?? [])")
        equal("rebuild: narrative kept", store.dayMeta(day: day)?.narrative, "n")
        store.replaceGoals(day: day, goals: [GoldfishGoal(id: 0, day: day, title: "A", intent: "coding", project: "", summary: "", steps: [], spanIDs: [a, a], people: []),
                                             GoldfishGoal(id: 0, day: day, title: "B", intent: "coding", project: "", summary: "", steps: [], spanIDs: [a, c], people: [])], narrative: "n", sig: "y", model: "t")
        let dedup = store.goals(day: day)
        check("goals: an activity belongs to one goal only", dedup.flatMap(\.spanIDs).count == Set(dedup.flatMap(\.spanIDs)).count && dedup.count == 2, "\(dedup.map(\.spanIDs))")
        check("rebuild: model link kept", store.entityRows(from: now - 1, to: now + 1000).contains { $0.kind == .person && $0.links.contains { $0.span == c } })
        // tidy: junk and half-typed searches
        let junkPerson = store.entityID(DayEntity(kind: .person, name: "Google Calendar")); store.link(span: c, entity: junkPerson, weight: 1)
        let junkProject = store.entityID(DayEntity(kind: .project, name: ".env")); store.link(span: a, entity: junkProject, weight: 1)
        let half = store.entityID(DayEntity(kind: .search, name: "alph")); store.link(span: c, entity: half, weight: 1)
        _ = store.tidy()
        let after = store.entityRows(from: now - 1, to: now + 1000)
        check("tidy: bot dropped", !after.contains { $0.kind == .person && $0.name == "Google Calendar" })
        check("tidy: .env dropped", !after.contains { $0.kind == .project && $0.name == ".env" })
        check("tidy: half-typed lookup folded into the person it looked for", !after.contains { $0.kind == .search } && after.contains { $0.kind == .person && $0.links.contains { $0.span == c } })
        // tidy: one thing, one node — the same name under two kinds, and a page titled with a ticket key
        let repo = store.entityID(DayEntity(kind: .repo, name: "example-org")); store.link(span: a, entity: repo, weight: 1)
        let proj = store.entityID(DayEntity(kind: .project, name: "example-org")); store.link(span: a, entity: proj, weight: 1); store.link(span: c, entity: proj, weight: 1)
        let ticketPage = store.entityID(DayEntity(kind: .page, name: "ABC-200: sample page title")); store.link(span: c, entity: ticketPage, weight: 1)
        _ = store.tidy()
        let things = store.entityRows(from: now - 1, to: now + 1000)
        let ss = things.filter { $0.name.lowercased() == "example-org" && $0.kind != .channel }
        check("tidy: one example-org across repo and project, the better-evidenced kind kept", ss.count == 1 && ss.first?.kind == .project && ss.first!.links.count >= 2, "\(ss.map { "\($0.kind) \($0.links.count)" })")
        check("tidy: a page titled with a ticket key is that ticket", !things.contains { $0.id == ticketPage } && things.contains { $0.kind == .ticket && $0.name == "ABC-200" && $0.links.contains { $0.span == c } }, "\(things.filter { $0.kind == .ticket || $0.kind == .page }.map(\.name))")
        equal("wrappers stripped from typed text", DayMapParser.stripWrappers("Before <pasted_content id=\"1990\">sample text</pasted_content> please"), "Before sample text please")
        equal("label never dangles", DayMapParser.tidyLabel("Code · "), "Code")
        equal("a cut-off wrapper goes too", DayMapParser.stripWrappers("sample label. </pasted_content id=\"199"), "sample label.")
        check("names: the same tokens in another order are one person", DayMapParser.sameName("J-Omicron", "Omicron J") && !DayMapParser.sameName("Beta Four", "Four Eta"))
        check("chrome: an agent status line is not a topic", DayMapParser.isChrome("2 awaiting input · claude agents"))
        let history = store.spans(linkedTo: persons.first!.id)
        check("store: history of an entity covers the chat and the goal's activities", history.contains { $0.id == c } && history.count == 2, "\(history.map(\.id))")
        check("store: vector search answers", !store.vecOK || !store.nearestSpans(GoldfishText.embed("sample message"), k: 1).isEmpty)
    }

    // MARK: the agenda

    static func agenda() {
        guard let store = GoldfishStore(path: ":memory:") else { return }
        let reply = """
        {"todos": [{"title": "Send the sample item to Iota", "entity": "Iota", "detail": "He asked for it in #sample", "due": "2026-10-07", "status": "open", "source": "goal:3"},
                   {"title": "Merge PR #12", "detail": "approved", "due": "", "status": "done", "source": "activity:9"}],
         "goals": [{"title": "Ship the Morgan day map", "summary": "UI done, review pass left", "status": "active", "since": "2026-10-01", "next": "Fix the review findings", "source": "goal:1,goal:7"}],
         "reminders": [{"title": "Release 09 Oct deploy", "when": "2026-10-09T10:00", "detail": "release/09oct2026 branch", "source": "typed"}]}
        """
        guard let items = DayMapThinker.parsePlan(reply, today: "2026-10-06") else { failed.append("agenda: parse failed"); return }
        equal("agenda: items parsed", items.count, 4)
        check("agenda: a done to-do is done", items.first { $0.title.hasPrefix("Merge") }?.done == true)
        check("agenda: goal carries its next step", items.first { $0.kind == "goal" }?.detail.contains("Next: Fix the review findings") == true)
        check("agenda: reminder has a time", (items.first { $0.kind == "reminder" }?.due ?? 0) > 0)
        check("agenda: items know their entity", items.first { $0.title.hasPrefix("Send") }?.entity == "Iota")
        store.replaceAgenda(items)
        let open = store.agenda().first { $0.title.hasPrefix("Send") }!
        store.setAgenda(id: open.id, done: true)
        store.replaceAgenda(items)                                                   // the next plan names it again, still open
        check("agenda: a tick survives a re-plan", store.agenda().first { $0.title.hasPrefix("Send") }?.done == true)
        store.setAgenda(id: store.agenda().first { $0.kind == "goal" }!.id, dismissed: true)
        check("agenda: dismissed items stay hidden", !store.agenda().contains { $0.kind == "goal" } && store.agenda(includeDismissed: true).contains { $0.kind == "goal" })
        check("agenda: no JSON means no plan", DayMapThinker.parsePlan("sorry, nothing here", today: "2026-10-06") == nil)
        let cut = """
        ```json
        {"todos": [{"title": "Send the set", "detail": "asked", "due": "", "status": "open", "source": "typed"},
                   {"title": "Merge PR #12", "detail": "approved", "due": "", "status": "open", "source": "typed"}],
         "goals": [{"title": "Ship the map", "summary": "nearly there, the review pa
        """
        let repaired = DayMapThinker.parsePlan(cut, today: "2026-10-06")
        check("agenda: a cut-off reply keeps its finished items", repaired?.filter { $0.kind == "todo" }.count == 2 && repaired?.contains { $0.kind == "goal" } == false, "\(repaired?.map(\.title) ?? [])")
    }

    // MARK: the graph

    static func graph() {
        guard let store = GoldfishStore(path: ":memory:") else { return }
        let now = Date().timeIntervalSince1970
        let pr = DayMapParser.read(app: "Arc", title: "Fix mood colours · Pull Request #42 · iamaravinds/morgan", lines: [], typed: [])
        let a = store.openSpan(start: now, title: "pr", reading: pr); store.updateSpan(a, end: now + 300, samples: 10); store.record(pr, on: a)
        let code = DayMapParser.read(app: "Code", title: "HoloMood.swift — morgan", lines: [], typed: [])
        let b = store.openSpan(start: now + 400, title: "code", reading: code); store.updateSpan(b, end: now + 700, samples: 10); store.record(code, on: b)
        let g = GoldfishReport.graph(from: now - 1, to: now + 1000, store: store)
        check("graph: goals, activities, things", g.nodes.contains { $0.kind == .goal } && g.nodes.filter { $0.kind == .activity }.count == 2 && g.nodes.contains { $0.kind == .pr })
        check("graph: tools are context", g.nodes.filter { $0.kind == .tool }.allSatisfy(\.hub))
        check("graph: consecutive activities in one project are steps", g.edges.contains { $0.rel == "next" })
        check("graph: entity relation pr → repo", g.edges.contains { $0.rel == "in" && $0.s.hasPrefix("e") && $0.t.hasPrefix("e") })
        check("graph: actions are the edges between entities", !g.actionEdges.isEmpty && g.actionEdges.allSatisfy { $0.a.hasPrefix("e") && $0.b.hasPrefix("e") && !$0.spans.isEmpty })
        // the map's cast: people and tools by default, everything folded on request
        let slack = DayMapParser.read(app: "Slack", title: "Alpha One (DM) - Example - Slack", lines: [], typed: [])
        let c = store.openSpan(start: now + 800, title: "dm", reading: slack); store.updateSpan(c, end: now + 900, samples: 3); store.record(slack, on: c)
        store.updateSpan(c, summary: "Asking Alpha about the sample item", intent: "communicating", project: nil, confidence: 0.9, tags: ["llm"], why: nil, actions: [(entity: "Alpha One", action: "asked about the sample item")])
        let p1 = store.entityID(DayEntity(kind: .page, name: "Example page", rel: "about", weight: 1)); store.link(span: a, entity: p1, weight: 1, rel: "about")
        let p2 = store.entityID(DayEntity(kind: .page, name: "Example page: second sample title", rel: "about", weight: 1)); store.link(span: b, entity: p2, weight: 1, rel: "about")
        let g2 = GoldfishReport.graph(from: now - 1, to: now + 1000, store: store)
        let cast = g2.majors()
        check("map: the default cast is people and tools", !cast.nodes.isEmpty && cast.nodes.allSatisfy { $0.kind == .person || $0.kind == .tool } && cast.nodes.contains { $0.name == "Alpha One" } && cast.nodes.contains { $0.kind == .tool && $0.name == "Slack" }, "\(cast.nodes.map { "\($0.kind.rawValue) \($0.name)" })")
        if let alpha = cast.nodes.first(where: { $0.name == "Alpha One" }), let slackNode = cast.nodes.first(where: { $0.kind == .tool && $0.name == "Slack" }) {
            check("map: a person joins the tool you dealt with them in, labelled with the action", cast.edges.contains { Set([$0.a, $0.b]) == Set([alpha.id, slackNode.id]) && $0.label == "asked about the sample item" }, "\(cast.edges.map { "\($0.a)-\($0.b) \($0.label)" })")
        }
        check("map: tools never join each other", !cast.edges.contains { e in [e.a, e.b].allSatisfy { id in cast.nodes.first { $0.id == id }?.kind == .tool } })
        let all = g2.everything()
        check("map: everything folds near-duplicate things", all.nodes.filter { $0.name.lowercased().hasPrefix("example page") }.count == 1 && all.nodes.contains { $0.kind == .pr } && all.nodes.contains { $0.kind == .tool }, "\(all.nodes.filter { $0.name.lowercased().hasPrefix("example") }.map(\.name))")
        let morgan = g.nodes.first { $0.kind == .project && $0.name == "morgan" }!
        let acts = g.actions(on: morgan.id)
        check("graph: an entity's timeline lists the actions on it, oldest first", acts.count == 2 && acts[0].span.id == a && acts[0].others.contains { $0.kind == .pr })
        check("graph: entities ranked by what was done with them", g.entitiesByActivity.first?.name == "morgan")
        check("graph: the report speaks in entities and actions", g.text().contains("What you acted on") && g.text().contains("morgan [project]"))
        check("graph: heuristic goals have unique ids", Set(g.goals.map(\.id)).count == g.goals.count)
        check("graph: text report mentions the project", g.text().contains("morgan"))
        check("graph: dots for the pet", !g.mapPoints().isEmpty)
        let json = (try? JSONSerialization.jsonObject(with: g.json())) as? [String: Any]
        check("graph: json has nodes and edges", (json?["nodes"] as? [Any])?.isEmpty == false && (json?["edges"] as? [Any])?.isEmpty == false)
    }

    // MARK: usage maths and the account reports

    static func usage() {
        let table = "claude-opus-5-5=5/25, claude-sonnet-5=3/15, claude-haiku-4-5=1/5"
        let p = LLMUsage.price(for: "claude-haiku-4-5-20251001", table: table)
        check("price: prefix match", p?.input == 1 && p?.output == 5)
        let e = LLMUsage.Entry(model: "claude-sonnet-5", day: "2026-10-06", calls: 1, input: 1_000_000, output: 1_000_000, cacheRead: 1_000_000, cacheWrite: 0)
        equal("cost: in + out + cache read at a tenth", LLMUsage.cost(e, table: table).map { ($0 * 100).rounded() / 100 }, 18.3)
        check("cost: unknown model is nil", LLMUsage.cost(LLMUsage.Entry(model: "mystery", day: "d", calls: 1, input: 10, output: 10, cacheRead: 0, cacheWrite: 0), table: table) == nil)
        equal("compact numbers", [LLMUsage.compact(950), LLMUsage.compact(12_400), LLMUsage.compact(2_500_000)], ["950", "12.4k", "2.50M"])
        // the organisation reports, in the shapes Anthropic documents
        let usageFixture = """
        {"data":[{"starting_at":"2026-10-05T00:00:00Z","ending_at":"2026-10-06T00:00:00Z","results":[
          {"model":"claude-sonnet-5","uncached_input_tokens":1200,"cache_creation":{"ephemeral_5m_input_tokens":100,"ephemeral_1h_input_tokens":50},"cache_read_input_tokens":300,"output_tokens":400},
          {"model":"claude-haiku-4-5-20251001","uncached_input_tokens":10,"cache_creation_input_tokens":5,"cache_read_input_tokens":0,"output_tokens":20}]}],"has_more":false}
        """
        let models = LLMUsage.parseUsageReport(Data(usageFixture.utf8))
        check("usage report: models summed", models.count == 2 && models.first { $0.model == "claude-sonnet-5" }.map { $0.input == 1200 && $0.cacheWrite == 150 && $0.cacheRead == 300 && $0.output == 400 } == true)
        let costFixture = """
        {"data":[{"starting_at":"2026-10-05T00:00:00Z","ending_at":"2026-10-06T00:00:00Z","results":[
          {"currency":"USD","amount":"123.4","description":"Claude Sonnet 5 Usage - Input Tokens"},
          {"currency":"USD","amount":"76.6","description":"Claude Sonnet 5 Usage - Output Tokens"}]}],"has_more":false}
        """
        let cost = LLMUsage.parseCostReport(Data(costFixture.utf8))
        equal("cost report: cents to dollars", (cost.total * 100).rounded() / 100, 2.0)
        equal("cost report: lines", cost.lines.count, 2)
    }

    // MARK: the models' replies

    static func llmParsing() {
        let reply = "Here you go:\n{\"summary\": \"Reviewing the PR\", \"intent\": \"reviewing\", \"goal\": \"ship colours\", \"why\": \"Gamma asked\", \"project\": \"morgan\", \"entities\": [], \"people\": [\"Gamma Three, Delta\"]}"
        let obj = DayMapThinker.json(reply)
        check("json: extracted from prose", obj?["summary"] as? String == "Reviewing the PR")
        equal("intent parse: synonyms", [Intent.parse("code review"), Intent.parse("prompting"), Intent.parse("nonsense")], [.reviewing, .assisting, nil])
        equal("clean keeps handles", DayMapThinker.clean("tell @gamma"), "tell @gamma")
    }

    // MARK: reports over any stretch (the MCP data tools and RPC daymap.report)

    static func report() {
        guard let store = GoldfishStore(path: ":memory:") else { failed.append("report: open failed"); return }
        let now = Date().timeIntervalSince1970 - 7200, yesterday = now - 86400
        let r1 = DayMapParser.read(app: "Slack", title: "Alpha One (DM) - Example - Slack", lines: [], typed: ["can we ship the sample item today"])
        let a = store.openSpan(start: now - 3600, title: "Alpha One (DM) - Example - Slack", reading: r1); store.updateSpan(a, end: now - 3000, samples: 3); store.record(r1, on: a)
        store.updateSpan(a, summary: "Asking Alpha about the sample item", intent: "communicating", project: nil, confidence: 0.9, tags: ["ship the sample item"], why: "sample reason", actions: [(entity: "Alpha One", action: "asked about the sample item")])
        let tk = store.entityID(DayEntity(kind: .ticket, name: "ABC-100", rel: "about", weight: 1.5)); store.link(span: a, entity: tk, weight: 1.5, rel: "about")
        let r2 = DayMapParser.read(app: "Warp", title: "◐ morgan", lines: [], typed: [], knownProjects: ["morgan"])
        let b = store.openSpan(start: yesterday - 3600, title: "◐ morgan", reading: r2); store.updateSpan(b, end: yesterday - 3000, samples: 2); store.record(r2, on: b)
        _ = store.saveInput(TypedInput(ts: now - 3500, app: "Slack", window: "Alpha One", field: "message", url: "", text: "can we ship the sample item today"), replacing: 0, spanID: a, vector: GoldfishText.embed("sample"))
        // arguments
        let (o1, e1) = DayMapReport.parse(["period": "week", "section": "summary,people"])
        check("report: week parses", e1 == nil && o1.period == .week && o1.sections == [.summary, .people], e1 ?? "")
        check("report: a bad date is an error", DayMapReport.parse(["date": "not-a-date"]).error != nil)
        let (o3, e3) = DayMapReport.parse(["from": "2026-10-01", "to": "2026-10-07", "kind": "pull request", "limit": 9])
        check("report: from/to is a range, kinds have aliases", e3 == nil && o3.period == .range && o3.kind == "pr" && o3.limit == 9)
        // the day: entity-centred
        var o = DayMapReport.Options(); o.sections = [.summary, .people, .actions, .typed]; o.date = Date(timeIntervalSince1970: now)
        let day = DayMapReport.report(o, store: store)
        check("report: the day names the person and the action on them", day.contains("Alpha One") && day.contains("asked about the sample item"), day)
        check("report: typed text is in the typed section", day.contains("sample item today"))
        check("report: yesterday stays out of the day", !day.contains("· morgan"))
        var all = o; all.period = .all; all.sections = [.days, .goals, .things]
        let allText = DayMapReport.report(all, store: store)
        check("report: all time covers both days", allText.contains("2 days recorded") && allText.contains("Days (2)"), allText)
        var j = o; j.json = true; j.sections = [.summary, .actions, .days, .usage, .agenda]
        let obj = (try? JSONSerialization.jsonObject(with: Data(DayMapReport.report(j, store: store).utf8))) as? [String: Any]
        check("report: json carries the sections asked for", obj?["actions"] != nil && obj?["summary"] != nil && obj?["days"] != nil && obj?["usage"] != nil && obj?["agenda"] != nil && obj?["activities"] as? Int == 1, String(describing: obj?.keys.sorted()))
        // one entity, found by first name
        var eo = DayMapReport.Options(); eo.period = .all; eo.limit = 60
        let ent = DayMapReport.entity("alpha", eo, store: store)
        check("entity: found by first name, with its timeline", ent.contains("Alpha One [person]") && ent.contains("asked about the sample item"), ent)
        check("entity: an unknown name says so", DayMapReport.entity("Nobody Here", eo, store: store).hasPrefix("Nothing recorded"))
        check("entity: a ticket key matches itself, never a sibling key", DayMapReport.entity("abc-100", eo, store: store).hasPrefix("ABC-100 [ticket]") && DayMapReport.entity("ABC-101", eo, store: store).hasPrefix("Nothing recorded"))
        check("report: from without to runs to today", DayMapReport.parse(["from": "2026-10-01"]).options.to.map { Calendar.current.isDateInToday($0) } == true)
        // the activity log, filtered and paged
        var ao = DayMapReport.Options(); ao.period = .all; ao.app = "slack"
        let acts = DayMapReport.activities(ao, store: store)
        check("activities: the app filter keeps the Slack stretch only", acts.contains("1 matching") && acts.contains("Asking Alpha") && acts.contains("Alpha One: asked about the sample item"), acts)
        var aj = DayMapReport.Options(); aj.period = .all; aj.json = true; aj.limit = 1
        let aobj = (try? JSONSerialization.jsonObject(with: Data(DayMapReport.activities(aj, store: store).utf8))) as? [String: Any]
        check("activities: json pages", aobj?["total"] as? Int == 2 && (aobj?["activities"] as? [[String: Any]])?.count == 1, String(describing: aobj?["total"]))
        check("report: rpc entry routes by what", DayMapReport.run(["what": "entity", "name": "Alpha One", "period": "all"], store: store).contains("Timeline") && DayMapReport.run(["period": "bogus"], store: store).hasPrefix("period:"))
    }

    // MARK: reminders picked up from sent messages

    static func promises() {
        func msg(_ text: String, app: String = "Slack", window: String = "Beta Two (DM) - Example - Slack", field: String = "Message to Beta Two") -> TypedInput {
            TypedInput(ts: Date().timeIntervalSince1970, app: app, window: window, field: field, url: "", text: text)
        }
        check("promise: a time in a sent message is worth a look", PromiseWatcher.worth(msg("Sure, I'll share the PR by 3")) && PromiseWatcher.worth(msg("let's sync tomorrow morning on this")))
        check("promise: no time, no look", !PromiseWatcher.worth(msg("thanks, looks good to me!")))
        check("promise: search boxes and terminals never", !PromiseWatcher.worth(msg("meeting at 3pm notes", field: "Search")) && !PromiseWatcher.worth(msg("echo at 3pm", app: "Warp")))
        equal("promise: who it went to", PromiseWatcher.recipient(msg("x")), "Beta Two in Slack")
        equal("promise: a browser tab's name", PromiseWatcher.recipient(msg("x", app: "Arc", window: "Flock")), "Flock in Arc")
        let local = PromiseWatcher.local(msg("Sure, I'll share the PR with you by 3pm"))
        let hour = local.first.map { Calendar.current.component(.hour, from: $0.at) }
        check("promise: the pet's own grammar reads 'by 3pm' as a 15:00 reminder to share the PR", local.count == 1 && hour == 15 && (local.first?.what.contains("share the pr") ?? false), "\(local.map { "\($0.what) @ \($0.at)" })")
        let meet = PromiseWatcher.local(msg("ok let's sync at 4:30 pm on the deployment"))
        check("promise: a sync at a time is a meeting", meet.first?.kind == "meeting" && meet.first.map { Calendar.current.component(.minute, from: $0.at) } == 30, "\(meet.map(\.kind))")
        let soon = PromiseWatcher.local(msg("will check in 20 mins"))
        check("promise: 'in 20 mins' counts from now", soon.first.map { abs($0.at.timeIntervalSinceNow - 1200) < 90 } == true, "\(soon.map(\.at))")
        let now = Date()
        check("promise: a time already passed today rolls to tomorrow; last week's is no reminder", PromiseWatcher.adjusted(now.addingTimeInterval(-7200), now: now).map { $0.timeIntervalSince(now) > 0 } == true && PromiseWatcher.adjusted(now.addingTimeInterval(-3 * 86400), now: now) == nil && PromiseWatcher.adjusted(now.addingTimeInterval(600), now: now) == now.addingTimeInterval(600))
        check("promise: same words are the same reminder", PromiseWatcher.similar("share the PR with Beta", "Share PR with Beta") && !PromiseWatcher.similar("share the PR", "call mom"))
        let r = Reminder(text: "share the PR", fireAt: Date(), source: "message", context: "You told Beta")
        let back = (try? JSONEncoder().encode(r)).flatMap { try? JSONDecoder().decode(Reminder.self, from: $0) }
        check("reminder: source and context survive the file", back?.source == "message" && back?.context == "You told Beta")
    }

    // MARK: meetings, presentations and the terminal to come back to

    static func guards() {
        check("presenting: meeting apps", PresentationGuard.isMeetingApp("zoom.us") && PresentationGuard.isMeetingApp("Microsoft Teams") && PresentationGuard.isMeetingApp("Keynote") && !PresentationGuard.isMeetingApp("Arc"))
        check("presenting: a call in a browser tab", PresentationGuard.isMeetingTitle("Meet - abc-defg-hij") && PresentationGuard.isMeetingTitle("Zoom Meeting") && !PresentationGuard.isMeetingTitle("Example page · GitHub"))
        check("presenting: a window the size of a display", PresentationGuard.fillsAScreen(CGRect(x: 0, y: 0, width: 1728, height: 1117), screens: [CGSize(width: 1728, height: 1117)]) && !PresentationGuard.fillsAScreen(CGRect(x: 0, y: 25, width: 1728, height: 1092), screens: [CGSize(width: 1728, height: 1117)]))
        equal("terminal: guessed from the window that names the project", TerminalFocus.guess(project: "morgan", running: [("Terminal", ["bash"]), ("Warp", ["~/my-projects/morgan — zsh"])]), "Warp")
        equal("terminal: the first running one otherwise", TerminalFocus.guess(project: "x", running: [("iTerm2", []), ("Terminal", [])]), "iTerm")
        check("terminal: none running means none, never the Finder", TerminalFocus.guess(project: "x", running: [("Arc", []), ("Finder", [])]) == nil)
    }

    // MARK: retention, archives, compaction

    static func maintenance() {
        guard let store = GoldfishStore(path: ":memory:") else { failed.append("maintenance: open failed"); return }
        let now = Date(), t = now.timeIntervalSince1970
        let dir = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("morgan-test-archive-\(Int(t))")
        defer { try? FileManager.default.removeItem(at: dir) }
        let r = DayMapParser.read(app: "Warp", title: "◐ morgan", lines: [], typed: [], knownProjects: ["morgan"])
        let old = store.openSpan(start: t - 400 * 86400, title: "old", reading: r); store.updateSpan(old, end: t - 400 * 86400 + 300, samples: 3); store.record(r, on: old)
        store.updateSpan(old, summary: "An old stretch in morgan", intent: "coding", project: nil, confidence: 0.9, tags: ["llm"], why: nil, actions: [(entity: "morgan", action: "edited the readme")])
        let fresh = store.openSpan(start: t - 3600, title: "fresh", reading: r); store.updateSpan(fresh, end: t - 3000, samples: 2); store.record(r, on: fresh)
        store.addSample(ts: t - 40 * 86400, app: "Warp", title: "old sample", spanID: old); store.addSample(ts: t - 3500, app: "Warp", title: "fresh sample", spanID: fresh)
        _ = store.saveInput(TypedInput(ts: t - 100 * 86400, app: "Slack", window: "w", field: "message", url: "", text: "old typed text"), replacing: 0, spanID: old, vector: GoldfishText.embed("old"))
        _ = store.saveInput(TypedInput(ts: t - 60, app: "Slack", window: "w", field: "message", url: "", text: "fresh typed text"), replacing: 0, spanID: fresh, vector: GoldfishText.embed("fresh"))
        let day = GoldfishReport.dayFormat.string(from: Date(timeIntervalSince1970: t - 400 * 86400))
        store.replaceGoals(day: day, goals: [GoldfishGoal(id: 0, day: day, title: "Old goal", intent: "coding", project: "", summary: "s", steps: [], spanIDs: [old], people: [])], narrative: "an old day", sig: "x", model: "t")
        let before = store.footprint().rows
        let rep = store.maintain(policy: RetentionPolicy(samplesDays: 30, inputsDays: 90, archiveDays: 365), now: now, archiveTo: dir, path: ":memory:")
        let after = store.footprint().rows
        check("maintenance: old samples and typed text expire, fresh ones stay", rep.samplesDeleted == 1 && rep.inputsDeleted == 1 && after["samples"] == 1 && after["inputs"] == 1, "\(rep.text) · \(after)")
        check("maintenance: the old activity and its goal are archived and gone", rep.spansArchived == 1 && rep.goalsArchived == 1 && after["spans"] == 1 && store.goals(day: day).isEmpty && before["spans"] == 2, rep.text)
        let file = dir.appendingPathComponent("daymap-\(String(day.prefix(7))).jsonl")
        let archived = (try? String(contentsOf: file, encoding: .utf8)) ?? ""
        check("maintenance: the archive file holds the activity, its action and the goal, one JSON line each", archived.contains("\"An old stretch in morgan\"") && archived.contains("edited the readme") && archived.contains("\"Old goal\"") && archived.split(separator: "\n").count == 3, archived.prefix(300).description)
        check("maintenance: the fresh activity is untouched", store.span(fresh) != nil && !rep.text.isEmpty)
        check("maintenance: nothing to do leaves everything", store.maintain(policy: RetentionPolicy(samplesDays: 0, inputsDays: 0, archiveDays: 0), now: now, archiveTo: dir, path: ":memory:").spansArchived == 0 && store.footprint().rows["spans"] == 1)
    }

    // MARK: scopes and days

    static func scopes() {
        let (a, b) = GoldfishReport.dayBounds(Date())
        check("day bounds: 24 hours", abs((b - a) - 86400) < 3700)                              // a DST day may differ by an hour
        let sig1 = DayMapGraph.signature([]), sig2 = DayMapGraph.signature([])
        equal("signature: stable", sig1, sig2)
    }
}
