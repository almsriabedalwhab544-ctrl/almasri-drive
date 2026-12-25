import XCTest
import StardiveProtocol
@testable import AgentLoop

final class ContentWritingTests: XCTestCase {
    private let whatsapp = "net.whatsapp.WhatsApp"
    private let notes = "com.apple.mobilenotes"
    private let xApp = "com.atebits.Tweetie2"

    private func chatScreen(keyboard: Bool = false) -> Observation {
        Screens.screen(app: whatsapp, keyboardVisible: keyboard, Screens.column([
            ("StaticText", "علي: متى رح توصل؟", ""),
            ("StaticText", "أنا مستعجل عليك", ""),
            ("TextField", "Message", "messageBodyField"),
            ("Button", "Send", "sendButton"),
        ]))
    }

    private func draftedChat(_ reply: String) -> Observation {
        Screens.screen(app: whatsapp, keyboardVisible: true, Screens.column([
            ("StaticText", "علي: متى رح توصل؟", ""),
            ("StaticText", "أنا مستعجل عليك", ""),
            ("StaticText", reply, ""),
            ("TextField", "Message", "messageBodyField"),
            ("Button", "Send", "sendButton"),
        ]))
    }

    private func sentChat(_ reply: String) -> Observation {
        Screens.screen(app: whatsapp, keyboardVisible: true, Screens.column([
            ("StaticText", "علي: متى رح توصل؟", ""),
            ("StaticText", "أنا مستعجل عليك", ""),
            ("StaticText", reply, "sentBubble"),
            ("StaticText", "Delivered", "deliveryStatus"),
            ("TextField", "Message", "messageBodyField"),
            ("Button", "Send", "sendButton"),
        ]))
    }

    // MARK: - Sending gate

    func testSendGateRecognizesSendAndPostButNotComposeButtonsOrFields() {
        let chat = chatScreen()
        XCTAssertNotNil(ContentWriting.sendKind(of: .tap(element: 4), in: chat))
        XCTAssertNotNil(ContentWriting.sendKind(of: .enter, in: chat))
        XCTAssertNil(ContentWriting.sendKind(of: .tap(element: 3), in: chat))

        let timeline = Screens.screen(app: xApp, [
            ScreenElement(index: 1, kind: "Button", label: "add", x: 396, y: 116, width: 44, height: 44),
            ScreenElement(index: 2, kind: "Cell", label: "Feed", x: 0, y: 228, width: 440, height: 728),
            ScreenElement(index: 3, kind: "Button", label: "Compose post", x: 375, y: 808, width: 56, height: 56),
        ])
        XCTAssertNil(ContentWriting.sendKind(of: .tap(element: 3), in: timeline))
        let draft = Screens.screen(app: xApp, keyboardVisible: true, Screens.column([
            ("Button", "Cancel", ""), ("TextView", "Draft", ""), ("Button", "Post", ""),
        ]))
        XCTAssertNotNil(ContentWriting.sendKind(of: .tap(element: 3), in: draft))
    }

    // MARK: - Scenarios

    func testComposedSolutionIsWrittenInNotesAndVerified() async {
        let solution = "جرّب تفصل الراوتر عشر ثواني ثم شغله من جديد، وإذا ما رجع النت احكي مع مزود الخدمة."
        let notesHome = Screens.screen(app: notes, [
            ScreenElement(index: 1, kind: "Button", label: "New Note", x: 20, y: 100, width: 120, height: 40),
        ])
        let editor = Screens.screen(app: notes, keyboardVisible: true, Screens.column([
            ("TextView", "Note", "noteBody"), ("Button", "Done", ""),
        ]))
        let written = Screens.screen(app: notes, [
            ScreenElement(index: 1, kind: "StaticText", label: solution, x: 20, y: 100, width: 400, height: 200),
        ])
        let h = Harness(screen: Screens.home) {
            $0.sequentialUtterances = true
            $0.verifyModelCompletion = true
            $0.confirmationSeconds = 0
        }
        h.phone.react { action in
            switch action {
            case .open(let app) where app == "Notes": return notesHome
            case .tap(let index) where index == 1: return editor
            case .type(let text) where text == solution: return written
            default: return nil
            }
        }
        h.model.reply(.open(app: "Notes"))
        h.model.reply(.tap(element: 1))
        h.model.reply(.type(text: solution), .done(summary: "Wrote solution"))
        h.model.reply(.done(summary: "Solution is in the note"))

        await h.say("اكتبلي حل لمشكلة انقطاع النت")
        await h.backToListening()

        XCTAssertEqual(h.phone.performed.values, [.open(app: "Notes"), .tap(element: 1), .type(text: solution)])
        XCTAssertEqual(h.model.requests.count, 4)
        XCTAssertTrue(h.model.requests.values[3].checkingCompletion)
        XCTAssertTrue(h.model.requests.values[3].observation.elements.contains { $0.label == solution })
        XCTAssertEqual(h.metrics.values.map(\.outcome), [.done])
        XCTAssertFalse(h.statuses.values.contains { $0.phase == .error })
    }

