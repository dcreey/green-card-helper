import Foundation
import SwiftUI
import UIKit

/// On-device store: `profile.json` uses complete protection; `location.json` stays readable after first unlock for background wakes.
@MainActor
final class Store: ObservableObject {
    static let shared = Store()

    @Published var profile: Profile? {
        didSet {
            guard !isDemo, !profileUnreadable, !suppressPersistence else { return }
            if let p = profile { write(p, to: fileURL, protection: .completeFileProtection) }
            else { try? FileManager.default.removeItem(at: fileURL) }
            rescheduleReminders()
            if let old = oldValue, let p = profile {
                for t in DepartureNotice.newDepartures(before: old.trips, after: p.trips, today: today) {
                    NotificationScheduler.notifyDeparture(p, trip: t)
                }
            }
        }
    }
    @Published var location = LocationData() {
        didSet {
            guard !isDemo, !locationUnreadable, !suppressPersistence else { return }
            write(location, to: locationURL, protection: .completeFileProtectionUntilFirstUserAuthentication)
        }
    }
    let isDemo = ProcessInfo.processInfo.arguments.contains("-demo")
    let rules = RuleBook.load()

    private let fileURL: URL
    private let locationURL: URL
    private var profileUnreadable = false
    private var locationUnreadable = false
    private var suppressPersistence = false
    private var unlockObserver: NSObjectProtocol?

    private init() {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        fileURL = dir.appendingPathComponent("profile.json")
        locationURL = dir.appendingPathComponent("location.json")
        if isDemo {
            profile = Store.demoProfile(today: .today())
        } else {
            loadFiles()
            unlockObserver = NotificationCenter.default.addObserver(forName: UIApplication.protectedDataDidBecomeAvailableNotification,
                                                                    object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.reloadIfNeeded() }
            }
        }
    }

    var today: CivilDate { .today() }

    private func write<T: Encodable>(_ value: T, to url: URL, protection: Data.WritingOptions) {
        if let data = try? JSONEncoder().encode(value) { try? data.write(to: url, options: [.atomic, protection]) }
    }

    private func load<T: Decodable>(_ type: T.Type, from url: URL, unreadable: inout Bool, locked: Bool) -> T? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        if let data = try? Data(contentsOf: url), let value = try? JSONDecoder().decode(type, from: data) {
            unreadable = false
            return value
        }
        unreadable = locked
        return nil
    }

    private func loadFiles() {
        suppressPersistence = true
        defer { suppressPersistence = false }
        let locked = !UIApplication.shared.isProtectedDataAvailable
        if let l = load(LocationData.self, from: locationURL, unreadable: &locationUnreadable, locked: locked) { location = l }
        if let p = load(Profile.self, from: fileURL, unreadable: &profileUnreadable, locked: locked) { profile = p }
    }

    func reloadIfNeeded() {
        guard !isDemo else { return }
        let hadUnreadable = profileUnreadable || locationUnreadable
        if hadUnreadable {
            let queued = location.queue
            loadFiles()
            if !locationUnreadable && !queued.isEmpty { location.queue += queued }
        }
        applyLocationQueue()
        if hadUnreadable && !profileUnreadable && profile != nil { rescheduleReminders() }
    }

    func rescheduleReminders() {
        guard !isDemo else { return }
        NotificationScheduler.reschedule(for: profile, places: location.mode == .background ? location.places : nil)
    }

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
        for e in events { NotificationScheduler.notifyNow(e) }
    }

    var movedQuestion: PlaceWatch.Stay? {
        location.mode == .off ? nil : NewPlaceRule.question(location.places, today: today, needsSighting: location.mode == .whenInUse)
    }

    func setLocationMode(_ mode: LocationMode) {
        location.mode = mode
        if mode == .off { location.queue = [] }
        LocationMonitor.shared.apply(mode: mode)
        rescheduleReminders()
    }

    func deleteLocationHistory(alsoDetectedTrips: Bool) {
        var data = location, trips = profile?.trips ?? []
        LocationProcessor.deleteHistory(&data, trips: &trips, alsoDetectedTrips: alsoDetectedTrips)
        location = data
        if alsoDetectedTrips, profile != nil { profile?.trips = trips } else { rescheduleReminders() }
    }

    func recordMove(_ date: CivilDate) {
        guard var p = profile else { return }
        p.lastMove = date; p.lastMoveReported = false
        profile = p
    }

    func snoozeMovedQuestion() { NewPlaceRule.snooze(&location.places, today: today); rescheduleReminders() }
    func declineMovedQuestion() { NewPlaceRule.declineStay(&location.places); rescheduleReminders() }
    func acceptMovedQuestion(moved: CivilDate) { NewPlaceRule.acceptMove(&location.places, today: today); recordMove(moved) }

    func deleteEverything() {
        LocationMonitor.shared.apply(mode: .off)
        suppressPersistence = true
        defer { suppressPersistence = false }
        locationUnreadable = false; profileUnreadable = false
        location = LocationData(); profile = nil
        try? FileManager.default.removeItem(at: locationURL)
        try? FileManager.default.removeItem(at: fileURL)
        rescheduleReminders()
    }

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
