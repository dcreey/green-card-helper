import SwiftUI
import UIKit
import UserNotifications

/// Starts location monitoring during launch so iOS delivers background significant-change and visit wakes.
final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        MainActor.assumeIsolated {
            let store = Store.shared
            if !store.isDemo && store.location.mode != .off { LocationMonitor.shared.apply(mode: store.location.mode) }
        }
        return true
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list, .sound])
    }
}

func launchArg(_ flag: String) -> String? {
    let args = ProcessInfo.processInfo.arguments
    guard let i = args.firstIndex(of: flag), i + 1 < args.count else { return nil }
    return args[i + 1]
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
            guard phase == .active && !store.isDemo else { return }
            store.reloadIfNeeded()
            store.rescheduleReminders()
            LocationMonitor.shared.refresh()
        }
    }
}

struct RootView: View {
    @EnvironmentObject var store: Store
    @State private var selectedTab = launchArg("-tab").flatMap(Int.init) ?? 0

    var body: some View {
        // Swiping away "Have you moved?" snoozes it.
        content.sheet(item: Binding(get: { store.profile == nil ? nil : store.movedQuestion },
                                    set: { if $0 == nil && store.movedQuestion != nil { store.snoozeMovedQuestion() } })) {
            MovedQuestionSheet(stay: $0)
        }
    }

    @ViewBuilder private var content: some View {
        if store.profile == nil {
            NavigationStack { SetupView(existing: nil) }
        } else {
            TabView(selection: $selectedTab) {
                TodayView().tabItem { Label("Today", systemImage: "calendar") }.tag(0)
                CitizenshipView().tabItem { Label("Citizenship", systemImage: "flag") }.tag(1)
                TripsView().tabItem { Label("Trips", systemImage: "airplane") }.tag(2)
                RulesView().tabItem { Label("Rules", systemImage: "book") }.tag(3)
                HelpView().tabItem { Label("Help", systemImage: "questionmark.circle") }.tag(4)
            }
        }
    }
}

struct DisclaimerBanner: View {
    var body: some View {
        Label("This app explains the rules. It is not legal advice. For your situation, talk to a lawyer or accredited representative (see Help).",
              systemImage: "info.circle")
            .font(.footnote).foregroundStyle(.secondary)
    }
}

struct CivilDatePicker: View {
    let title: LocalizedStringKey
    @Binding var date: CivilDate
    var range: ClosedRange<Date>?

    var body: some View {
        let binding = Binding<Date>(get: { date.localDate }, set: { date = CivilDate($0) })
        if let range { DatePicker(title, selection: binding, in: range, displayedComponents: .date) }
        else { DatePicker(title, selection: binding, displayedComponents: .date) }
    }
}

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

struct RuleLinks: View {
    @EnvironmentObject var store: Store
    let ids: [String]

    var body: some View {
        ForEach(ids, id: \.self) { id in
            if let rule = store.rules.rule(id) {
                NavigationLink(rule.text(for: AppLanguage.current).title) { RuleDetailView(rule: rule) }
            }
        }
    }
}
