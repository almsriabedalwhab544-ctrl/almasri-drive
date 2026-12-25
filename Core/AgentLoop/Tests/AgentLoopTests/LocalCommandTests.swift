import XCTest
@testable import AgentLoop

final class LocalCommandTests: XCTestCase {
    func testStopCommands() {
        for utterance in ["stop", "Stop.", "STOP!", "cancel", "Cancel that", "never mind", "Nevermind.", "stop it", "Okay, stop please", "stop stop stop"] {
            XCTAssertEqual(LocalCommand(utterance: utterance), .stop, utterance)
        }
    }

    func testNavigationCommands() {
        XCTAssertEqual(LocalCommand(utterance: "Go home."), .home)
        XCTAssertEqual(LocalCommand(utterance: "home"), .home)
        XCTAssertEqual(LocalCommand(utterance: "Please go home now"), .home)
        XCTAssertEqual(LocalCommand(utterance: "Scroll down."), .scrollDown)
        XCTAssertEqual(LocalCommand(utterance: "scroll up, please"), .scrollUp)
    }

    func testArabicLocalCommands() {
        XCTAssertEqual(LocalCommand(utterance: "وقف!"), .stop)
        XCTAssertEqual(LocalCommand(utterance: "توقف"), .stop)
        XCTAssertEqual(LocalCommand(utterance: "إلغاء"), .stop)
        XCTAssertEqual(LocalCommand(utterance: "الشاشة الرئيسية"), .home)
        XCTAssertEqual(LocalCommand(utterance: "انزل لتحت"), .scrollDown)
        XCTAssertEqual(LocalCommand(utterance: "اطلع لفوق"), .scrollUp)
        XCTAssertNil(LocalCommand(utterance: "وقف المؤقت"))
        XCTAssertNil(LocalCommand(utterance: "لا توقف"))
    }

    func testJordanianCommandsFoldDialectSpellingAndWakePhrases() {
        XCTAssertEqual(LocalCommand(utterance: "يا مصري وقّف"), .stop)
        XCTAssertEqual(LocalCommand(utterance: "يا المصري درايف خلاص"), .stop)
        XCTAssertEqual(LocalCommand(utterance: "بس"), .stop)
        XCTAssertEqual(LocalCommand(utterance: "كفى"), .stop)
        XCTAssertEqual(LocalCommand(utterance: "روح عالرئيسية"), .home)
        XCTAssertEqual(LocalCommand(utterance: "رجعني للرئيسية"), .home)
        XCTAssertEqual(LocalCommand(utterance: "انزل"), .scrollDown)
        XCTAssertEqual(LocalCommand(utterance: "اطلع لفوق"), .scrollUp)
        XCTAssertNil(LocalCommand(utterance: "نزّل شوي"), "follow-up scrolling stays on the model path")
        XCTAssertNil(LocalCommand(utterance: "اطلع من التطبيق"))
    }

    func testACommandInsideALongerInstructionIsNotLocal() {
        for utterance in ["stop the timer", "cancel my alarm for tomorrow", "scroll down and tap Save", "go home and open Maps",
                          "open the Home app", "don't stop", "go back", "back", "please", ""] {
            XCTAssertNil(LocalCommand(utterance: utterance), utterance)
        }
    }
}
