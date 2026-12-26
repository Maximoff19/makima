import Foundation

/// A text as the voice should read it, and where each part comes from in the original.
nonisolated struct SpokenText: Equatable {
    /// One respelled word: where it is in the original and in the spoken text (UTF-16).
    struct Change: Equatable {
        let original: NSRange
        let spoken: NSRange
    }

    let original: String
    let spoken: String
    let changes: [Change]

    /// How much of the original has been said once the voice reaches `length` in the spoken text.
    /// A respelled word counts whole from its first sound, so the caption never splits it.
    func originalLength(forSpoken length: Int) -> Int {
        var shift = 0
        for change in changes {
            if length <= change.spoken.location { break }
            if length <= NSMaxRange(change.spoken) { return NSMaxRange(change.original) }
            shift = NSMaxRange(change.original) - NSMaxRange(change.spoken)
        }
        return min(max(length + shift, 0), (original as NSString).length)
    }
}

/// Finds the English words in a Spanish text and respells them ("lead" as "lid"), so that a
/// Spanish voice says them in English. SSML is not reliable for this: a voice may skip the sounds it does not know in IPA notation.
nonisolated enum EnglishWords {
    static func respelled(_ text: String) -> SpokenText {
        let source = text as NSString
        var spoken = ""
        var end = 0
        var changes: [SpokenText.Change] = []
        for (range, reading) in readings(in: text) {
            spoken += source.substring(with: NSRange(location: end, length: range.location - end))
            changes.append(.init(
                original: range,
                spoken: NSRange(location: (spoken as NSString).length, length: (reading as NSString).length)
            ))
            spoken += reading
            end = NSMaxRange(range)
        }
        spoken += source.substring(from: end)
        return SpokenText(original: text, spoken: spoken, changes: changes)
    }

    // MARK: - Detection

    private struct Word {
        let text: String
        let range: NSRange
        var key: String { text.lowercased().replacingOccurrences(of: "’", with: "'") }
        var isAcronym: Bool { text.count > 1 && text == text.uppercased() }
        var isCapitalized: Bool { text.first?.isUppercase == true }
    }

    private static let wordPattern = try! NSRegularExpression(pattern: "[\\p{L}\\p{N}]+(?:['’-][\\p{L}\\p{N}]+)*")
    private static let sentencePattern = try! NSRegularExpression(pattern: "[^.!?…:;\\n]+")

    private static func readings(in text: String) -> [(NSRange, String)] {
        let source = text as NSString
        let all = NSRange(location: 0, length: source.length)
        return sentencePattern.matches(in: text, range: all).flatMap { sentence -> [(NSRange, String)] in
            let words = wordPattern.matches(in: text, range: sentence.range).map {
                Word(text: source.substring(with: $0.range), range: $0.range)
            }
            let isEnglish = isEnglish(words)
            return words.compactMap { word in
                reading(of: word, inEnglish: isEnglish).map {
                    // Without its capital the voice runs a sentence into the one before.
                    (word.range, word.isCapitalized ? $0.prefix(1).uppercased() + $0.dropFirst() : $0)
                }
            }
        }
    }

    private static func reading(of word: Word, inEnglish: Bool) -> String? {
        if let name = brands[word.text] { return name }
        if word.isAcronym && !(inEnglish && word.key == "i") { return nil }
        if let common = sales[word.key] { return common }
        // A capital inside Spanish text is most likely a name.
        if !word.isCapitalized || inEnglish, let known = Table.english[word.key] { return known }
        if inEnglish, let known = Table.likely[word.key] ?? Table.ambiguous[word.key] { return known }
        guard word.key.contains("-") else { return nil }
        // Compounds such as "one-on-one" are English when every part can be and one surely is.
        let parts = word.key.split(separator: "-").map(String.init)
        guard parts.contains(where: { sales[$0] ?? Table.english[$0] != nil }) else { return nil }
        let readings = parts.compactMap { sales[$0] ?? Table.english[$0] ?? Table.likely[$0] ?? Table.ambiguous[$0] }
        return readings.count == parts.count ? readings.joined(separator: "-") : nil
    }

    /// Three words or more, nearly all of them possible in English and many of them hardly ever Spanish.
    private static func isEnglish(_ words: [Word]) -> Bool {
        guard words.count >= 3 else { return false }
        let sure = words.filter { sales[$0.key] ?? Table.english[$0.key] ?? Table.likely[$0.key] != nil }.count
        let possible = words.filter { Table.ambiguous[$0.key] != nil }.count
        return Double(sure + possible) >= 0.8 * Double(words.count) && Double(sure) >= 0.4 * Double(words.count)
    }

    // MARK: - Words

    /// The big table, for words that are not in the lists below.
    private enum Table {
        static let english = words.english
        static let likely = words.likely
        static let ambiguous = words.ambiguous

        private static let words: (english: [String: String], likely: [String: String], ambiguous: [String: String]) = {
            var english: [String: String] = [:], likely: [String: String] = [:], ambiguous: [String: String] = [:]
            guard let url = Bundle.main.url(forResource: "english-words", withExtension: "txt"),
                  let text = try? String(contentsOf: url, encoding: .utf8) else { return (english, likely, ambiguous) }
            for line in text.split(separator: "\n") where !line.hasPrefix("#") {
                let parts = line.split(separator: " ")
                guard parts.count == 2 else { continue }
                if parts[0].hasPrefix("~") {
                    ambiguous[String(parts[0].dropFirst())] = String(parts[1])
                } else if parts[0].hasPrefix("+") {
                    likely[String(parts[0].dropFirst())] = String(parts[1])
                } else {
                    english[String(parts[0])] = String(parts[1])
                }
            }
            return (english, likely, ambiguous)
        }()
    }

    /// Matched with their exact capitals, so "Teams" is the app and "teams" the plural.
    private static let brands = [
        "WhatsApp": "uátsap", "Facebook": "féisbuk", "LinkedIn": "línkdin", "YouTube": "iútub",
        "Google": "gúguel", "Gmail": "yímeil", "Outlook": "áutluk", "Zoom": "sum", "Teams": "tims",
        "iPhone": "áifoun",
    ]

    /// Sales and software words Makima uses all the time, with or without a capital. Words that
    /// Spanish speakers say in their own way ("plan", "demo", "chat", "ticket") are left out.
    private static let sales = [
        "lead": "lid", "leads": "lids", "deal": "dil", "deals": "dils", "pipeline": "páiplain",
        "pipelines": "páiplains", "follow": "fólou", "follow-up": "fólou-ap", "follow-ups": "fólou-aps",
        "dashboard": "dáshbord", "dashboards": "dáshbords", "meeting": "míting", "meetings": "mítings",
        "feedback": "fídbak", "update": "ápdeit", "updates": "ápdeits", "email": "iméil", "emails": "iméils",
        "e-mail": "ímeil", "mail": "meil", "call": "kol", "calls": "kols", "churn": "chern",
        "onboarding": "ónbording", "forecast": "fórkast", "check": "chek", "checklist": "chéklist",
        "stage": "steich", "stages": "stéiyes", "closed": "klousd", "won": "uan", "lost": "lost", "team": "tim",
        "weekly": "uíkli", "daily": "déili", "monthly": "mánzli", "target": "tárguet", "budget": "báyit",
        "marketing": "márketing", "software": "sóftuer", "hardware": "járduer", "online": "ónlain",
        "offline": "óflain", "website": "uébsait", "sales": "seils", "manager": "mánayer", "owner": "óuner",
        "task": "task", "tasks": "tasks", "brand": "brand", "branding": "bránding", "trial": "tráiel",
        "schedule": "skéyul", "growth": "grouz", "startup": "stártap", "startups": "stártaps",
        "rating": "réiting", "score": "skor", "scoring": "skóring", "funnel": "fánel", "upsell": "ápsel",
        "upgrade": "ápgreid", "downgrade": "dáungréid", "cross": "kros", "selling": "séling",
        "cross-selling": "krós-séling", "inbound": "ínbaund", "outbound": "áutbaund", "outreach": "áutrich",
        "landing": "lánding", "landing-page": "lánding-peich", "page": "peich", "pages": "péiyes",
        "link": "link", "links": "links", "click": "klik", "clicks": "kliks", "newsletter": "núsleter",
        "news": "nus", "webinar": "uébinar", "workshop": "uérkshop", "coaching": "kóuching", "coach": "kouch",
        "freelance": "frílans", "freelancer": "fríilanser", "business": "bísnes", "partner": "pártner",
        "partners": "pártners", "partnership": "pártnership", "stakeholder": "stéikjoulder",
        "stakeholders": "stéikjoulders", "roadmap": "róudmap", "sprint": "sprint", "backlog": "báklog",
        "kickoff": "kíkof", "deadline": "dédlain", "deadlines": "dédlains", "delivery": "dilíveri",
        "performance": "perfórmens", "insight": "ínsait", "insights": "ínsaits", "report": "ripórt",
        "reports": "ripórts", "reporting": "ripórting", "reminder": "rimáinder", "reminders": "rimáinders",
        "template": "témplet", "templates": "témplets", "workflow": "uérkflou", "workflows": "uérkflous",
        "workspace": "uérkspeis", "login": "lóguin", "logout": "lógaut", "password": "pásuerd",
        "username": "iúserneim", "user": "iúser", "users": "iúsers", "support": "sepórt", "help": "jelp",
        "desk": "desk", "app": "ap", "apps": "aps", "playlist": "pléilist", "streaming": "stríming",
        "stream": "strim", "stories": "stóris", "reel": "ril", "reels": "rils", "engagement": "enguéichment",
        "influencer": "ínfluenser", "influencers": "ínfluensers", "hashtag": "jáshtag",
        "targeting": "tárgueting", "lead-time": "lid-taim", "time": "taim", "real-time": "ríal-taim",
        "one-to-one": "uan-tu-uan", "timing": "táiming", "timeline": "táimlain", "break": "breik",
        "briefing": "brífing", "brainstorming": "bréinstorming", "pitch": "pich", "showroom": "shóurum",
        "shipping": "shíping", "tracking": "tráking", "checkout": "chékaut", "cash": "kash",
        "cashback": "káshbak", "cashflow": "káshflou", "revenue": "révenu", "break-even": "breik-íven",
        "outsourcing": "autsórsing", "outsource": "autsórs", "holding": "jóulding", "retail": "ríteil",
        "wholesale": "jóulseil", "standard": "stánderd", "free": "fri", "freemium": "frímium", "quote": "kuout",
        "quotes": "kuouts", "invoice": "ínvois", "invoices": "ínvoisis", "discount": "diskáunt",
        "customer": "kástemer", "customers": "kástemers", "client": "kláient", "clients": "kláients",
        "contact": "kóntakt", "closing": "klóusing", "closer": "clóuser", "prospect": "próspekt",
        "prospects": "próspekts", "prospecting": "prospékting", "cold": "kould", "warm": "uorm", "hot": "jot",
        "high": "jai", "low": "lou", "medium": "mídiem", "priority": "praióreti", "overview": "óuverviu",
        "summary": "sámeri", "highlights": "jáilaits", "next": "nekst", "step": "step", "backup": "bákap",
        "cloud": "klaud", "server": "sérver", "hosting": "jóusting", "framework": "fréimuerk",
        "frontend": "fróntend", "backend": "bákend", "bug": "bag", "bugs": "bags", "fix": "fiks",
        "release": "rilís", "features": "fíchers",
    ]
}
