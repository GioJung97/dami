import Foundation

/// Learning from fixes with no approval step (v1.2 M3, steps 2 and 3). A fix becomes a replacement only when it looks like a word
/// Whisper misheard, not a change of mind, and when the user's own history doesn't contradict it: a dictation the user sent or kept
/// with the same words unchanged shows the words were right there.
public enum LearnedFix {
    /// One changed run of words in a fix.
    public struct Candidate: Equatable, Hashable, Sendable {
        public let find: String
        public let replace: String
        /// The words just before and after the change in the dictation, for a rule bound to them.
        public let previous: String?
        public let next: String?
    }

    public enum Decision: Equatable, Sendable {
        /// Learn it: a replacement from `find` to `replace`, which include the neighbouring word when the plain words were right
        /// elsewhere.
        case apply(find: String, replace: String)
        /// Plausible, but seen once and within one script: a wording change looks the same. Wait for it to repeat.
        case wait
        /// The history contradicts it, even with a neighbouring word.
        case reject
    }

    /// Similarity of how two spellings sound, from 0 to 1, under which a change is taken as a change of mind (owner, 2026-12-21).
    public static let soundAlikeAt = 0.5
    /// Times a change within one script must be seen before it's learned.
    public static let repeatsWithinScript = 2

    /// The word-level changes in a fix that could be misheard words: a few words replaced by others that sound alike.
    public static func candidates(before: String, after: String) -> [Candidate] {
        let old = SentPrompt.words(before), new = SentPrompt.words(after)
        let pairs = SentPrompt.commonSubsequence(old.map(SentPrompt.bare), new.map(SentPrompt.bare))
        var result: [Candidate] = []
        var i = 0, j = 0
        for pair in pairs + [(a: old.count, b: new.count)] {
            let removed = Array(old[i..<pair.a]), added = Array(new[j..<pair.b])
            if let candidate = candidate(removed: removed, added: added,
                                         previous: i > 0 ? old[i - 1] : nil,
                                         next: pair.a < old.count ? old[pair.a] : nil) {
                result.append(candidate)
            }
            i = pair.a + 1
            j = pair.b + 1
        }
        return result
    }

    private static func candidate(removed: [String], added: [String], previous: String?, next: String?) -> Candidate? {
        guard !removed.isEmpty, !added.isEmpty,
              removed.count <= FixSuggestion.maxWords, added.count <= FixSuggestion.maxWords,
              let pair = FixSuggestion.from(before: removed.joined(separator: " "), after: added.joined(separator: " ")),
              soundSimilarity(pair.find, pair.replace) >= soundAlikeAt else { return nil }
        return Candidate(find: pair.find, replace: pair.replace, previous: previous.map(trimmed), next: next.map(trimmed))
    }

    private static func trimmed(_ word: String) -> String { word.trimmingCharacters(in: .punctuationCharacters) }

    /// Whether the change crosses scripts or involves Latin letters: a term ("다미" → "Dami", "cloud" → "Claude"), the kind of
    /// word Whisper gets wrong. A change within Hangul may as well be the user rewording.
    public static func isTerm(_ candidate: Candidate) -> Bool {
        candidate.find.range(of: "[A-Za-z]", options: .regularExpression) != nil
            || candidate.replace.range(of: "[A-Za-z]", options: .regularExpression) != nil
    }

    /// - Parameters:
    ///   - seen: how many fixes contained this change.
    ///   - correctTexts: texts the user sent, kept or fixed, other than the fix it came from. Words in them were right.
    public static func decide(_ candidate: Candidate, seen: Int, correctTexts: [String]) -> Decision {
        let conflicts = correctTexts.filter { !ReplacementEngine.matchedWords(candidate.find, in: $0).isEmpty }
        if conflicts.isEmpty {
            return isTerm(candidate) || seen >= repeatsWithinScript ? .apply(find: candidate.find, replace: candidate.replace) : .wait
        }
        // Right elsewhere: only learn it next to the word it was fixed beside, if that never appears in a correct text.
        for (find, replace) in bound(candidate) {
            if correctTexts.allSatisfy({ ReplacementEngine.matchedWords(find, in: $0).isEmpty }) {
                return isTerm(candidate) || seen >= repeatsWithinScript ? .apply(find: find, replace: replace) : .wait
            }
        }
        return .reject
    }

    private static func bound(_ candidate: Candidate) -> [(String, String)] {
        var options: [(String, String)] = []
        if let previous = candidate.previous, !previous.isEmpty {
            options.append(("\(previous) \(candidate.find)", "\(previous) \(candidate.replace)"))
        }
        if let next = candidate.next, !next.isEmpty {
            options.append(("\(candidate.find) \(next)", "\(candidate.replace) \(next)"))
        }
        return options
    }

    // MARK: Sound

    /// How alike two spellings sound, 0 to 1: both romanized (Hangul by its letters), then compared letter by letter.
    public static func soundSimilarity(_ a: String, _ b: String) -> Double {
        let x = Array(soundKey(romanized(a))), y = Array(soundKey(romanized(b)))
        guard !x.isEmpty, !y.isEmpty else { return 0 }
        let common = SentPrompt.commonSubsequence(x.map(String.init), y.map(String.init)).count
        return 2 * Double(common) / Double(x.count + y.count)
    }

    private static let initials = ["g", "kk", "n", "d", "tt", "r", "m", "b", "pp", "s", "ss", "", "j", "jj", "ch", "k", "t", "p", "h"]
    private static let vowels = ["a", "ae", "ya", "yae", "eo", "e", "yeo", "ye", "o", "wa", "wae", "oe", "yo", "u", "wo", "we", "wi",
                                 "yu", "eu", "ui", "i"]
    private static let finals = ["", "k", "k", "k", "n", "n", "n", "t", "l", "k", "m", "l", "l", "l", "p", "l", "m", "p", "p", "t", "t",
                                 "ng", "t", "t", "k", "t", "p", "t"]

    /// Evens out how English sounds are spelled in Hangul: no f, v, z or th; an "eu" (ㅡ) added between consonants, as in
    /// 클로드 for Claude; doubled letters.
    static func soundKey(_ text: String) -> String {
        var key = text
        for (from, to) in [("eu", ""), ("ph", "p"), ("th", "t"), ("c", "k"), ("q", "k"), ("x", "ks"), ("f", "p"), ("v", "b"), ("z", "j")] {
            key = key.replacingOccurrences(of: from, with: to)
        }
        var out = ""
        for ch in key where ch != out.last { out.append(ch) }
        return out
    }

    /// Lowercase letters and digits; Hangul syllables in Revised Romanization, roughly.
    static func romanized(_ text: String) -> String {
        var out = ""
        for scalar in text.lowercased().precomposedStringWithCanonicalMapping.unicodeScalars {
            let k = Int(scalar.value) - 0xAC00
            if k >= 0, k < 11172 {
                out += initials[k / 588] + vowels[(k % 588) / 28] + finals[k % 28]
            } else if CharacterSet.alphanumerics.contains(scalar), scalar.isASCII {
                out.unicodeScalars.append(scalar)
            }
        }
        return out
    }
}
