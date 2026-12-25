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
        XCTAssertEqual(screen.problem(with: .longPress(element: 1)), "there is no safe visible element to hold")
        XCTAssertEqual(screen.problem(with: .doubleTap(element: 2)), "there is no safe visible element to double-tap")
        XCTAssertNil(screen.problem(with: .controlCenter))
        XCTAssertEqual(ScreenTrust.asObserved.after(.controlCenter, decidedFrom: screen), .unknown)
        XCTAssertNil(FollowUpNavigation.safeAppName("123456"))
    }

    func testWhatsAppConversationRequiresEnteringTheChat() async {
        let waHome = Screens.screen(app: "net.whatsapp.WhatsApp", [
            ScreenElement(index: 1, kind: "SearchField", label: "Search", x: 20, y: 60, width: 380, height: 36),
            ScreenElement(index: 2, kind: "Cell", label: "Ali Hassan", x: 20, y: 120, width: 380, height: 60),
        ])
        let waResults = Screens.screen(app: "net.whatsapp.WhatsApp", keyboardVisible: true, [
            ScreenElement(index: 1, kind: "StaticText", label: "Search results", x: 20, y: 60, width: 380, height: 30),
            ScreenElement(index: 2, kind: "Cell", label: "Ali Hassan", x: 20, y: 120, width: 380, height: 60),
        ])
        let waChat = Screens.screen(app: "net.whatsapp.WhatsApp", [
            ScreenElement(index: 1, kind: "StaticText", label: "Ali Hassan", x: 20, y: 50, width: 200, height: 30),
            ScreenElement(index: 2, kind: "TextField", label: "Message", x: 20, y: 860, width: 300, height: 36),
        ])
        let h = Harness(screen: Screens.home) { $0.sequentialUtterances = true; $0.verifyModelCompletion = true }
        h.phone.react { action in
            switch action {
            case .open(let app) where app == "WhatsApp": return waHome
            case .tap(let index) where index == 1: return waResults
            case .type(let text) where text == "علي": return waResults
            case .tap(let index) where index == 2: return waChat
            default: return nil
            }
        }
        h.model.reply(.open(app: "WhatsApp"), .done(summary: "Opened WhatsApp"))
        h.model.reply(.tap(element: 1), .type(text: "علي"))
        h.model.reply(.tap(element: 2), .done(summary: "Opened WhatsApp chat"))
        h.model.reply(.done(summary: "Opened Ali Hassan chat"))

        await h.say("افتح محادثة علي حسن على واتساب")
        await h.backToListening()

        XCTAssertEqual(h.phone.performed.values, [.open(app: "WhatsApp"), .tap(element: 1), .type(text: "علي"), .tap(element: 2)])
        XCTAssertEqual(h.model.requests.count, 4)
        XCTAssertTrue(h.model.requests.values[1].checkingCompletion)
        XCTAssertEqual(h.model.requests.values[1].observation.appBundleID, "net.whatsapp.WhatsApp")
        XCTAssertTrue(h.model.requests.values[2].checkingCompletion)
        XCTAssertTrue(h.model.requests.values[3].checkingCompletion)
        XCTAssertEqual(h.model.requests.values[3].instruction, "افتح محادثة علي حسن على واتساب")
        XCTAssertEqual(h.model.requests.values[3].observation.elements.map(\.label), ["Ali Hassan", "Message"],
                       "completion is checked on the actual conversation screen")
        XCTAssertTrue(h.statusLines.contains("done Done|Opened Ali Hassan chat"))
    }

    func testNumericChatMessageIsTypedAndSentOnce() async {
        let chat = Screens.screen(app: "net.whatsapp.WhatsApp", keyboardVisible: true, [
            ScreenElement(index: 1, kind: "TextField", label: "Message", identifier: "messageBodyField", x: 20, y: 860, width: 300, height: 36),
            ScreenElement(index: 2, kind: "Button", label: "Send", identifier: "sendButton", x: 340, y: 860, width: 60, height: 36),
        ])
        let sent = Screens.screen(app: "net.whatsapp.WhatsApp", keyboardVisible: true, [
            ScreenElement(index: 1, kind: "TextField", label: "Message", identifier: "messageBodyField", x: 20, y: 860, width: 300, height: 36),
            ScreenElement(index: 2, kind: "Button", label: "Send", identifier: "sendButton", x: 340, y: 860, width: 60, height: 36),
            ScreenElement(index: 3, kind: "StaticText", label: "1990", identifier: "sentBubble", x: 200, y: 700, width: 100, height: 30),
        ])
        let h = Harness(screen: chat) {
            $0.sequentialUtterances = true
            $0.verifyModelCompletion = true
            $0.confirmationSeconds = 0
        }
        h.phone.react { $0 == .tap(element: 2) ? sent : nil }
        h.model.reply(.tap(element: 1), .type(text: "1990"))
        h.model.reply(.tap(element: 2), .done(summary: "Sent 1990"))
        h.model.reply(.done(summary: "Sent 1990"))

        await h.say("اكتب رقم 1990")
        await h.backToListening()

        XCTAssertEqual(h.phone.performed.values, [.tap(element: 1), .type(text: "1990"), .tap(element: 2)])
        XCTAssertEqual(h.model.requests.count, 3)
        XCTAssertTrue(h.model.requests.values[2].checkingCompletion)
        XCTAssertTrue(h.model.requests.values[2].observation.elements.contains { $0.label == "1990" },
                      "the sent bubble is on screen before completion is accepted")
        XCTAssertEqual(h.statusLines.filter { $0.hasPrefix("done ") }, ["done Done|Sent 1990"])
    }

    func testStaleControlCenterIsSkippedThenAllowedOnFreshScreen() async {
        let cc = Screens.screen(app: "com.apple.springboard", [
            ScreenElement(index: 1, kind: "Button", label: "Pause", identifier: "pauseButton", x: 150, y: 300, width: 60, height: 60),
        ])
        let gate = Gate()
        let h = Harness(screen: Screens.home) { $0.sequentialUtterances = true }
        h.phone.react { $0 == .controlCenter ? cc : nil }
        h.model.reply(steps: [.hold(gate), .emit(.controlCenter)])
        h.model.reply(.controlCenter)
        h.model.reply(.done(summary: "Paused"))

        await h.say("وقف الفيديو")
        await eventually("the model to be asked") { h.model.requests.count == 1 }
        h.phone.screen = Screens.maps
        h.clock.advance(by: 3)
        gate.open()
        await h.backToListening()

        XCTAssertEqual(h.phone.performed.values, [.controlCenter],
                       "the stale attempt is skipped and the fresh retry is not blocked")
        XCTAssertEqual(h.model.requests.count, 3)
        XCTAssertEqual(h.model.requests.values[1].observation.appBundleID, "com.apple.Maps")
        XCTAssertEqual(h.model.requests.values[2].observation.elements.map(\.label), ["Pause"],
                       "the fresh Control Center screen is observed after the retry")
    }

    func testScrollFollowUpCarriesRecentNavigationReference() async {
        let h = Harness { $0.sequentialUtterances = true; $0.recentNavigationSeconds = 60 }
        h.model.reply(.open(app: "Notes"), .done(summary: "Opened"))
        h.model.reply(.say(text: "تمام"), .done(summary: "Scrolled"))
        await h.say("افتح الملاحظات")
        await h.backToListening()
        await h.say("نزّل شوي")
        await h.backToListening(2)
        let request = h.model.requests.values.last
        XCTAssertEqual(request?.instruction, "نزّل شوي")
        XCTAssertEqual(request?.history, [])
        XCTAssertEqual(request?.recentNavigation, "Previously opened app: Notes")
        XCTAssertTrue(FollowUpNavigation.isFollowUp("كمّل"))
        XCTAssertTrue(FollowUpNavigation.isFollowUp("نزّل شوي"))
        XCTAssertFalse(FollowUpNavigation.isFollowUp("افتح الحاسبة"))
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
