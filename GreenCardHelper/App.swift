import SwiftUI
import UIKit
import UserNotifications

/// Starts location monitoring at launch when it's on. iOS relaunches the app in the background for significant-change
/// and visit events, and only delivers them to a location manager created during launch, so this can't wait for a view.
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        // Lets notices sent while the app is open (such as "You've left the US" after adding a trip) show as banners.
        UNUserNotificationCenter.current().delegate = self
        MainActor.assumeIsolated {
            let store = Store.shared
            if !store.isDemo && store.location.mode != .off { LocationMonitor.shared.apply(mode: store.location.mode) }
        }
        return true
    }
}

extension AppDelegate: UNUserNotificationCenterDelegate {
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list, .sound])
    }
}

@main
struct GreenCardHelperApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var store = Store.shared
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView().environmentObject(store)
        }
        .onChange(of: scenePhase) { _, phase in
            // Refresh reminders each time the app opens: dates like "next April 1" and the 40-reminder window move on.
            guard phase == .active && !store.isDemo else { return }
            store.reloadIfNeeded()
            store.rescheduleReminders()
            LocationMonitor.shared.refresh()
        }
    }
}

struct RootView: View {
    @EnvironmentObject var store: Store

    var body: some View {
        // "Have you moved?" after 5 days in a row somewhere new. Swiping it away means "ask me later".
        content.sheet(item: Binding(get: { store.profile == nil ? nil : store.movedQuestion },
                                    set: { if $0 == nil && store.movedQuestion != nil { NewPlaceRule.snooze(&store.location.places, today: store.today) } })) { stay in
            MovedQuestionSheet(stay: stay)
        }
    }

    @ViewBuilder private var content: some View {
        if store.profile == nil {
            NavigationStack { SetupView(existing: nil) }
        } else {
            TabView(selection: initialTab) {
                TodayView().tabItem { Label("Today", systemImage: "calendar") }.tag(0)
                CitizenshipView().tabItem { Label("Citizenship", systemImage: "flag") }.tag(1)
                TripsView().tabItem { Label("Trips", systemImage: "airplane") }.tag(2)
                RulesView().tabItem { Label("Rules", systemImage: "book") }.tag(3)
                HelpView().tabItem { Label("Help", systemImage: "questionmark.circle") }.tag(4)
            }
        }
    }

    /// `-tab N` picks the starting tab (used to take screenshots).
    private var initialTab: Binding<Int> {
        Binding(get: { selectedTab }, set: { selectedTab = $0 })
    }
    @State private var selectedTab: Int = {
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "-tab"), i + 1 < args.count, let n = Int(args[i + 1]) { return n }
        return 0
    }()
}

/// The short "not legal advice" line shown at the top of the main screens.
struct DisclaimerBanner: View {
    var body: some View {
        Label("This app explains the rules. It is not legal advice. For your situation, talk to a lawyer or accredited representative (see Help).",
              systemImage: "info.circle")
            .font(.footnote)
            .foregroundStyle(.secondary)
    }
}

/// A DatePicker bound to a CivilDate.
struct CivilDatePicker: View {
    let title: LocalizedStringKey
    @Binding var date: CivilDate
    var range: ClosedRange<Date>?

    var body: some View {
        let binding = Binding<Date>(get: { date.localDate }, set: { date = CivilDate($0) })
        if let range {
            DatePicker(title, selection: binding, in: range, displayedComponents: .date)
        } else {
            DatePicker(title, selection: binding, displayedComponents: .date)
        }
    }
}

/// A toggle plus a date, for optional dates.
struct OptionalDateRow: View {
    let toggle: LocalizedStringKey
    let title: LocalizedStringKey
    @Binding var date: CivilDate?
    var defaultDate: CivilDate

    var body: some View {
        Toggle(toggle, isOn: Binding(get: { date != nil }, set: { date = $0 ? (date ?? defaultDate) : nil }))
        if date != nil {
            CivilDatePicker(title: title, date: Binding(get: { date ?? defaultDate }, set: { date = $0 }))
        }
    }
}
