import Foundation
import UserNotifications

/// Turns the reminder plan into local notifications. Local only: nothing leaves the phone, no push server.
enum NotificationScheduler {
    /// Asks once for permission, then schedules: reminders added before the user taps Allow may be dropped.
    static func requestPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
            guard granted else { return }
            DispatchQueue.main.async { MainActor.assumeIsolated { Store.shared.rescheduleReminders() } }
        }
    }

    static func reschedule(for profile: Profile?, places: PlaceWatch? = nil) {
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()
        guard let p = profile else { return }
        let now = Date()
        for r in ReminderPlanner.plan(p, today: .today(), places: places) {
            var comps = DateComponents(year: r.fireOn.year, month: r.fireOn.month, day: r.fireOn.day, hour: 9)
            comps.calendar = Calendar(identifier: .gregorian)
            guard let fire = comps.calendar?.date(from: comps), fire > now else { continue }
            let content = UNMutableNotificationContent()
            let (title, body) = text(for: r)
            content.title = title
            content.body = body
            content.sound = .default
            let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
            center.add(UNNotificationRequest(identifier: r.id, content: content, trigger: trigger))
        }
    }

    /// "Welcome back", right after the app finds from location that a trip has ended. (A departure gets `notifyDeparture`,
    /// sent by `Store` when the trip is saved, for trips found from location and typed in alike.)
    static func notifyNow(_ event: TripDetector.Event) {
        guard case .returned(let t) = event else { return }
        let days = t.daysAbroad(today: .today())
        deliverNow(id: "trip-returned-\(t.id)", title: String(localized: "Welcome back"),
                   body: String(localized: "Trip saved: \(days) days abroad. Check the dates in Trips."))
    }

    /// Sent once when the person leaves the US (found from location, or a trip typed in that is going on today): how long this trip can last before it matters, and the days abroad left before physical presence is at risk.
    static func notifyDeparture(_ p: Profile, trip: Trip) {
        let n = DepartureNotice(p, trip: trip, today: .today())
        deliverNow(id: "trip-departed-\(trip.id)", title: String(localized: "You've left the US"), body: departureText(n))
    }

    static func departureText(_ n: DepartureNotice) -> String {
        let fine = n.fineUntil.formatted, year = n.underAYearUntil.formatted
        var parts = [String(localized: "Under 6 months (back by \(fine)): fine. 6 months to a year (back by \(year)): may break continuous residence for citizenship. A year or more needs a reentry permit (Form I-131) filed before you left; without one, be back by \(year).")]
        if let o = n.fiveYear { parts.append(presenceText(o, path: .fiveYear)) }
        if let o = n.threeYear { parts.append(presenceText(o, path: .threeYear)) }
        if n.oneYearLineComesFirst {
            parts.append(String(localized: "Days in the US for citizenship aren't what limits this trip: the 1-year line comes first."))
        }
        parts.append(String(localized: "Not legal advice."))
        return parts.joined(separator: " ")
    }

    /// Physical presence in the departure notice (DECISIONS #32): an approximate number, and what it assumes.
    static func presenceText(_ o: PresenceOutlook, path: NaturalizationPath) -> String {
        let file = o.fileOn.formatted, left = o.daysLeft
        switch (path, o.enoughFrom) {
        case (.fiveYear, nil):
            return String(localized: "Days in the US for citizenship (913 in 5 years): about \(left) more days abroad would still leave enough to apply on \(file), if you apply as early as allowed and take no other trips.")
        case (.fiveYear, let from?):
            let enough = from.formatted
            return String(localized: "Days in the US for citizenship (913 in 5 years): too few to apply on \(file) even if you come back now; enough from about \(enough), if you take no other trips.")
        case (.threeYear, nil):
            return String(localized: "On the 3-year path (548 in 3 years): about \(left) more days abroad would still leave enough to apply on \(file), if you apply as early as allowed and take no other trips.")
        case (.threeYear, let from?):
            let enough = from.formatted
            return String(localized: "On the 3-year path (548 in 3 years): too few to apply on \(file) even if you come back now; enough from about \(enough), if you take no other trips.")
        }
    }

    /// Delivered at once (no trigger) rather than queued, so it isn't left waiting where rescheduling (which clears pending
    /// requests) would cancel it.
    private static func deliverNow(id: String, title: String, body: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: content, trigger: nil))
    }

    static func text(for r: PlannedReminder) -> (String, String) {
        let d = r.about?.formatted ?? ""
        switch r.kind {
        case .addressChangeSoon:
            return (String(localized: "Report your new address"), String(localized: "You moved. Tell USCIS your new address by \(d) (Form AR-11 or your USCIS account)."))
        case .addressChangeFiveDaysLeft:
            return (String(localized: "5 days left to report your address"), String(localized: "Tell USCIS your new address by \(d): online in your USCIS account, or Form AR-11 by mail."))
        case .addressChangePastDue:
            return (String(localized: "Have you reported your new address?"), String(localized: "The 10 days ended on \(d). Report it now (USCIS account or Form AR-11), then mark it done in the app."))
        case .addressChangeLastDays:
            return (String(localized: "3 days left to report your address"), String(localized: "The deadline to report your new address to USCIS is \(d)."))
        case .renewalOpens:
            return (String(localized: "Time to renew your green card"), String(localized: "Your card expires on \(d). You can now file Form I-90."))
        case .renewalLastMonth:
            return (String(localized: "Your green card expires in 30 days"), String(localized: "Your card expires on \(d). If you haven't filed Form I-90, do it now."))
        case .removalOpens:
            return (String(localized: "You can now remove conditions"), String(localized: "Your 90-day window to file is open. File before your card expires (last day: \(d))."))
        case .removalMonthIn:
            return (String(localized: "Have you filed to remove conditions?"), String(localized: "Your filing window closes on \(d)."))
        case .removalTwoWeeksLeft:
            return (String(localized: "2 weeks left to remove conditions"), String(localized: "If you miss \(d), your status can end automatically. File now or talk to a lawyer."))
        case .age14:
            return (String(localized: "New card needed at 14"), String(localized: "A green card holder who turns 14 needs a new card (Form I-90)."))
        case .selectiveServiceStart:
            return (String(localized: "Selective Service: check you're registered"), String(localized: "Check your registration at sss.gov. If you're not on file, register by \(d)."))
        case .selectiveServiceWeekLeft:
            return (String(localized: "1 week left: Selective Service"), String(localized: "Check your registration at sss.gov. If you're not on file, register by \(d)."))
        case .naturalizationWeekBefore:
            return (String(localized: "Citizenship: 1 week to go"), String(localized: "By this app's count, you can file Form N-400 from \(d). Check the date with USCIS's calculator."))
        case .naturalizationOpens:
            return (String(localized: "You may be able to apply for citizenship"), String(localized: "By this app's count, you can file Form N-400 starting today. Check the date with USCIS's calculator."))
        case .trip150, .trip170:
            return (String(localized: "Your trip is getting long"), String(localized: "Come back by \(d) to stay under 180 days abroad. A trip of more than 6 months may break continuous residence for citizenship."))
        case .trip335, .trip355:
            return (String(localized: "Close to a year abroad"), String(localized: "Come back by \(d) to stay under a year. A year or more breaks continuous residence, and without a reentry permit your card is no longer an entry document."))
        case .presenceLow5:
            return (String(localized: "Days in the US are getting low"), String(localized: "For citizenship you need at least 913 days in the US in the 5 years before you apply. If you stay away, you'll be close to that limit. See Trips."))
        case .presenceLow3:
            return (String(localized: "Days in the US are getting low"), String(localized: "On the 3-year path you need at least 548 days in the US in the 3 years before you apply. If you stay away, you'll be close to that limit."))
        case .newPlaceQuestion:
            return (String(localized: "Have you moved?"), String(localized: "You've been away from home for 5 days. If you moved, you must tell USCIS your new address within 10 days. Open the app to answer."))
        case .reentryPermit:
            return (String(localized: "Long trip coming up"), String(localized: "You leave on \(d). Ask about a reentry permit: you must apply and give fingerprints before you go."))
        case .taxes:
            return (String(localized: "Tax returns are due soon"), String(localized: "As a green card holder you file a US tax return as a resident, usually by April 15."))
        }
    }
}
