import Foundation

struct Rule: Codable, Identifiable, Hashable {
    struct Source: Codable, Hashable {
        var title: String
        var url: URL
        var verified: Bool
    }
    struct Text: Codable, Hashable {
        var title, summary, body: String
    }
    var id, citation, lastChecked: String
    var lawyerReviewed: Bool
    var sources: [Source]
    var en, es: Text

    func text(for language: String) -> Text { language.hasPrefix("es") ? es : en }
}

struct RuleBook: Codable {
    var version: Int
    var lastChecked: String
    var rules: [Rule]

    static var defaultBundle: Bundle {
        #if SWIFT_PACKAGE
        .module
        #else
        .main
        #endif
    }

    static func load(from bundle: Bundle = defaultBundle) -> RuleBook {
        guard let url = bundle.url(forResource: "rules", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let book = try? JSONDecoder().decode(RuleBook.self, from: data) else {
            return RuleBook(version: 0, lastChecked: "", rules: [])
        }
        return book
    }

    func rule(_ id: String) -> Rule? { rules.first { $0.id == id } }
}

enum AppLanguage {
    static var current: String { Bundle.main.preferredLocalizations.first ?? "en" }
}
