import Foundation

enum CloudflareSettings {
    static let model = "@cf/google/gemma-4-26b-a4b-it"
    static let accountKey = "cloudflareAccountID"

    static func endpoint(for accountID: String) -> URL? {
        let id = accountID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard id.utf8.count == 32, id.utf8.allSatisfy({ (48...57).contains($0) || (65...70).contains($0) || (97...102).contains($0) }) else { return nil }
        return URL(string: "https://api.cloudflare.com/client/v4/accounts/\(id)/ai/v1/chat/completions")
    }

    static var endpoint: URL? {
        endpoint(for: UserDefaults.standard.string(forKey: accountKey) ?? "")
    }
}
