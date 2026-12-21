import Foundation

/// Learning from what was finally sent (v1.2 M3, step 1). A dictation pasted into Claude Code is often fixed in place before it is
/// sent, and Claude Code keeps every sent prompt. Comparing the two gives the user's fix with no extra step. Only the dictation's own
/// part of the prompt is ever kept.
public enum SentPrompt {
    /// A prompt can be sent this long after the paste and still count.
    public static let window: TimeInterval = 15 * 60
    /// Share of the dictation's words that must appear, in order, in the prompt.
    public static let minCoverage = 0.5
    /// Above this many word pairs to compare, a prompt is skipped: a pasted log, not a dictation.
    static let maxCells = 12_000_000
    /// Words at the start or end of a dictation that may be taken as changed when nothing lines them up.
    static let maxEdgeWords = 3
    /// Extra prompt words between two lined-up words, past which the outer one is a stray match.
    static let maxStrayGap = 5

    public struct Prompt: Equatable, Sendable {
        public let date: Date
        public let text: String
        public init(date: Date, text: String) {
            self.date = date
            self.text = text
        }
    }

    public struct Match: Equatable, Sendable {
        /// Share of the dictation's words found in the prompt.
        public let coverage: Double
        /// The dictation as sent: its own words, with the part between the first and last matched word taken from the prompt.
        public let sentText: String
        /// Whether any word differs from the dictation.
        public let changed: Bool
    }

    // MARK: Claude Code's log

    /// The prompt a line of a Claude Code session file (`~/.claude/projects/*/*.jsonl`) records, if it is one the user typed or
    /// sent: not a tool result, not text Claude Code added itself.
    public static func prompt(fromLine line: Substring) -> Prompt? {
        // Most lines are the assistant's or tool output; skip them before parsing.
        guard line.contains("\"type\":\"user\"") else { return nil }
        guard let object = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
              object["type"] as? String == "user",
              object["isMeta"] as? Bool != true, object["isSidechain"] as? Bool != true,
              let stamp = object["timestamp"] as? String, let date = parseDate(stamp),
              let message = object["message"] as? [String: Any] else { return nil }
        var parts: [String] = []
        if let text = message["content"] as? String {
            parts = [text]
        } else if let items = message["content"] as? [[String: Any]] {
            parts = items.compactMap { $0["type"] as? String == "text" ? $0["text"] as? String : nil }
        }
        let text = strippingTags(parts.joined(separator: " ")).trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? nil : Prompt(date: date, text: text)
    }

    /// Claude Code wraps what it adds (reminders, commands, pasted blocks) in tags; that isn't what the user typed.
    static func strippingTags(_ text: String) -> String {
        text.replacingOccurrences(of: "<([a-z][a-z_-]*)[^>]*>.*?</\\1>", with: " ", options: [.regularExpression])
    }

    private static func parseDate(_ text: String) -> Date? {
        let withFraction = ISO8601DateFormatter()
        withFraction.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return withFraction.date(from: text) ?? ISO8601DateFormatter().date(from: text)
    }

    // MARK: Matching

    /// The prompt sent within `window` after the dictation that contains most of it, compared with it. Nil when none does.
    public static func bestMatch(dictation: String, at date: Date, prompts: [Prompt]) -> Match? {
        prompts
            .filter { $0.date >= date && $0.date <= date.addingTimeInterval(window) }
            .compactMap { compare(dictation: dictation, prompt: $0.text) }
            .max { $0.coverage < $1.coverage }
    }

    /// Lines up the dictation's words with the prompt's. Nil when too few of them are there to be sure it's the same text.
    public static func compare(dictation: String, prompt: String) -> Match? {
        let a = words(dictation)
        let b = words(prompt)
        guard a.count >= 2, !b.isEmpty, a.count * b.count <= maxCells else { return nil }
        let pairs = trimmingStrays(commonSubsequence(a.map(bare), b.map(bare)))
        guard pairs.count >= 2 else { return nil }
        let coverage = Double(pairs.count) / Double(a.count)
        guard coverage >= minCoverage, let first = pairs.first, let last = pairs.last else { return nil }
        let middle = b[first.b...last.b]
        // The words the user typed between two dictated ones can't be told from the dictation itself, but a long run of them is a
        // different message that happens to share words.
        guard middle.count <= (last.a - first.a + 1) * 2 + 5 else { return nil }
        // A word changed at either end has nothing on its far side to line up with. When the prompt starts (or ends) right there,
        // with no room for other typed text, the prompt's words are taken; otherwise the dictation's own are kept.
        let head = Array(a[..<first.a]), tail = Array(a[(last.a + 1)...])
        let promptHead = Array(b[..<first.b]), promptTail = Array(b[(last.b + 1)...])
        let sentHead = !head.isEmpty && head.count <= maxEdgeWords && promptHead.count <= head.count + 2 ? promptHead : head
        let sentTail = !tail.isEmpty && tail.count <= maxEdgeWords && promptTail.count <= tail.count + 2 ? promptTail : tail
        let sent = sentHead + Array(middle) + sentTail
        let changed = sent.map(bare) != a.map(bare)
        return Match(coverage: coverage, sentText: sent.joined(separator: " "), changed: changed)
    }

    static func words(_ text: String) -> [String] {
        text.precomposedStringWithCanonicalMapping.split(whereSeparator: \.isWhitespace).map(String.init)
    }

    /// Case and the punctuation around a word don't count as a change: Claude Code is sent as typed, and Dami's cleanup may
    /// differ from the user's in commas.
    static func bare(_ word: String) -> String {
        word.trimmingCharacters(in: .punctuationCharacters.union(.symbols)).lowercased()
    }

    /// A common word ("the", "이") can line up far away in the prompt, at either end. Those pairs are dropped while the gap they
    /// leave in the prompt is much wider than in the dictation, so the dictation's part isn't stretched over typed text.
    static func trimmingStrays(_ pairs: [(a: Int, b: Int)]) -> [(a: Int, b: Int)] {
        var pairs = pairs[...]
        func stray(_ x: (a: Int, b: Int), _ y: (a: Int, b: Int)) -> Bool { (y.b - x.b) - (y.a - x.a) > maxStrayGap }
        while pairs.count > 2, stray(pairs[pairs.startIndex], pairs[pairs.startIndex + 1]) { pairs.removeFirst() }
        while pairs.count > 2, stray(pairs[pairs.endIndex - 2], pairs[pairs.endIndex - 1]) { pairs.removeLast() }
        return Array(pairs)
    }

    /// Longest common subsequence of words, as index pairs in order. Ties keep the earliest words of the prompt.
    static func commonSubsequence(_ a: [String], _ b: [String]) -> [(a: Int, b: Int)] {
        let n = a.count, m = b.count
        let width = m + 1
        var table = [Int32](repeating: 0, count: (n + 1) * width)
        for i in stride(from: n - 1, through: 0, by: -1) {
            for j in stride(from: m - 1, through: 0, by: -1) {
                table[i * width + j] = a[i] == b[j] && !a[i].isEmpty
                    ? table[(i + 1) * width + j + 1] + 1
                    : max(table[(i + 1) * width + j], table[i * width + j + 1])
            }
        }
        var pairs: [(a: Int, b: Int)] = []
        var i = 0, j = 0
        while i < n, j < m {
            if a[i] == b[j], !a[i].isEmpty, table[i * width + j] == table[(i + 1) * width + j + 1] + 1 {
                pairs.append((i, j))
                i += 1
                j += 1
            } else if table[(i + 1) * width + j] >= table[i * width + j + 1] {
                i += 1
            } else {
                j += 1
            }
        }
        return pairs
    }
}