    func testComposedPostIsTypedIntoXEditorWithoutPosting() async {
        let post = "القراءة اليومية عادة صغيرة تصنع فرق كبير بحياتنا."
        let timeline = Screens.screen(app: xApp, [
            ScreenElement(index: 1, kind: "Button", label: "add", x: 396, y: 116, width: 44, height: 44),
            ScreenElement(index: 2, kind: "Cell", label: "Feed", x: 0, y: 228, width: 440, height: 728),
            ScreenElement(index: 3, kind: "Button", label: "Compose post", x: 375, y: 808, width: 56, height: 56),
        ])
        let draft = Screens.screen(app: xApp, keyboardVisible: true, Screens.column([
            ("Button", "Cancel", ""), ("TextView", "Draft", ""), ("Button", "Post", ""),
        ]))
        let written = Screens.screen(app: xApp, keyboardVisible: true, Screens.column([
            ("Button", "Cancel", ""), ("StaticText", post, ""), ("Button", "Post", ""),
        ]))
        let h = Harness(screen: timeline) {
            $0.sequentialUtterances = true
            $0.verifyModelCompletion = true
            $0.confirmationSeconds = 0
        }
        h.phone.react { action in
            switch action {
            case .tap(let index) where index == 3: return draft
            case .tap(let index) where index == 2: return draft
            case .type(let text) where text == post: return written
            default: return nil
            }
        }
        h.model.reply(.tap(element: 3))
        h.model.reply(.tap(element: 2))
        h.model.reply(.type(text: post), .done(summary: "Wrote post"))
        h.model.reply(.done(summary: "Post is in the editor"))

        await h.say("اكتبلي منشور عن أهمية القراءة")
        await h.backToListening()

        XCTAssertEqual(h.phone.performed.values, [.tap(element: 3), .tap(element: 2), .type(text: post)],
                       "only the Compose post button was tapped; the draft's Post button was never pressed")
        XCTAssertEqual(h.model.requests.count, 4)
        XCTAssertTrue(h.model.requests.values[3].checkingCompletion)
        XCTAssertTrue(h.model.requests.values[3].observation.elements.contains { $0.label == post })
        XCTAssertEqual(h.metrics.values.map(\.outcome), [.done])
    }

    func testProfessionalReplyUsesVisibleConversationWithoutSending() async {
        let reply = "أهلًا علي، أنا على الطريق وواصل خلال ربع ساعة إن شاء الله."
        let initial = chatScreen(keyboard: true)
        let drafted = draftedChat(reply)
        let h = Harness(screen: initial) {
            $0.sequentialUtterances = true
            $0.verifyModelCompletion = true
            $0.confirmationSeconds = 0
        }
        h.phone.react { action in
            switch action {
            case .type(let text) where text == reply: return drafted
            default: return nil
            }
        }
        h.model.reply(.tap(element: 3), .type(text: reply), .done(summary: "Reply drafted, not sent"))
        h.model.reply(.done(summary: "Reply drafted, not sent"))

        await h.say("صغلي رد احترافي")
        await h.backToListening()

        XCTAssertEqual(h.phone.performed.values, [.tap(element: 3), .type(text: reply)])
        XCTAssertFalse(h.phone.performed.values.contains(.tap(element: 4)), "Send was never pressed")
        XCTAssertEqual(h.model.requests.count, 2)
        let first = h.model.requests.values[0]
        XCTAssertEqual(first.instruction, "صغلي رد احترافي")
        XCTAssertTrue(first.observation.elements.contains { $0.label == "علي: متى رح توصل؟" },
                      "the visible conversation reaches the model")
        XCTAssertTrue(h.model.requests.values[1].checkingCompletion)
        XCTAssertTrue(h.model.requests.values[1].observation.elements.contains { $0.label == reply })
        XCTAssertEqual(h.metrics.values.map(\.outcome), [.done])
    }

    func testComposedTextWithoutSendPermissionCannotBeSent() async {
        let initial = chatScreen(keyboard: true)
        let h = Harness(screen: initial) {
            $0.sequentialUtterances = true
            $0.verifyModelCompletion = true
            $0.confirmationSeconds = 0
        }
        h.model.reply(.tap(element: 4), .done(summary: "Sent"))

        await h.say("صغلي رد احترافي")
        await h.backToListening()

        XCTAssertTrue(h.phone.performed.values.isEmpty, "the unrequested Send tap must be refused")
        let error = h.statuses.values.last { $0.phase == .error }
        XCTAssertTrue(error?.detail.contains("without sending or publishing") == true, "\(h.statusLines)")
    }

