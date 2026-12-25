import XCTest
import StardiveProtocol
@testable import AgentLoop

final class ArabicControlTests: XCTestCase {
    func testCommonJordanianAppNamesResolveToRunnerNames() {
        XCTAssertEqual(AppNames.canonical("واتساب"), "WhatsApp")
        XCTAssertEqual(AppNames.canonical("الواتساب"), "WhatsApp")
        XCTAssertEqual(AppNames.canonical("تطبيق تليجرام"), "Telegram")
        XCTAssertEqual(AppNames.canonical("الملاحظات"), "Notes")
        XCTAssertEqual(AppNames.canonical("الإعدادات"), "Settings")
        XCTAssertEqual(AppNames.canonical("الخرائط"), "Maps")
        XCTAssertEqual(AppNames.canonical("الرئيسية"), "الرئيسية", "unknown names pass through untouched")
        XCTAssertEqual(AppNames.canonical(.open(app: "انستقرام")), .open(app: "Instagram"))
        XCTAssertEqual(AppNames.canonical(.tap(element: 2)), .tap(element: 2))
    }

    func testArabicAppNameFromModelOpensCanonicalApp() async {
        let wa = Screens.screen(app: "net.whatsapp.WhatsApp", [
            ScreenElement(index: 1, kind: "StaticText", label: "Chats", x: 20, y: 80, width: 200, height: 30),
        ])
        let h = Harness(screen: Screens.home) { $0.sequentialUtterances = true }
        h.phone.react { $0 == .open(app: "WhatsApp") ? wa : nil }
                h.model.reply(.open(app: "واتساب"), .done(summary: "Opened WhatsApp"))
        await h.say("يا مصري افتح واتساب")
        await h.backToListening()
        XCTAssertEqual(h.phone.performed.values, [.open(app: "WhatsApp")])
        XCTAssertEqual(h.metrics.values.map(\.outcome), [.done])
    }
}
