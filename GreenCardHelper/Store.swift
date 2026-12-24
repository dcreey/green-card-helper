import Foundation
import SwiftUI
import UIKit

/// Holds the profile and the location data and saves them to files on the phone. Nothing is ever sent anywhere: the app
/// has no networking code.
///
/// - `profile.json`: complete file protection (unreadable while the phone is locked).
/// - `location.json`: readable after the first unlock since restart, because location events arrive while the phone is
///   locked. It holds the location mode, the trip detector's state, the rounded home area and places, and readings waiting
///   to be applied to the profile once the phone is unlocked. See DECISIONS.md.
@MainActor
final class Store: ObservableObject {
    static let shared = Store()

    @Published var profile: Profile? {
        didSet {
            // Sample data is never saved or turned into reminders, so trying the demo can't overwrite real data. A profile
            // that couldn't be read (phone locked) is never overwritten.
            guard !isDemo, !profileUnreadable else { return }
            save()
            rescheduleReminders()
            // "You've left the US" for a trip that has just started, found from location or typed in (DECISIONS #31). Not
            // when the profile is first read from the file (no old value), so it isn't sent again at every launch.
            if let old = oldValue, let p = profile {
                for t in DepartureNotice.newDepartures(before: old.trips, after: p.trips, today: today) {
                    NotificationScheduler.notifyDeparture(p, trip: t)
                }
            }
        }
    }
    @Published var location = LocationData() {
        didSet {
            guard !isDemo, !locationUnreadable else { return }
            if let data = try? JSONEncoder().encode(location) {
                try? data.write(to: locationURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            }
        }
    }
    let isDemo = ProcessInfo.processInfo.arguments.contains("-demo")
    let rules = RuleBook.load()

    private let fileURL: URL
    private let locationURL: URL
    /// The file exists but couldn't be read (the phone is locked). Saving is off until it is read.
    private var profileUnreadable = false
    private var locationUnreadable = false
    /// Re-reads the files when the phone is unlocked (Store lives for the whole run, so it's never removed).
    private var unlockObserver: NSObjectProtocol?

    init(fileURL: URL? = nil) {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        self.fileURL = fileURL ?? dir.appendingPathComponent("profile.json")
        self.locationURL = dir.appendingPathComponent("location.json")
        if isDemo {
            profile = Store.demoProfile(today: .today())
        } else {
            loadFiles()
            unlockObserver = NotificationCenter.default.addObserver(forName: UIApplication.protectedDataDidBecomeAvailableNotification, object: nil,
                                                   queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.reloadIfNeeded() }
            }
        }
    }

    var today: CivilDate { .today() }

    /// Location first: setting `profile` reschedules reminders, which needs the places.
    /// A file counts as unreadable only while the phone is locked; one that is unlocked but can't be decoded is
    /// treated as missing, as before (the person sets up again).
    private func loadFiles() {
        let locked = !UIApplication.shared.isProtectedDataAvailable
        if FileManager.default.fileExists(atPath: locationURL.path) {
            if let data = try? Data(contentsOf: locationURL), let l = try? JSONDecoder().decode(LocationData.self, from: data) {
                locationUnreadable = false
                location = l
            } else {
                locationUnreadable = locked
            }
        }
        if FileManager.default.fileExists(atPath: fileURL.path) {
            if let data = try? Data(contentsOf: fileURL), let p = try? JSONDecoder().decode(Profile.self, from: data) {
                profileUnreadable = false
                profile = p
            } else {
                profileUnreadable = locked
            }
        }
    }

    /// Reads the files again if they couldn't be read before (the app was started in the background while the phone was
    /// locked), then applies waiting location readings.
    func reloadIfNeeded() {
        guard !isDemo else { return }
        if profileUnreadable || locationUnreadable {
            let queued = location.queue
            loadFiles()
            // Readings that arrived while location.json was unreadable were kept in memory only.
            if !locationUnreadable && !queued.isEmpty { location.queue += queued }
        }
        applyLocationQueue()
    }

    private func save() {
        guard let p = profile else { try? FileManager.default.removeItem(at: fileURL); return }
        if let data = try? JSONEncoder().encode(p) {
            try? data.write(to: fileURL, options: [.atomic, .completeFileProtection])
        }
    }

    func rescheduleReminders() {
        guard !isDemo else { return }
        // Timed "Have you moved?" reminders only with background location: without it the app can't tell the person left.
        NotificationScheduler.reschedule(for: profile, places: location.mode == .background ? location.places : nil)
    }

    // MARK: location

    /// A new reading from `LocationMonitor`. Applied now if the profile can be read, otherwise when the phone is unlocked.
    func receive(_ fix: QueuedFix) {
        guard !isDemo, location.mode != .off else { return }
        location.queue.append(fix)
        applyLocationQueue()
    }

    func applyLocationQueue() {
        guard !isDemo, !location.queue.isEmpty, !profileUnreadable, !locationUnreadable,
              UIApplication.shared.isProtectedDataAvailable, var p = profile else { return }
        var data = location
        let before = p.trips
        let events = LocationProcessor.process(&data, trips: &p.trips)
        location = data
        if p.trips != before { profile = p } else { rescheduleReminders() }
        // "Welcome back" for a trip just ended. A departure was already announced when `profile` was set.
        for e in events { NotificationScheduler.notifyNow(e) }
    }

    var movedQuestion: PlaceWatch.Stay? {
        guard location.mode != .off else { return nil }
        return NewPlaceRule.question(location.places, today: today, needsSighting: location.mode == .whenInUse)
    }

    func setLocationMode(_ mode: LocationMode) {
        location.mode = mode
        if mode == .off { location.queue = [] }
        LocationMonitor.shared.apply(mode: mode)
        rescheduleReminders()
    }

    func deleteLocationHistory(alsoDetectedTrips: Bool) {
        var data = location
        var trips = profile?.trips ?? []
        LocationProcessor.deleteHistory(&data, trips: &trips, alsoDetectedTrips: alsoDetectedTrips)
        location = data
        if alsoDetectedTrips, profile != nil { profile?.trips = trips } else { rescheduleReminders() }
    }

    func deleteEverything() {
        setLocationMode(.off)
        location = LocationData()
        try? FileManager.default.removeItem(at: locationURL)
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
            Trip(departed: today.adding(months: -5), returned: today.adding(months: -5).adding(days: 9), note: String(localized: "Wedding"), detected: true),
            Trip(departed: today.adding(months: 2), returned: today.adding(months: 2).adding(days: 14), note: String(localized: "Planned vacation"))
        ]
        return p
    }
}