    func testComposedTextWithoutSendPermissionCannotBeEntered() async {
        let initial = chatScreen(keyboard: true)
        let h = Harness(screen: initial) {
            $0.sequentialUtterances = true
            $0.verifyModelCompletion = true
            $0.confirmationSeconds = 0
        }
        h.model.reply(.type(text: "أهلًا"), .enter)

        await h.say("صغلي رد احترافي")
        await h.backToListening()

        XCTAssertEqual(h.phone.performed.values, [.type(text: "أهلًا")], "Return must not send the composed reply")
        XCTAssertTrue(h.statuses.values.contains { $0.phase == .error && $0.detail.contains("without sending or publishing") })
    }

    func testExplicitlyRequestedComposedReplyIsSentOnceAndVerified() async {
        let reply = "أهلًا علي، أنا على الطريق وواصل خلال ربع ساعة إن شاء الله."
        let initial = chatScreen()
        let focused = chatScreen(keyboard: true)
        let drafted = draftedChat(reply)
        let sent = sentChat(reply)
        let h = Harness(screen: initial) {
            $0.sequentialUtterances = true
            $0.verifyModelCompletion = true
            $0.confirmationSeconds = 0
        }
        h.phone.react { action in
            switch action {
            case .tap(let index) where index == 3: return focused
            case .type(let text) where text == reply: return drafted
            case .tap(let index) where index == 5: return sent
            default: return nil
            }
        }
        h.model.reply(.tap(element: 3), .type(text: reply))
        h.model.reply(.tap(element: 5), .done(summary: "Sent reply"))
        h.model.reply(.done(summary: "Reply sent and verified"))

        await h.say("اكتبلي رد احترافي وأرسله")
        await h.backToListening()

        XCTAssertEqual(h.phone.performed.values, [.tap(element: 3), .type(text: reply), .tap(element: 5)])
        XCTAssertEqual(h.model.requests.count, 3)
        XCTAssertTrue(h.model.requests.values[2].checkingCompletion)
        XCTAssertTrue(h.model.requests.values[2].observation.elements.contains { $0.label == "Delivered" })
        XCTAssertTrue(h.statuses.values.contains { $0.phase == .done && $0.detail == "Reply sent and verified" })
    }

    func testSecondSendOfComposedTextIsBlockedAcrossBatches() async {
        let reply = "أهلًا علي، أنا على الطريق وواصل خلال ربع ساعة إن شاء الله."
        let initial = chatScreen()
        let focused = chatScreen(keyboard: true)
        let drafted = draftedChat(reply)
        let sent = sentChat(reply)
        let h = Harness(screen: initial) {
            $0.sequentialUtterances = true
            $0.verifyModelCompletion = true
            $0.confirmationSeconds = 0
        }
        h.phone.react { action in
            switch action {
            case .tap(let index) where index == 3: return focused
            case .type(let text) where text == reply: return drafted
            case .tap(let index) where index == 5: return sent
            default: return nil
            }
        }
        h.model.reply(.tap(element: 3), .type(text: reply))
        h.model.reply(.tap(element: 5))
        h.model.reply(.tap(element: 6), .done(summary: "Sent again"))

        await h.say("اكتبلي رد احترافي وأرسله")
        await h.backToListening()

        XCTAssertEqual(h.phone.performed.values, [.tap(element: 3), .type(text: reply), .tap(element: 5)])
        XCTAssertEqual(h.phone.performed.values.filter { $0 == .tap(element: 5) }.count, 1)
        let error = h.statuses.values.last { $0.phase == .error }
        XCTAssertTrue(error?.detail.contains("already sent or published once") == true, "\(h.statusLines)")
    }

    func testLiteralDictationIsTypedExactlyAsSpoken() async {
        let text = "وصلنا اليوم الساعة 5:30"
        let editor = Screens.screen(app: notes, keyboardVisible: true, Screens.column([
            ("TextView", "Note", "noteBody"), ("Button", "Done", ""),
        ]))
        let written = Screens.screen(app: notes, keyboardVisible: false, [
            ScreenElement(index: 1, kind: "StaticText", label: text, x: 20, y: 100, width: 400, height: 60),
        ])
        let h = Harness(screen: editor) {
            $0.sequentialUtterances = true
            $0.verifyModelCompletion = true
            $0.confirmationSeconds = 0
        }
        h.phone.react { $0 == .type(text: text) ? written : nil }
        h.model.reply(.type(text: text), .done(summary: "Typed")) // verification triggers below
        h.model.reply(.done(summary: "Typed exactly"))
        await h.say("اكتب: وصلنا اليوم الساعة 5:30")
        await h.backToListening()

        XCTAssertEqual(h.phone.performed.values, [.type(text: text)])
        XCTAssertEqual(h.model.requests.values.first?.instruction, "اكتب: وصلنا اليوم الساعة 5:30")
        XCTAssertEqual(h.metrics.values.map(\.outcome), [.done])
    }
}
