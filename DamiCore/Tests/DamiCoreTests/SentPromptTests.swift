import XCTest
@testable import DamiCore

final class SentPromptTests: XCTestCase {
    func testUnchangedDictationInsideALongerPrompt() throws {
        let match = try XCTUnwrap(SentPrompt.compare(
            dictation: "Can you check the build log again?",
            prompt: "Thanks. Can you check the build log again? Then tell me."
        ))
        XCTAssertFalse(match.changed)
        XCTAssertEqual(match.coverage, 1)
        XCTAssertEqual(match.sentText, "Can you check the build log again?")
    }

    func testAWordFixedInPlace() throws {
        let match = try XCTUnwrap(SentPrompt.compare(
            dictation: "다미 앱에서 히스토리를 열어줘",
            prompt: "Dami 앱에서 히스토리를 열어줘"
        ))
        // The prompt is just the dictation, so a changed first word is taken from it.
        XCTAssertTrue(match.changed)
        XCTAssertEqual(match.sentText, "Dami 앱에서 히스토리를 열어줘")
        // With more typed text before it, the dictation's own first word is kept.
        let typedBefore = try XCTUnwrap(SentPrompt.compare(
            dictation: "다미 앱에서 히스토리를 열어줘",
            prompt: "I tried a few things first and then Dami 앱에서 히스토리를 열어줘"
        ))
        XCTAssertFalse(typedBefore.changed)
        let inner = try XCTUnwrap(SentPrompt.compare(
            dictation: "이번에는 다미 앱에서 히스토리를 열어줘",
            prompt: "이번에는 Dami 앱에서 히스토리를 열어줘"
        ))
        XCTAssertTrue(inner.changed)
        XCTAssertEqual(inner.sentText, "이번에는 Dami 앱에서 히스토리를 열어줘")
    }

    func testOnlyTheDictationsPartIsKept() throws {
        let match = try XCTUnwrap(SentPrompt.compare(
            dictation: "open the setting screen and turn it off",
            prompt: "private note before. open the settings screen and turn it off. private note after"
        ))
        XCTAssertEqual(match.sentText, "open the settings screen and turn it off.")
        XCTAssertFalse(match.sentText.contains("private"))
    }

    func testAWordDeletedAtTheEnd() throws {
        let match = try XCTUnwrap(SentPrompt.compare(dictation: "please run the tests 어", prompt: "please run the tests"))
        XCTAssertTrue(match.changed)
        XCTAssertEqual(match.sentText, "please run the tests")
    }

    func testACommonWordFarAwayDoesNotStretchTheMatch() throws {
        let match = try XCTUnwrap(SentPrompt.compare(
            dictation: "the build failed again on the release config",
            prompt: "the logs from yesterday were long and noisy and I skimmed most of them, but build failed again on the release config"
        ))
        XCTAssertFalse(match.sentText.contains("yesterday"))
        XCTAssertEqual(match.sentText, "the build failed again on the release config")
    }

    func testPunctuationAndCaseAreNotAChange() throws {
        let match = try XCTUnwrap(SentPrompt.compare(dictation: "Okay, let's go now.", prompt: "okay let's go now"))
        XCTAssertFalse(match.changed)
    }

    func testDifferentMessageSharingAFewWordsIsNoMatch() {
        XCTAssertNil(SentPrompt.compare(
            dictation: "the quick brown fox jumps over the lazy dog today",
            prompt: "the meeting is over, see you today"
        ))
    }

    func testOneWordIsNeverMatched() {
        XCTAssertNil(SentPrompt.compare(dictation: "yes", prompt: "yes"))
    }

    func testBestMatchOnlyLooksInsideTheWindow() {
        let start = Date(timeIntervalSince1970: 1_000_000)
        let prompts = [
            SentPrompt.Prompt(date: start.addingTimeInterval(-10), text: "run the tests now please"),
            SentPrompt.Prompt(date: start.addingTimeInterval(SentPrompt.window + 1), text: "run the tests now please"),
        ]
        XCTAssertNil(SentPrompt.bestMatch(dictation: "run the tests now please", at: start, prompts: prompts))
        let inside = prompts + [SentPrompt.Prompt(date: start.addingTimeInterval(30), text: "run the unit tests now please")]
        XCTAssertEqual(SentPrompt.bestMatch(dictation: "run the tests now please", at: start, prompts: inside)?.changed, true)
    }

    func testReadsTypedPromptsFromClaudeCodesLog() throws {
        let typed = #"{"type":"user","timestamp":"2026-12-21T10:00:00.123Z","message":{"role":"user","content":"hello there <system-reminder>added</system-reminder>"}}"#
        let prompt = try XCTUnwrap(SentPrompt.prompt(fromLine: Substring(typed)))
        XCTAssertEqual(prompt.text, "hello there")
        XCTAssertEqual(prompt.date.timeIntervalSince1970, 1_797_847_200.123, accuracy: 0.01)

        let list = #"{"type":"user","timestamp":"2026-12-21T10:00:00Z","message":{"content":[{"type":"text","text":"a list prompt"}]}}"#
        XCTAssertEqual(SentPrompt.prompt(fromLine: Substring(list))?.text, "a list prompt")

        let tool = #"{"type":"user","timestamp":"2026-12-21T10:00:00Z","message":{"content":[{"type":"tool_result","content":"output"}]}}"#
        XCTAssertNil(SentPrompt.prompt(fromLine: Substring(tool)))
        let meta = #"{"type":"user","isMeta":true,"timestamp":"2026-12-21T10:00:00Z","message":{"content":"caveat"}}"#
        XCTAssertNil(SentPrompt.prompt(fromLine: Substring(meta)))
        let assistant = #"{"type":"assistant","timestamp":"2026-12-21T10:00:00Z","message":{"content":"hi"}}"#
        XCTAssertNil(SentPrompt.prompt(fromLine: Substring(assistant)))
    }
}
