import SwiftUI

struct TodayView: View {
    @EnvironmentObject var store: Store
    @State private var showMove = false

    var body: some View {
        NavigationStack {
            List {
                Section { DisclaimerBanner() }
                if let p = store.profile {
                    let today = store.today
                    Section {
                        Button { showMove = true } label: {
                            Label("I moved", systemImage: "house")
                        }
                        if let m = p.lastMove, !p.lastMoveReported {
                            Button {
                                store.profile?.lastMoveReported = true
                            } label: {
                                Label("I reported my move of \(m.formatted) to USCIS", systemImage: "checkmark.circle")
                            }
                        }
                    } footer: { Text("Moved? You have 10 days to tell USCIS. Tap to set a reminder.") }

                    Section("Coming up") {
                        ForEach(DeadlineCalculator.all(p, today: today)) { d in
                            NavigationLink {
                                if let r = store.rules.rule(d.ruleID) { RuleDetailView(rule: r) }
                            } label: {
                                DeadlineRow(deadline: d, profile: p, today: today)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Green Card Reminders")
            .sheet(isPresented: $showMove) { MovedSheet() }
        }
    }
}

struct DeadlineRow: View {
    let deadline: Deadline
    let profile: Profile
    let today: CivilDate

    var body: some View {
        let (title, detail) = DeadlineRow.text(deadline, profile: profile, today: today)
        let state = DeadlineRow.state(deadline, today: today)
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: state.icon).foregroundStyle(state.color).font(.title3).frame(width: 28)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline)
                Text(detail).font(.subheadline).foregroundStyle(.secondary)
                if let label = state.label { Text(label).font(.caption.bold()).foregroundStyle(state.color) }
            }
        }
        .padding(.vertical, 4)
    }

    struct State { var icon: String; var color: Color; var label: String? }

    static func state(_ d: Deadline, today: CivilDate) -> State {
        if let due = d.due {
            if due < today && d.kind == .selectiveService {
                // Late registration is still accepted until the 26th birthday (sss.gov).
                return State(icon: "exclamationmark.triangle.fill", color: .orange, label: String(localized: "Late: you can still register until you turn 26"))
            }
            if due < today { return State(icon: "exclamationmark.triangle.fill", color: .red, label: String(localized: "Past due: get help now")) }
            if d.opens <= today {
                let left = today.days(to: due)
                return State(icon: "clock.fill", color: .orange, label: String(localized: "Open now: \(left) days left"))
            }
        } else if d.opens <= today {
            return State(icon: "checkmark.seal.fill", color: .green, label: String(localized: "Now"))
        }
        let until = today.days(to: d.opens)
        return State(icon: "calendar", color: .accentColor, label: String(localized: "In \(until) days"))
    }

    static func text(_ d: Deadline, profile p: Profile, today: CivilDate) -> (String, String) {
        let opens = d.opens.formatted, due = d.due?.formatted ?? ""
        switch d.kind {
        case .addressChange:
            return (String(localized: "Report your new address (AR-11)"), String(localized: "By \(due). Online in your USCIS account, or by mail on Form AR-11."))
        case .cardRenewal:
            return (String(localized: "Renew your card (I-90)"), String(localized: "You can file from \(opens). Your card expires on \(p.cardExpires.formatted)."))
        case .removeConditions:
            let form = p.cardType.removalForm ?? "I-751"
            return (String(localized: "Remove conditions (\(form))"), String(localized: "File between \(opens) and \(due). Missing it can end your status."))
        case .age14Replacement:
            return (String(localized: "New card at age 14 (I-90)"), String(localized: "Turns 14 on \(opens)."))
        case .selectiveService:
            return (String(localized: "Selective Service: check you're registered"), String(localized: "Check or register by \(due), free at sss.gov. Registration is becoming automatic."))
        case .naturalization:
            return (String(localized: "Apply for citizenship (N-400)"), String(localized: "Earliest filing date by this app's count: \(opens). See Citizenship."))
        case .reentryPermit:
            return (String(localized: "Reentry permit for your long trip"), String(localized: "Apply before you leave on \(p.trips.first { $0.departed.adding(days: -90) == d.opens }?.departed.formatted ?? due). You must give fingerprints in the US first."))
        case .tripReturn180:
            return (String(localized: "Come back within 180 days"), String(localized: "Return by \(opens) to stay at 180 days abroad or fewer."))
        case .tripReturnOneYear:
            return (String(localized: "Come back within a year"), String(localized: "Return by \(opens). After a year away your card no longer gets you back in."))
        }
    }
}

struct MovedSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var moved = CivilDate.today()

    var body: some View {
        NavigationStack {
            Form {
                CivilDatePicker(title: "Date you moved", date: $moved, range: Date.distantPast...Date())
                Section {
                    Text("Report your new address by \(DeadlineCalculator.addressChangeDue(moved: moved).formatted).").bold()
                    Text("The fastest way is the change-of-address tool in your USCIS online account; it also updates any case you have pending. You can also mail Form AR-11.")
                    Link("Open uscis.gov/ar-11", destination: URL(string: "https://www.uscis.gov/ar-11")!)
                }
            }
            .navigationTitle("I moved")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Remind me") {
                        store.profile?.lastMove = moved
                        store.profile?.lastMoveReported = false
                        NotificationScheduler.requestPermission(thenScheduleFor: store.profile)
                        dismiss()
                    }
                }
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
        }
    }
}
