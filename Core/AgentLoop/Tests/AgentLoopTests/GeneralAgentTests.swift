import XCTest
import StardiveProtocol
@testable import AgentLoop

final class GeneralAgentTests: XCTestCase {
    func testCompletionRequiresNewObservationAfterModelTouch() async {
        let h = Harness { $0.sequentialUtterances = true; $0.verifyModelCompletion = true }
        h.model.reply(.open(app: "Notes"), .done(summary: "Opened"))
        h.model.reply(.say(text: "Checked"), .done(summary: "Verified"))
        await h.say("افتح الملاحظات")
        await h.backToListening()
        XCTAssertEqual(h.model.requests.count, 2)
        XCTAssertFalse(h.model.requests.values[0].checkingCompletion)
        XCTAssertTrue(h.model.requests.values[1].checkingCompletion)
        XCTAssertEqual(h.phone.performed.values, [.open(app: "Notes")])
        XCTAssertEqual(h.model.requests.values[1].history.first?.action, .open(app: "Notes"))
    }

    func testFollowUpReferenceDoesNotBecomeInstructionOrHistory() async {
        let h = Harness { $0.sequentialUtterances = true; $0.recentNavigationSeconds = 60 }
        h.model.reply(.open(app: "Notes"), .done(summary: "Opened"))
        h.model.reply(.say(text: "Okay"), .done(summary: "Answered"))
        await h.say("افتح الملاحظات")
        await h.backToListening()
        await h.say("ارجع")
        await h.backToListening(2)
        let request = h.model.requests.values.last
        XCTAssertEqual(request?.instruction, "ارجع")
        XCTAssertEqual(request?.history, [])
        XCTAssertEqual(request?.recentNavigation, "Previously opened app: Notes")
    }

    func testUnrelatedCommandGetsNoPreviousContext() async {
        let h = Harness { $0.sequentialUtterances = true; $0.recentNavigationSeconds = 60 }
        h.model.reply(.open(app: "Notes"), .done(summary: "Opened"))
        h.model.reply(.say(text: "Okay"), .done(summary: "Answered"))
        await h.say("افتح الملاحظات")
        await h.backToListening()
        await h.say("افتح الحاسبة")
        await h.backToListening(2)
        XCTAssertNil(h.model.requests.values.last?.recentNavigation)
    }

    func testTargetedGesturesRejectSecureOrMissingElements() {
        let secure = ScreenElement(index: 1, kind: "SecureTextField", label: "Password", x: 10, y: 10, width: 60, height: 30)
        let screen = Observation(jpeg: nil, width: 390, height: 844, elements: [secure])
        XCTAssertNotNil(screen.problem(with: .longPress(element: 1)))
        XCTAssertNotNil(screen.problem(with: .doubleTap(element: 2)))
        XCTAssertNil(screen.problem(with: .controlCenter))
        XCTAssertEqual(ScreenTrust.asObserved.after(.controlCenter, decidedFrom: screen), .unknown)
        XCTAssertNil(FollowUpNavigation.safeAppName("123456"))
    }

    func testRoomSeatGoalUsesTwoScreensThenVerifies() async {
        let seat = ScreenElement(index: 3, kind: "Button", label: "Mic 3", x: 20, y: 100, width: 100, height: 80)
        let take = ScreenElement(index: 1, kind: "Button", label: "أخذ المايك", x: 20, y: 300, width: 100, height: 40)
        let active = ScreenElement(index: 1, kind: "StaticText", label: "Mic 3 active", x: 20, y: 100, width: 100, height: 80)
        let initial = Observation(jpeg: nil, width: 390, height: 844, elements: [seat], appBundleID: "example.room")
        let menu = Observation(jpeg: nil, width: 390, height: 844, elements: [take], appBundleID: "example.room")
        let final = Observation(jpeg: nil, width: 390, height: 844, elements: [active], appBundleID: "example.room")
        let h = Harness(screen: initial) { $0.sequentialUtterances = true; $0.verifyModelCompletion = true }
        h.phone.react { action in
            if action == .tap(element: 3) { return menu }
            if action == .tap(element: 1) { return final }
            return nil
        }
        h.model.reply(.tap(element: 3))
        h.model.reply(.tap(element: 1), .done(summary: "Mic selected"))
        h.model.reply(.done(summary: "Mic 3 active"))
        await h.say("روح مايك 3")
        await h.backToListening()
        XCTAssertEqual(h.phone.performed.values, [.tap(element: 3), .tap(element: 1)])
        XCTAssertEqual(h.model.requests.values.map(\.instruction), Array(repeating: "روح مايك 3", count: 3))
        XCTAssertEqual(h.model.requests.values.last?.observation.elements, [active])
        XCTAssertTrue(h.model.requests.values.last?.checkingCompletion == true)
    }

    func testCompletionCheckCannotRepeatRiskySend() async {
        let send = ScreenElement(index: 1, kind: "Button", label: "Send", x: 100, y: 50, width: 60, height: 40)
        let screen = Observation(jpeg: nil, width: 390, height: 844, elements: [send])
        let h = Harness(screen: screen) { $0.sequentialUtterances = true; $0.verifyModelCompletion = true; $0.confirmationSeconds = 0 }
        h.model.reply(.tap(element: 1), .done(summary: "Sent"))
        h.model.reply(.tap(element: 1), .done(summary: "Sent"))
        await h.say("ابعت الرسالة")
        await h.backToListening()
        XCTAssertEqual(h.phone.performed.values, [.tap(element: 1)])
    }

    func testControlCenterCannotBeRepeatedBlindly() async {
        let screen = Observation(jpeg: nil, width: 390, height: 844, elements: [])
        let h = Harness(screen: screen) { $0.sequentialUtterances = true }
        h.model.reply(.controlCenter)
        h.model.reply(.controlCenter)
        await h.say("وقف الفيديو")
        await h.backToListening()
        XCTAssertEqual(h.phone.performed.values, [.controlCenter])
    }
}
