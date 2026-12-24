import SwiftUI

struct TripsView: View {
    @EnvironmentObject var store: Store
    @State private var editing: Trip?
    @State private var adding = false

    var body: some View {
        NavigationStack {
            List {
                if let p = store.profile {
                    let today = store.today
                    let counter = AbroadCounter(trips: p.trips, today: today)
                    Section {
                        NavigationLink {
                            LocationSettingsView()
                        } label: {
                            LabeledContent {
                                Text(store.location.mode == .off ? String(localized: "Off") : String(localized: "On"))
                            } label: {
                                Label("Find trips automatically", systemImage: "location")
                            }
                        }
                    }
                    Section {
                        LabeledContent("Days abroad, last 5 years", value: "\(counter.daysAbroad(from: today.adding(years: -5), to: today))")
                        LabeledContent("Days abroad, last 3 years", value: "\(counter.daysAbroad(from: today.adding(years: -3), to: today))")
                    } footer: {
                        Text("The day you leave and the day you come back count as days in the US. Add planned trips to see how they change your citizenship date.")
                    }
                    if let t = p.trips.first(where: { $0.returned == nil && $0.departed <= today }) {
                        Section("You are abroad") {
                            LabeledContent("Days abroad so far", value: "\(t.daysAbroad(today: today))")
                            LabeledContent("Back by, to stay at 180 days or fewer", value: Absence.returnBy180(departed: t.departed).formatted)
                            LabeledContent("Back by, to stay under a year", value: Absence.returnByOneYear(departed: t.departed).formatted)
                            Text("More than 6 months away may break continuous residence for citizenship. A year or more breaks it, and without a reentry permit your green card may no longer get you back in.")
                                .font(.footnote)
                            ForEach(["travel-180-days", "continuous-residence", "travel-one-year", "physical-presence", "where-the-us-is"], id: \.self) { id in
                                if let r = store.rules.rule(id) {
                                    NavigationLink(r.text(for: AppLanguage.current).title) { RuleDetailView(rule: r) }.font(.footnote)
                                }
                            }
                        }
                    }
                    Section("Trips") {
                        if p.trips.isEmpty { Text("No trips yet.").foregroundStyle(.secondary) }
                        ForEach(p.trips.sorted { $0.departed > $1.departed }) { t in
                            Button { editing = t } label: { TripRow(trip: t, today: today) }.foregroundStyle(.primary)
                        }
                        .onDelete { idx in
                            let sorted = p.trips.sorted { $0.departed > $1.departed }
                            let ids = Set(idx.map { sorted[$0].id })
                            store.profile?.trips.removeAll { ids.contains($0.id) }
                        }
                    }
                }
            }
            .navigationTitle("Trips")
            .toolbar { Button { adding = true } label: { Label("Add trip", systemImage: "plus") } }
            .sheet(isPresented: $adding) { TripEditor(trip: nil) }
            .sheet(item: $editing) { t in TripEditor(trip: t) }
        }
    }
}

struct TripRow: View {
    let trip: Trip
    let today: CivilDate

    var body: some View {
        let days = trip.daysAbroad(today: today)
        let level = Absence.level(trip, today: today)
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(trip.note.isEmpty ? String(localized: "Trip") : trip.note).font(.headline)
                if let r = trip.returned {
                    Text("\(trip.departed.formatted) – \(r.formatted)").font(.subheadline).foregroundStyle(.secondary)
                } else {
                    Text("Since \(trip.departed.formatted)").font(.subheadline).foregroundStyle(.secondary)
                }
                if trip.isPlanned(today: today) { Text("Planned").font(.caption.bold()).foregroundStyle(Color.accentColor) }
                if trip.detected == true {
                    Label("Found from location: check the dates", systemImage: "location").font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            VStack(alignment: .trailing) {
                Text("\(days)").font(.title3.monospacedDigit().bold())
                Text("days abroad").font(.caption2).foregroundStyle(.secondary)
            }
            .foregroundStyle(level == .oneYearOrMore ? .red : level == .overSixMonths ? .orange : .primary)
        }
    }
}

struct TripEditor: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    let original: Trip?
    @State private var trip: Trip
    @State private var stillAbroad: Bool

    init(trip: Trip?) {
        original = trip
        let today = CivilDate.today()
        let t = trip ?? Trip(departed: today.adding(days: -14), returned: today.adding(days: -7))
        _trip = State(initialValue: t)
        _stillAbroad = State(initialValue: t.returned == nil)
    }

    private var valid: Bool { stillAbroad || (trip.returned ?? trip.departed) >= trip.departed }

    var body: some View {
        NavigationStack {
            Form {
                TextField("Note (optional)", text: $trip.note)
                CivilDatePicker(title: "Left the US", date: $trip.departed)
                Toggle("I'm still abroad", isOn: $stillAbroad)
                if !stillAbroad {
                    CivilDatePicker(title: "Came back", date: Binding(get: { trip.returned ?? trip.departed }, set: { trip.returned = $0 }))
                }
                if !valid { Text("The return date must be on or after the departure date.").foregroundStyle(.red).font(.footnote) }
                Section {
                    let t = stillAbroad ? Trip(departed: trip.departed, returned: nil) : trip
                    LabeledContent("Days abroad", value: "\(t.daysAbroad(today: .today()))")
                    switch Absence.level(t, today: .today()) {
                    case .oneYearOrMore: Text("A year or more: your card is no longer an entry document, and continuous residence for citizenship is broken.").foregroundStyle(.red)
                    case .overSixMonths: Text("Over 180 days: you can be treated as seeking admission when you return, and USCIS presumes a break in continuous residence.").foregroundStyle(.orange)
                    case .none: EmptyView()
                    }
                }
            }
            .navigationTitle(original == nil ? "Add trip" : "Edit trip")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        var t = trip
                        t.detected = nil    // the person has checked it
                        if stillAbroad { t.returned = nil } else if t.returned == nil { t.returned = t.departed }
                        if let i = store.profile?.trips.firstIndex(where: { $0.id == t.id }) {
                            store.profile?.trips[i] = t
                        } else {
                            store.profile?.trips.append(t)
                        }
                        dismiss()
                    }.disabled(!valid)
                }
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
        }
    }
}
