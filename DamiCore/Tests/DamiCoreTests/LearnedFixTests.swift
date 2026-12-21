import XCTest
@testable import DamiCore

final class LearnedFixTests: XCTestCase {
    func testRomanizedHangulSoundsLikeTheEnglishWord() {
        XCTAssertEqual(LearnedFix.romanized("다미"), "dami")
        XCTAssertGreaterThanOrEqual(LearnedFix.soundSimilarity("다미", "Dami"), 0.99)
        XCTAssertGreaterThanOrEqual(LearnedFix.soundSimilarity("클로드", "Claude"), LearnedFix.soundAlikeAt)
        XCTAssertLessThan(LearnedFix.soundSimilarity("회의", "프레젠테이션"), LearnedFix.soundAlikeAt)
    }

    func testAMisheardTermIsACandidate() {
        let found = LearnedFix.candidates(before: "오늘 다미 앱에서 확인해줘", after: "오늘 Dami 앱에서 확인해줘")
        XCTAssertEqual(found.map(\.find), ["다미"])
        XCTAssertEqual(found.first?.replace, "Dami")
        XCTAssertEqual(found.first?.previous, "오늘")
        XCTAssertEqual(found.first?.next, "앱에서")
    }

    func testAChangeOfMindIsNotACandidate() {
        XCTAssertTrue(LearnedFix.candidates(before: "내일 회의 자료 보내줘", after: "내일 발표 자료 보내줘").isEmpty)
        XCTAssertTrue(LearnedFix.candidates(before: "send it today", after: "send it next week please").isEmpty)
    }

    func testDeletionsAndAdditionsAreNotCandidates() {
        XCTAssertTrue(LearnedFix.candidates(before: "어 그러니까 이거 해줘", after: "그러니까 이거 해줘").isEmpty)
        XCTAssertTrue(LearnedFix.candidates(before: "이거 해줘", after: "이거 지금 해줘").isEmpty)
    }

    func testSeveralChangesInOneFix() {
        let found = LearnedFix.candidates(before: "다미 에서 클로드 코드 열어", after: "Dami 에서 Claude Code 열어")
        XCTAssertEqual(found.count, 2)
    }

    func testATermIsLearnedAtOnce() {
        let candidate = LearnedFix.candidates(before: "오늘 다미 앱에서", after: "오늘 Dami 앱에서")[0]
        XCTAssertEqual(LearnedFix.decide(candidate, seen: 1, correctTexts: ["다른 말"]), .apply(find: "다미", replace: "Dami"))
    }

    func testAChangeWithinHangulWaitsForARepeat() {
        let candidate = LearnedFix.Candidate(find: "담이", replace: "다미", previous: nil, next: nil)
        XCTAssertEqual(LearnedFix.decide(candidate, seen: 1, correctTexts: []), .wait)
        XCTAssertEqual(LearnedFix.decide(candidate, seen: 2, correctTexts: []), .apply(find: "담이", replace: "다미"))
    }

    func testRightElsewhereIsBoundToTheNeighbouringWord() {
        let candidate = LearnedFix.Candidate(find: "cloud", replace: "Claude", previous: "open", next: "code")
        // "cloud" was right in a dictation the user sent unchanged, so the plain rule would break it.
        let decision = LearnedFix.decide(candidate, seen: 1, correctTexts: ["upload it to the cloud tonight"])
        XCTAssertEqual(decision, .apply(find: "open cloud", replace: "open Claude"))
    }

    func testRightElsewhereEvenWithTheNeighbourIsRejected() {
        let candidate = LearnedFix.Candidate(find: "cloud", replace: "Claude", previous: "the", next: nil)
        XCTAssertEqual(LearnedFix.decide(candidate, seen: 3, correctTexts: ["it's in the cloud"]), .reject)
    }
}
