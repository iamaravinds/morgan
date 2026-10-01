import Foundation

/// Keeps personal data out of anything Morgan reads off the screen. It is applied at the OCR boundary, so nothing
/// downstream (an LLM prompt, a bubble, a log) ever sees the raw text. Names cannot be detected reliably, so the model is
/// also told never to repeat identifiers, and screen text is never stored anywhere.
enum PIIRedactor {
    /// A line containing any of these is dropped whole: the value next to the word is the secret.
    static let secretWords = ["password", "passwd", "passcode", "secret", "token", "api key", "apikey", "api_key", "private key", "ssn", "aadhaar", "aadhar",
                              "cvv", "otp", "iban", "swift code", "routing number", "account number", "acct", "salary", "credit card", "debit card", "bearer ",
                              "authorization:", "cookie:", "session id", "sessionid", "date of birth", "dob:", "passport", "licence number", "license number"]
    /// Windows Morgan never reads at all (matched as whole words in the app name + window title; settings add substrings).
    static let sensitiveWords = ["password", "passwords", "sign in", "log in", "login", "private browsing", "incognito", "bank", "banking", "paypal", "wallet",
                                 "upi", "otp", "payroll", "salary", "tax", "taxes", "insurance", "medical", "1password", "bitwarden", "keychain", "credentials",
                                 "checkout", "payment", "payments"]
    private static func rx(_ p: String) -> NSRegularExpression { try! NSRegularExpression(pattern: p, options: [.caseInsensitive]) }
    static let patterns: [(NSRegularExpression, String)] = [
        (rx(#"[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}"#), "[email]"),
        (rx(#"https?://\S+"#), "[link]"),
        (rx(#"\b(?:sk|pk|rk|ghp|gho|ghu|ghs|xox[abp]|AKIA|AIza|ya29)[A-Za-z0-9_\-]{8,}"#), "[key]"),
        (rx(#"\b(?=[A-Za-z0-9_\-]*\d)(?=[A-Za-z0-9_\-]*[A-Za-z])[A-Za-z0-9_\-]{24,}\b"#), "[key]"),        // hashes, JWT segments, tokens
        (rx(#"\b[A-Z]{5}\d{4}[A-Z]\b"#), "[id]"),                                                        // PAN
        (rx(#"\b\d{3}-\d{2}-\d{4}\b"#), "[id]"),                                                         // SSN
        (rx(#"(?<!\d)(?:\d[ \-]?){13,19}(?!\d)"#), "[card]"),                                              // 13–19 digits, grouped or not
        (rx(#"(?<!\d)\d{4}[ \-]?\d{4}[ \-]?\d{4}(?!\d)"#), "[id]"),                                       // 12-digit ids (Aadhaar)
        (rx(#"(?<![\d.])\+?(?:\d[ \-().]?){6,14}\d(?![\d.])"#), "[phone]"),                                  // any 7–15 digit run with separators
        (rx(#"\b(?:\d{1,3}\.){3}\d{1,3}\b"#), "[ip]"),
        (rx(#"(?<![\w@])@[A-Za-z0-9_.]{3,}"#), "[handle]"),
    ]
    private static let wordRules: [NSRegularExpression] = sensitiveWords.map { rx(#"\b"# + NSRegularExpression.escapedPattern(for: $0) + #"\b"#) }

    /// Mask identifiers inside one string. `keepHandles` leaves @names alone (the day map treats them as people).
    static func scrub(_ text: String, keepHandles: Bool = false) -> String {
        var s = text
        for (re, rep) in patterns where !(keepHandles && rep == "[handle]") { s = re.stringByReplacingMatches(in: s, range: NSRange(s.startIndex..., in: s), withTemplate: rep) }
        return s
    }

    /// Scrubbed, de-duplicated OCR lines, capped for a prompt. Secret-bearing and number-heavy lines are dropped whole.
    static func scrub(lines: [String], maxLines: Int = 40, maxChars: Int = 1400) -> [String] {
        var out: [String] = [], seen = Set<String>(), total = 0
        for raw in lines {
            let lower = raw.lowercased()
            if secretWords.contains(where: { lower.contains($0) }) { continue }
            let s = scrub(raw).trimmingCharacters(in: .whitespacesAndNewlines)
            guard s.count >= 3 else { continue }
            let digits = s.filter(\.isNumber).count
            if digits * 10 > s.count * 6 { continue }                                    // mostly digits: an id, a balance, a code
            guard seen.insert(s.lowercased()).inserted else { continue }
            if total + s.count > maxChars || out.count >= maxLines { break }
            out.append(s); total += s.count
        }
        return out
    }

    /// True for windows that must not be read: password managers, sign-in pages, banking, payments, private browsing,
    /// plus anything in the user's blocked list (substring match).
    static func isSensitive(app: String, title: String, blocked: [String]) -> Bool {
        let hay = (app + " " + title).lowercased()
        if blocked.contains(where: { !$0.isEmpty && hay.contains($0) }) { return true }
        let range = NSRange(hay.startIndex..., in: hay)
        return wordRules.contains { $0.firstMatch(in: hay, range: range) != nil }
    }
}
