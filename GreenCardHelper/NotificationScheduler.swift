import Foundation
import UserNotifications

/// Turns the reminder plan into local notifications. Local only: nothing leaves the phone, no push server.
enum NotificationScheduler {
    /// Asks once for permission, then schedules: reminders added before the user taps Allow may be dropped.
    static func requestPermission(thenScheduleFor profile: Profile?) {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
            guard granted else { return }
            DispatchQueue.main.async { reschedule(for: profile) }
        }
    }

    static func reschedule(for profile: Profile?) {
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()
        guard let p = profile else { return }
        let now = Date()
        for r in ReminderPlanner.plan(p, today: .today()) {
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

    static func text(for r: PlannedReminder) -> (String, String) {
        let d = r.about?.formatted ?? ""
        switch r.kind {
        case .addressChangeSoon:
            return (String(localized: "Report your new address"), String(localized: "You moved. Tell USCIS your new address by \(d) (Form AR-11 or your USCIS account)."))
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
            return (String(localized: "Your trip is getting long"), String(localized: "Come back by \(d) to stay under 180 days abroad."))
        case .trip335, .trip355:
            return (String(localized: "Close to a year abroad"), String(localized: "Come back by \(d) to stay under a year. After a year your card is no longer an entry document."))
        case .reentryPermit:
            return (String(localized: "Long trip coming up"), String(localized: "You leave on \(d). Ask about a reentry permit: you must apply and give fingerprints before you go."))
        case .taxes:
            return (String(localized: "Tax returns are due soon"), String(localized: "As a green card holder you file a US tax return as a resident, usually by April 15."))
        }
    }
}
