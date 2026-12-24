import Foundation
import StardiveProtocol

/// Deliberately small direct-command path. Never guesses a field or commits a message.
enum FastUtterance {
    static func actions(for utterance: String, observation: Observation, history: [CompletedStep]) -> [Action]? {
        let spoken = LocalCommand.normalised(utterance)
        if ["افتح الكيبورد", "افتح لوحة المفاتيح", "open keyboard", "open the keyboard"].contains(spoken) {
            if observation.keyboardVisible { return [.done(summary: "Keyboard open")] }
            guard history.isEmpty else { return nil }
            let fields = observation.elements.filter { $0.isTextInput && $0.kind != "SecureTextField" && $0.width > 0 && $0.height > 0 }
            guard fields.count == 1, let field = fields.first,
                  observation.element(atX: field.centerX, y: field.centerY)?.index == field.index else { return nil }
            return [.tap(element: field.index)]
        }
        guard history.isEmpty, observation.keyboardVisible,
              !observation.elements.contains(where: { $0.kind == "SecureTextField" }) else { return nil }
        // Preserve the literal digits, including repetitions. Do not parse compound send commands.
        let parts = utterance.trimmingCharacters(in: .whitespacesAndNewlines).split(whereSeparator: \.isWhitespace)
        guard parts.count == 2, ["اكتب", "أكتب", "type", "write"].contains(parts[0].lowercased()) else { return nil }
        let digits = parts[1].map { $0.wholeNumberValue.flatMap { (0...9).contains($0) ? String($0) : nil } }
        guard !digits.isEmpty, digits.count <= 32, digits.allSatisfy({ $0 != nil }) else { return nil }
        return [.type(text: digits.compactMap { $0 }.joined()), .done(summary: "Typed")]
    }
}
