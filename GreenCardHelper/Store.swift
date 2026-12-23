import Foundation
import SwiftUI

/// Holds the profile and saves it to a file on the phone (Application Support, encrypted while the phone is locked).
/// Nothing is ever sent anywhere: the app has no networking code.
@MainActor
final class Store: ObservableObject {
    @Published var profile: Profile? {
        didSet {
            // Sample data is never saved or turned into reminders, so trying the demo can't overwrite real data.
            guard !isDemo else { return }
            save()
            NotificationScheduler.reschedule(for: profile)
        }
    }
    let isDemo = ProcessInfo.processInfo.arguments.contains("-demo")
    let rules = RuleBook.load()

    private let fileURL: URL

    init(fileURL: URL? = nil) {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        self.fileURL = fileURL ?? dir.appendingPathComponent("profile.json")
        if isDemo {
            profile = Store.demoProfile(today: .today())
        } else if let data = try? Data(contentsOf: self.fileURL) {
            profile = try? JSONDecoder().decode(Profile.self, from: data)
        }
    }

    var today: CivilDate { .today() }

    private func save() {
        guard let p = profile else { try? FileManager.default.removeItem(at: fileURL); return }
        if let data = try? JSONEncoder().encode(p) {
            try? data.write(to: fileURL, options: [.atomic, .completeFileProtection])
        }
    }

    func deleteEverything() {
        profile = nil
    }

    /// Made-up sample data for screenshots and trying the app (`-demo` launch argument). Not a real person.
    static func demoProfile(today: CivilDate) -> Profile {
        var p = Profile(cardType: .tenYear, residentSince: today.adding(years: -4).adding(months: -7),
                        cardExpires: today.adding(months: 5).adding(days: 12))
        p.birthDate = CivilDate(1990, 5, 14)
        p.livingInStateSince = today.adding(years: -2)
        p.lastMove = today.adding(days: -3)
        p.trips = [
            Trip(departed: today.adding(years: -3).adding(days: 10), returned: today.adding(years: -3).adding(days: 31), note: String(localized: "Family visit")),
            Trip(departed: today.adding(years: -2).adding(months: 2), returned: today.adding(years: -2).adding(months: 2).adding(days: 200), note: String(localized: "Work project")),
            Trip(departed: today.adding(months: -5), returned: today.adding(months: -5).adding(days: 9), note: String(localized: "Wedding")),
            Trip(departed: today.adding(months: 2), returned: today.adding(months: 2).adding(days: 14), note: String(localized: "Planned vacation"))
        ]
        return p
    }
}
