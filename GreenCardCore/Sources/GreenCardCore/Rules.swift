import Foundation

/// One rule, as stored in rules.json. Every rule carries its legal citation, its official sources and the date someone
/// last checked those sources. `lawyerReviewed` stays false until an immigration lawyer has checked the text.
struct Rule: Codable, Identifiable, Hashable {
    struct Source: Codable, Hashable {
        var title: String
        var url: URL
        /// False when the page couldn't be fetched when the rule was written (it's cited from a search result or memory).
        var verified: Bool
    }
    struct Text: Codable, Hashable {
        var title: String
        var summary: String
        var body: String
    }
    var id: String
    var citation: String
    var lastChecked: String
    var lawyerReviewed: Bool
    var sources: [Source]
    var en: Text
    var es: Text

    func text(for language: String) -> Text { language.hasPrefix("es") ? es : en }
}

struct RuleBook: Codable {
    var version: Int
    var lastChecked: String
    var rules: [Rule]

    /// The bundled rules: from the package's resources under `swift test`, from the app bundle in the app.
    static var defaultBundle: Bundle {
        #if SWIFT_PACKAGE
        return .module
        #else
        return .main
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

/// The user's language for rule text: Spanish if the app is running in Spanish, otherwise English.
enum AppLanguage {
    static var current: String { Bundle.main.preferredLocalizations.first ?? "en" }
}
