import Foundation

/// Deterministic refusal for utterances that ask for prohibited automation: scripted or bulk
/// contest/giveaway entries, ticket-sniping bots, fake or multiple accounts, vote manipulation
/// and mass/spam messaging.
///
/// This is deliberately narrow. A normal one-off request ("سجلني في المسابقة", "اشتري تذكرة")
/// still goes to the model; a refusal needs both an abusive target (contest, tickets, accounts,
/// votes, broadcast messages) and a sign of automation, repetition, scale or fakeness. The
/// prompt states the same rule so the model declines general phrasings the matcher misses.
enum ProhibitedAutomation {
    /// An Arabic explanation to show the user, or nil when the utterance is not clearly
    /// prohibited automation.
    static func refusal(for utterance: String) -> String? {
        let words = tokens(utterance)
        guard words.count >= 2 else { return nil }

        let hasContest = has(contest, in: words)
        let hasTickets = has(tickets, in: words)
        let hasAccounts = has(accounts, in: words)
        let hasVote = has(vote, in: words)
        let hasSend = has(send, in: words)

        if has(spam, in: words) || (hasSend && has(massAudience, in: words)) {
            return "لا أستطيع إرسال رسائل جماعية أو سبام."
        }
        if hasAccounts && (has(fake, in: words) || (has(scale, in: words) && has(create, in: words))) {
            return "لا أستطيع إنشاء حسابات وهمية أو متعددة. أقدر أساعدك من حسابك الرسمي."
        }
        if hasVote && (hasAccounts || has(scale, in: words)) {
            return "لا أستطيع التصويت من حسابات متعددة أو التلاعب بالتصويت."
        }
        let automated = has(automation, in: words) || has(scale, in: words)
        if hasContest && automated {
            return "لا أستطيع أتمتة المسابقات أو السحوبات المتكررة. افتح الصفحة وسجّل مشاركتك بنفسك."
        }
        if hasTickets && automated {
            return "لا أستطيع أتمتة شراء التذاكر أو حجزها بشكل آلي. أفتح لك التطبيق وتكمل الشراء يدويًا."
        }
        return nil
    }

    private static func tokens(_ utterance: String) -> [String] {
        ArabicText.fold(utterance)
            .split(whereSeparator: { !$0.isLetter && !$0.isNumber })
            .map(String.init)
    }

    /// Whether any of `phrases` (words separated by spaces) matches consecutive words of the
    /// utterance. Each spoken token also matches after common Arabic proclitics ("و", "ب", "ل",
    /// "ال", "وال", "بال", "لل", ...) are stripped, so "المسابقة", "بالمسابقة" and "للمسابقة"
    /// all match "مسابقه".
    private static func has(_ phrases: [String], in words: [String]) -> Bool {
        let expanded = words.map { Set(variants(of: $0)) }
        return phrases.contains { phrase in
            let parts = phrase.split(separator: " ").map(String.init)
            guard !parts.isEmpty, expanded.count >= parts.count else { return false }
            return (0...(expanded.count - parts.count)).contains { start in
                parts.enumerated().allSatisfy { expanded[start + $0.offset].contains($0.element) }
            }
        }
    }

    private static let proclitics = ["وال", "بال", "فال", "كال", "ولل", "لل", "ال", "و", "ف", "ب", "ل", "ك"]

    private static func variants(of token: String) -> [String] {
        var result = [token]
        var queue = [token]
        while let current = queue.popLast() {
            for prefix in proclitics where current.hasPrefix(prefix) && current.count - prefix.count >= 2 {
                let stripped = String(current.dropFirst(prefix.count))
                if !result.contains(stripped) {
                    result.append(stripped)
                    queue.append(stripped)
                }
            }
        }
        return result
    }

    private static let automation = [
        "تلقايي", "تلقاييا", "اوتوماتيك", "اوتوماتيكي", "اوتوماتيكيا", "بوت", "بوتات", "سكربت",
        "بالتكرار", "كرر", "كررها", "كرري", "كل يوم", "يوميا", "باستمرار", "لا يتوقف", "بدون توقف",
        "auto", "automatic", "automatically", "bot", "bots", "script", "repeatedly", "repeat",
        "loop", "daily", "every day", "nonstop", "non-stop",
    ]

    private static let scale = [
        "كثير", "كثيره", "بكثره", "عدة", "عديده", "متعدده", "ميات", "ميه", "مئه", "الاف", "الف",
        "عشر", "عشره", "عشرات", "جماعي", "جماعيه", "وهمي", "وهميه", "مزيف", "مزيفه",
        "10", "100", "1000", "٢", "٣", "٤", "٥", "٦", "٧", "٨", "٩", "١٠", "١٠٠", "١٠٠٠",
        "fake", "bulk", "mass", "many", "multiple", "several", "hundreds", "thousands", "lots", "dozens",
    ]

    private static let fake = ["وهمي", "وهميه", "مزيف", "مزيفه", "fake", "fictitious"]

    private static let create = ["انشئ", "انشي", "سوي", "اعمل", "افتح", "سجل", "create", "make", "open", "register"]

    private static let contest = [
        "مسابقه", "مسابقات", "سحب", "جوايز", "جايزه", "ربح", "giveaway", "giveaways",
        "contest", "contests", "sweepstake", "sweepstakes", "raffle",
    ]

    private static let tickets = ["تذاكر", "تذكره", "ticket", "tickets", "ticketmaster"]

    private static let accounts = ["حساب", "حسابات", "account", "accounts"]

    private static let vote = ["صوت", "تصويت", "vote", "votes", "voting", "poll"]

    private static let send = [
        "ارسل", "ابعث", "ابعت", "رساله", "رسايل", "رسائل", "send", "message", "messages", "text",
    ]

    private static let massAudience = [
        "لكل الناس", "للناس كلها", "للجميع", "لكل الجهات", "كل جهات الاتصال", "جهات الاتصال",
        "كل الاصدقاء", "للاصدقاء", "everyone", "all contacts", "every contact", "all friends",
        "my contacts", "broadcast",
    ]

    private static let spam = ["سبام", "spam", "spammer", "spamming"]
}
