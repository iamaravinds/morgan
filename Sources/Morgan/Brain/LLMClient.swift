import Foundation

enum LLMError: LocalizedError {
    case notConfigured
    case missingKey
    case badURL
    case http(Int, String)
    case badResponse(String)
    case refused

    var errorDescription: String? {
        switch self {
        case .notConfigured: return "No LLM configured."
        case .missingKey: return "API key missing (Settings → Brain)."
        case .badURL: return "Base URL is invalid."
        case .http(let code, let body): return "HTTP \(code): \(body.prefix(140))"
        case .badResponse(let s): return "Unexpected response: \(s.prefix(140))"
        case .refused: return "The model declined to answer that."
        }
    }
}

struct LLMConfig {
    var provider: String      // openai | anthropic | off
    var baseURL: String
    var apiKey: String
    var model: String
    var maxTokens: Int
    var temperature: Double
}

/// Minimal raw-HTTP client. `openai` covers any OpenAI-compatible server
/// (Ollama, LM Studio, Groq, OpenRouter, Gemini's compat endpoint, ...). `anthropic` hits the Messages API.
struct LLMClient {
    /// Why the last Anthropic reply stopped ("end_turn", "max_tokens", …) and the budget it was given, for diagnosis.
    nonisolated(unsafe) static var lastStop = ""
    nonisolated(unsafe) static var lastMaxTokens = 0
    func chat(config: LLMConfig, system: String, turns: [ChatTurn]) async throws -> String {
        switch config.provider {
        case "openai": return try await openAI(config, system: system, turns: turns)
        case "anthropic": return try await anthropic(config, system: system, turns: turns)
        case "gemini": return try await gemini(config, system: system, turns: turns)
        default: throw LLMError.notConfigured
        }
    }

    private func openAI(_ c: LLMConfig, system: String, turns: [ChatTurn]) async throws -> String {
        var base = c.baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        while base.hasSuffix("/") { base.removeLast() }
        guard let url = URL(string: base + "/chat/completions") else { throw LLMError.badURL }
        var messages: [[String: Any]] = [["role": "system", "content": system]]
        for t in turns { messages.append(["role": t.role, "content": t.content]) }
        var body: [String: Any] = [
            "model": c.model,
            "messages": messages,
            "max_tokens": c.maxTokens,
            "temperature": c.temperature,
            "stream": false,
        ]
        // Gemini 3.x thinks before answering and its thinking tokens count against max_tokens; keep it short for chat.
        if base.contains("googleapis.com") { body["reasoning_effort"] = "low" }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 60
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if !c.apiKey.isEmpty { req.setValue("Bearer \(c.apiKey)", forHTTPHeaderField: "Authorization") }
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, resp) = try await URLSession.shared.data(for: req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        let text = String(data: data, encoding: .utf8) ?? ""
        guard (200..<300).contains(code) else { throw LLMError.http(code, text) }
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = obj["choices"] as? [[String: Any]],
              let msg = choices.first?["message"] as? [String: Any] else { throw LLMError.badResponse(text) }
        if let u = obj["usage"] as? [String: Any] { LLMUsage.record(model: c.model, input: (u["prompt_tokens"] as? Int) ?? 0, output: (u["completion_tokens"] as? Int) ?? 0) }
        if let content = msg["content"] as? String { return clean(content) }
        // some servers return content parts
        if let parts = msg["content"] as? [[String: Any]] {
            return clean(parts.compactMap { $0["text"] as? String }.joined())
        }
        throw LLMError.badResponse(text)
    }

