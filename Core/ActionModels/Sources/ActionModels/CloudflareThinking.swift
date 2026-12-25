import Foundation

/// Gemma exposes on/off thinking; these presets are completion budgets, not native efforts.
public enum CloudflareThinking: String, CaseIterable, Sendable {
    case off, minimal, low, medium, high, xhigh, max
    public var maxCompletionTokens: Int {
        switch self {
        case .off: 512
        case .minimal: 1024
        case .low: 1536
        case .medium: 2048
        case .high: 4096
        case .xhigh: 6144
        case .max: 8192
        }
    }
    public var timeout: TimeInterval {
        switch self {
        case .off: 20
        case .minimal: 30
        case .low: 45
        case .medium: 60
        case .high: 90
        case .xhigh: 120
        case .max: 180
        }
    }
    public var extraBody: [String: JSONValue] {
        ["max_completion_tokens": .integer(maxCompletionTokens), "temperature": 0.1,
         "store": false, "chat_template_kwargs": ["enable_thinking": .bool(self != .off)]]
    }
}

/// Independent cap for the combined thinking and answer tokens supported by Gemma.
public enum CloudflareOutputBudget: Int, CaseIterable, Sendable {
    case standard = 2048
    case expanded = 4096
    case large = 8192

    public func extraBody(thinking: Bool) -> [String: JSONValue] {
        ["max_completion_tokens": .integer(rawValue), "temperature": 0.1,
         "store": false, "chat_template_kwargs": ["enable_thinking": .bool(thinking)]]
    }

    /// One recovery attempt, still on the same provider, with thinking disabled.
    public var recovery: CloudflareOutputBudget { self == .large ? .large : .expanded }
}
