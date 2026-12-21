import DamiCore
import XCTest

final class CleanupRulesTests: XCTestCase {
    func testWhichRulesApply() {
        XCTAssertEqual(CleanupRules.rules(forLanguage: "en"), [.englishFillers, .englishRepeats, .numberCorrection, .pauseEllipsis])
        XCTAssertEqual(
            CleanupRules.rules(forLanguage: "ko"),
            [.englishFillers, .englishRepeats, .numberCorrection, .koreanFillers, .koreanRepeats, .pauseEllipsis]
        )
        // Own script, no rules of its own yet: mixed sentences still get the English ones.
        for code in ["ja", "zh", "hi"] {
            XCTAssertEqual(
                CleanupRules.rules(forLanguage: code), [.englishFillers, .englishRepeats, .numberCorrection, .pauseEllipsis], code
            )
        }
        // German "er" means "he", Portuguese "um" means "a": only the punctuation rule.
        for code in ["es", "fr", "de", "pt", "vi"] {
            XCTAssertEqual(CleanupRules.rules(forLanguage: code), [.pauseEllipsis], code)
        }
        XCTAssertEqual(CleanupRules.rules(forLanguage: "ru"), [.pauseEllipsis], "A language Whisper's own detection returned")
    }

    func testReportsOnlyRulesThatChangedSomething() {
        XCTAssertEqual(CleanupRules.apply(to: "All good.", language: "en").applied, [])
        XCTAssertEqual(CleanupRules.apply(to: "Um, the the report", language: "en").applied, [.englishFillers, .englishRepeats])
    }

    func testOnlyAFillerLeavesNothing() {
        XCTAssertEqual(CleanupRules.apply(to: "Um.", language: "en").text, "")
        XCTAssertEqual(CleanupRules.apply(to: "음...", language: "ko").text, "")
    }

    func testPauseMarks() {
        let cases: [(String, String, String)] = [
            ("그래서... 내일 하자", "그래서 내일 하자", "ko"),
            ("그래서… 내일 하자", "그래서 내일 하자", "ko"),
            ("그래서 ... 내일 하자", "그래서 내일 하자", "ko"),
            ("이거 Supabase... migration은 내일", "이거 Supabase migration은 내일", "ko"),
            ("내일 하자...", "내일 하자.", "ko"),
            ("내일 하자... ", "내일 하자.", "ko"),
            ("뭐지...?", "뭐지?", "ko"),
            ("좋아?... 그럼 가자", "좋아? 그럼 가자", "ko"),
            ("...그래서 내일", "그래서 내일", "ko"),
            ("첫 줄...\n둘째 줄", "첫 줄.\n둘째 줄", "ko"),
            ("I think... we should go", "I think we should go", "en"),
            ("I think... I should go", "I think I should go", "en"),
            ("Okay... So we go.", "Okay. So we go.", "en"),
            ("wait....... what", "wait what", "en"),
            ("Bueno... vamos", "Bueno vamos", "es"),
        ]
        for (input, expected, language) in cases {
            XCTAssertEqual(CleanupRules.apply(to: input, language: language).text, expected, input)
        }
        XCTAssertEqual(CleanupRules.apply(to: "내일 하자...", language: "ko").applied, [.pauseEllipsis])
    }

    func testPauseMarksLeftAlone() {
        for input in ["pages 1...5", "a..b range", "src/../lib", "Version 1.2.3 is out.", "Range 1…5"] {
            XCTAssertEqual(CleanupRules.apply(to: input, language: "en").text, input)
        }
        // Raw mode keeps everything.
        XCTAssertEqual(TextPipeline.process(raw: "그래서... 내일", mode: .raw, language: "ko", rules: []).final, "그래서... 내일")
    }

    func testRepairTouchesNothingElse() {
        XCTAssertEqual(CleanupRules.apply(to: "keep  two  spaces, uh, here", language: "en").text, "keep  two  spaces here")
    }
}

/// `bench/cleanup_cases.tsv` is the contract for the rules: every must_keep case comes through unchanged.
final class CleanupEvalTests: XCTestCase {
    private func results() throws -> [CleanupEval.Result] {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let tsv = try String(contentsOf: root.appendingPathComponent("bench/cleanup_cases.tsv"), encoding: .utf8)
        return CleanupEval.run(CleanupEval.parse(tsv))
    }

    func testEveryMustKeepCaseIsUnchanged() throws {
        let keep = try results().filter { $0.testCase.category == "must_keep" }
        XCTAssertGreaterThanOrEqual(keep.count, 30)
        for result in keep where !result.passed {
            XCTFail("\(result.testCase.id): \(result.testCase.input) → \(result.output)")
        }
    }

    func testEveryMustFixCaseNotLeftByDesignIsFixed() throws {
        let fix = try results().filter { $0.testCase.category == "must_fix" && !$0.isDeliberatelyUnfixed }
        XCTAssertFalse(fix.isEmpty)
        for result in fix where !result.passed {
            XCTFail("\(result.testCase.id): \(result.testCase.input) → \(result.output), expected \(result.testCase.expectedLight)")
        }
    }
}