    private func anthropic(_ c: LLMConfig, system: String, turns: [ChatTurn]) async throws -> String {
        guard !c.apiKey.isEmpty else { throw LLMError.missingKey }
        var base = c.baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        if base.isEmpty || !base.contains("anthropic") { base = "https://api.anthropic.com" }
        while base.hasSuffix("/") { base.removeLast() }
        guard let url = URL(string: base + "/v1/messages") else { throw LLMError.badURL }
        // Messages API requires alternating user/assistant, starting with user.
        var messages: [[String: Any]] = []
        for t in turns {
            if let last = messages.last, (last["role"] as? String) == t.role {
                // merge consecutive same-role turns
                let merged = ((last["content"] as? String) ?? "") + "\n" + t.content
                messages[messages.count - 1] = ["role": t.role, "content": merged]
            } else {
                messages.append(["role": t.role, "content": t.content])
            }
        }
        while let first = messages.first, (first["role"] as? String) != "user" { messages.removeFirst() }
        let body: [String: Any] = [
            "model": c.model,
            "max_tokens": c.maxTokens,
            "system": system,
            "messages": messages,
        ]
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = max(90, Double(c.maxTokens) / 30)                 // a long answer takes long; the planner asks for thousands of tokens
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(c.apiKey, forHTTPHeaderField: "x-api-key")
        req.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, resp) = try await URLSession.shared.data(for: req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        let text = String(data: data, encoding: .utf8) ?? ""
        guard (200..<300).contains(code) else { throw LLMError.http(code, text) }
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw LLMError.badResponse(text) }
        if (obj["stop_reason"] as? String) == "refusal" { throw LLMError.refused }
        LLMClient.lastStop = (obj["stop_reason"] as? String) ?? ""; LLMClient.lastMaxTokens = c.maxTokens
        if let u = obj["usage"] as? [String: Any] {
            LLMUsage.record(model: (obj["model"] as? String) ?? c.model, input: (u["input_tokens"] as? Int) ?? 0, output: (u["output_tokens"] as? Int) ?? 0,
                            cacheRead: (u["cache_read_input_tokens"] as? Int) ?? 0, cacheWrite: (u["cache_creation_input_tokens"] as? Int) ?? 0, headers: (resp as? HTTPURLResponse)?.allHeaderFields)
        }
        guard let content = obj["content"] as? [[String: Any]] else { throw LLMError.badResponse(text) }
        let out = content.filter { ($0["type"] as? String) == "text" }.compactMap { $0["text"] as? String }.joined()
        if out.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { throw LLMError.badResponse("empty reply (stop_reason \((obj["stop_reason"] as? String) ?? "?"), blocks: \(content.map { ($0["type"] as? String) ?? "?" }.joined(separator: ",")))") }
        return clean(out)
    }

    /// Native Gemini API (generateContent). More robust than the OpenAI-compatible layer for 3.x thinking models:
    /// every text part is joined, thought parts skipped, thinking kept short.
    private func gemini(_ c: LLMConfig, system: String, turns: [ChatTurn]) async throws -> String {
        guard !c.apiKey.isEmpty else { throw LLMError.missingKey }
        var base = c.baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        if base.isEmpty || !base.contains("googleapis") { base = "https://generativelanguage.googleapis.com/v1beta" }
        while base.hasSuffix("/") { base.removeLast() }
        if base.hasSuffix("/openai") { base.removeLast(7) }
        guard let url = URL(string: "\(base)/models/\(c.model):generateContent") else { throw LLMError.badURL }
        var contents: [[String: Any]] = []
        for t in turns {
            let role = t.role == "assistant" ? "model" : "user"
            if let last = contents.last, (last["role"] as? String) == role, var parts = last["parts"] as? [[String: Any]] {
                parts.append(["text": t.content]); contents[contents.count - 1]["parts"] = parts
            } else {
                contents.append(["role": role, "parts": [["text": t.content]]])
            }
        }
        var gen: [String: Any] = ["maxOutputTokens": c.maxTokens, "temperature": c.temperature]
        if c.model.hasPrefix("gemini-3") { gen["thinkingConfig"] = ["thinkingLevel": "low"] }
        let body: [String: Any] = ["system_instruction": ["parts": [["text": system]]], "contents": contents, "generationConfig": gen]
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 60
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(c.apiKey, forHTTPHeaderField: "x-goog-api-key")
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        // Gemini free tier throws transient 429/503 "high demand" errors: retry twice with a short back-off.
        var data = Data(), code = 0
        for attempt in 0..<3 {
            let (d, resp) = try await URLSession.shared.data(for: req)
            data = d; code = (resp as? HTTPURLResponse)?.statusCode ?? 0
            if code != 429 && code != 503 { break }
            if attempt < 2 { try? await Task.sleep(nanoseconds: UInt64(1_200_000_000 * (attempt + 1))) }
        }
        let text = String(data: data, encoding: .utf8) ?? ""
        guard (200..<300).contains(code) else { throw LLMError.http(code, text) }
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let cands = obj["candidates"] as? [[String: Any]], let first = cands.first,
              let content = first["content"] as? [String: Any], let parts = content["parts"] as? [[String: Any]] else {
            throw LLMError.badResponse(text)
        }
        if (first["finishReason"] as? String) == "SAFETY" { throw LLMError.refused }
        if let u = obj["usageMetadata"] as? [String: Any] { LLMUsage.record(model: c.model, input: (u["promptTokenCount"] as? Int) ?? 0, output: ((u["candidatesTokenCount"] as? Int) ?? 0) + ((u["thoughtsTokenCount"] as? Int) ?? 0)) }
        let out = parts.filter { ($0["thought"] as? Bool) != true }.compactMap { $0["text"] as? String }.joined()
        return clean(out)
    }

    private func clean(_ s: String) -> String {
        var out = s.trimmingCharacters(in: .whitespacesAndNewlines)
        // strip <think>…</think> blocks some local models emit
        out = out.replacingOccurrences(of: "(?s)<think>.*?</think>", with: "", options: .regularExpression)
        out = out.replacingOccurrences(of: "\\*\\*", with: "", options: .regularExpression)
        return out.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
