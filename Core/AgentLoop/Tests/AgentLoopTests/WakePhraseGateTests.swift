import XCTest
import StardiveProtocol
@testable import AgentLoop

final class WakePhraseGateTests: XCTestCase {
    func testIgnoresNonWakeUtteranceWhenWakeRequired() async {
        let h = Harness { $0.requireWakePhrase = true; $0.sequentialUtterances = true }
        await h.say("افتح واتساب")
        try? await Task.sleep(nanoseconds: 50_000_000)
        XCTAssertTrue(h.model.requests.values.isEmpty)
        XCTAssertTrue(h.phone.performed.values.isEmpty)
    }

    func testAcceptsWakeUtteranceWhenWakeRequired() async {
        let h = Harness { $0.requireWakePhrase = true; $0.sequentialUtterances = true; $0.fastSimpleCommands = true }
        await h.say("يا مصري افتح واتساب")
        await eventually("opened app") {
            h.phone.performed.values.contains(where: { if case .open(let app) = $0 { return app == "WhatsApp" } else { return false } })
        }
        XCTAssertTrue(h.model.requests.values.isEmpty)
    }

    func testStopStillWorksWithoutWakePhrase() async {
        let h = Harness { $0.requireWakePhrase = true; $0.sequentialUtterances = true }
        h.model.reply(.say(text: "working"), .done(summary: "ok"))
        await h.say("يا مصري افتح الساعة")
        await eventually("request started") { !h.model.requests.values.isEmpty }
        await h.say("وقف")
        await eventually("stopped") { h.statuses.values.contains { $0.label == "Stopped" } }
    }

    func testRandomPartialDoesNotStartEarlyTurnWhenWakeRequired() async {
        let h = Harness { $0.requireWakePhrase = true; $0.startsWhileSpeaking = true }
        await h.hear("افتح الواتساب")
        try? await Task.sleep(nanoseconds: 50_000_000)
        XCTAssertTrue(h.model.requests.values.isEmpty)
    }
}
