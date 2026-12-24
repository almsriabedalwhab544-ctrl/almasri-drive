import XCTest
@testable import Stardive

final class SpeechLanguageTests: XCTestCase {
    func testArabicChoicesAndPreferredJordanian() {
        let choices = SpeechLanguage.choices(localeIDs: ["ar_JO", "ar-SA", "ar-EG", "en-US", "en_GB", "fr-FR", "ar_JO"])
        XCTAssertEqual(choices.count, 5)
        XCTAssertEqual(SpeechLanguage.preferred(from: choices).rawValue, "ar-JO")
        XCTAssertEqual(SpeechLanguage(rawValue: "ar-EG")?.sonioxHints, ["ar"])
        XCTAssertEqual(SpeechLanguage.english.sonioxHints, ["en"])
        XCTAssertNil(SpeechLanguage(rawValue: "fr-FR"))
    }
    func testFallbackToAvailableArabic() {
        XCTAssertEqual(SpeechLanguage.preferred(from: SpeechLanguage.choices(localeIDs: ["en-US", "ar-SA"])).rawValue, "ar-SA")
        XCTAssertEqual(SpeechLanguage.preferred(from: SpeechLanguage.choices(localeIDs: ["en-US", "ar-EG"])).rawValue, "ar-EG")
    }
}
