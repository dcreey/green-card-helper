import CoreLocation
import SwiftUI

extension PlaceWatch.Stay: Identifiable {
    var id: String { "\(place.latitude),\(place.longitude),\(arrived)" }
}

/// Trips → Find trips automatically: the explanation, the choice of mode, the home area and deleting the history.
struct LocationSettingsView: View {
    @EnvironmentObject var store: Store
    @ObservedObject private var monitor = LocationMonitor.shared
    @State private var confirmDelete = false

    var body: some View {
        Form {
            Section {
                Text("The app can notice when your phone is outside the US and add the trip for you, so your days abroad are counted even if you forget. It can also ask if you've moved when you spend 5 days in a row somewhere new in the US, because you must report a new address to USCIS within 10 days.")
                Text("What stays on this phone: the days you were in or outside the US, and your home area and places you stayed, rounded to about 1 km. Your exact location is not saved, and nothing is ever sent anywhere: the app decides \"in the US or not\" on the phone, from a map built into the app.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Section {
                Picker("Find trips automatically", selection: Binding(get: { store.location.mode }, set: { store.setLocationMode($0) })) {
                    Text("Off").tag(LocationMode.off)
                    Text("When I open the app").tag(LocationMode.whenInUse)
                    Text("Also in the background").tag(LocationMode.background)
                }
                .pickerStyle(.inline)
                .labelsHidden()
            } header: {
                Text("Find trips automatically")
            } footer: {
                Text("\"When I open the app\" checks once each time you open it (permission: While Using). \"Also in the background\" also notices big moves while the app is closed, using the phone's low-power location (permission: Always). You can always add, change or delete trips by hand.")
            }
            if store.location.mode != .off {
                Section("Status") {
                    switch monitor.authorization {
                    case .denied, .restricted:
                        Text("Location is off for this app in Settings. Trips won't be found until you allow it.").foregroundStyle(.orange)
                        Link("Open Settings", destination: URL(string: UIApplication.openSettingsURLString)!)
                    case .authorizedWhenInUse where store.location.mode == .background:
                        Text("Background checks need the \"Always\" permission. Until then the app checks only when you open it.").foregroundStyle(.orange)
                        Link("Open Settings", destination: URL(string: UIApplication.openSettingsURLString)!)
                    case .notDetermined:
                        Text("Waiting for your answer to the location permission.").foregroundStyle(.secondary)
                    default:
                        Label("On", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                    }
                    if let home = store.location.places.homeSetOn {
                        LabeledContent("Home area saved", value: home.formatted)
                    } else {
                        Text("Your home area will be saved the next time the app sees you in the US.").foregroundStyle(.secondary)
                    }
                    Button("Use where I am now as my home area") {
                        store.location.setHomeOnNextFix = true
                        monitor.refresh()
                    }
                    if !store.location.places.declined.isEmpty {
                        LabeledContent("Places you said you didn't move to", value: "\(store.location.places.declined.count)")
                    }
                }
            }
            Section {
                Button("Delete location history", role: .destructive) { confirmDelete = true }
            } footer: {
                Text("Removes your home area, the places you stayed and your answers. Trips stay unless you choose to remove the ones the app found.")
            }
        }
        .navigationTitle("Find trips automatically")
        .confirmationDialog("Delete location history?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete location history", role: .destructive) { store.deleteLocationHistory(alsoDetectedTrips: false) }
            Button("Also delete trips the app found", role: .destructive) { store.deleteLocationHistory(alsoDetectedTrips: true) }
        } message: {
            Text("This cannot be undone. Trips you typed or edited are always kept.")
        }
    }
}

/// "Have you moved?" after 5 days in a row somewhere new in the US.
struct MovedQuestionSheet: View {
    @EnvironmentObject var store: Store
    let stay: PlaceWatch.Stay
    @State private var saidYes = false
    @State private var moved: CivilDate

    init(stay: PlaceWatch.Stay) {
        self.stay = stay
        _moved = State(initialValue: stay.arrived)
    }

    var body: some View {
        NavigationStack {
            Form {
                if !saidYes {
                    Section {
                        Text("You've been away from your home area since \(stay.arrived.formatted). Have you moved?").font(.headline)
                        Text("Green card holders must tell USCIS their new address within 10 days of moving.")
                    }
                    Section {
                        Button("Yes, I moved") { saidYes = true }
                        Button("No, I'm just staying here") {
                            NewPlaceRule.declineStay(&store.location.places)
                            store.rescheduleReminders()
                        }
                        Button("Ask me later") {
                            NewPlaceRule.snooze(&store.location.places, today: store.today)
                            store.rescheduleReminders()
                        }
                    } footer: {
                        Text("If you say no, the app won't ask about this place again.")
                    }
                } else {
                    Section {
                        CivilDatePicker(title: "Date you moved", date: $moved, range: Date.distantPast...Date())
                    }
                    Section {
                        Text("Report your new address by \(DeadlineCalculator.addressChangeDue(moved: moved).formatted).").bold()
                        Text("The fastest way is the change-of-address tool in your USCIS online account; it also updates any case you have pending. You can also mail Form AR-11.")
                        Link("Open uscis.gov/ar-11", destination: URL(string: "https://www.uscis.gov/ar-11")!)
                        Text("Moved to a new state? Update \"Living in my state since\" in Help → Edit your details: citizenship needs 3 months there.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("Have you moved?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if saidYes {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Remind me") {
                            NewPlaceRule.acceptMove(&store.location.places, today: store.today)
                            store.profile?.lastMove = moved
                            store.profile?.lastMoveReported = false
                            NotificationScheduler.requestPermission()
                        }
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
