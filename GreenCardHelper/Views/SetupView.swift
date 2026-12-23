import SwiftUI

/// First-run setup, and editing later. Everything typed here stays on the phone.
struct SetupView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    let existing: Profile?
    @State private var p: Profile

    init(existing: Profile?) {
        self.existing = existing
        let today = CivilDate.today()
        _p = State(initialValue: existing ?? Profile(residentSince: today.adding(years: -1), cardExpires: today.adding(years: 9)))
    }

    private var datesValid: Bool { p.cardExpires > p.residentSince }

    var body: some View {
        Form {
            if existing == nil {
                Section {
                    Text("Green Card Reminders reminds you of the rules for green card holders and explains them in plain words. Everything you enter stays on this phone: no account, nothing sent anywhere.")
                    DisclaimerBanner()
                }
            }
            Section {
                Picker("Card type", selection: $p.cardType) {
                    Text("10-year card").tag(CardType.tenYear)
                    Text("2-year card (marriage)").tag(CardType.conditionalMarriage)
                    Text("2-year card (investment)").tag(CardType.conditionalInvestor)
                }
                CivilDatePicker(title: "Resident since", date: $p.residentSince)
                CivilDatePicker(title: "Card expires", date: $p.cardExpires)
                if !datesValid {
                    Text("The card must expire after the resident-since date.").foregroundStyle(.red).font(.footnote)
                }
            } header: { Text("Your card") } footer: {
                Text("Both dates are printed on the front of your card.")
            }
            Section {
                OptionalDateRow(toggle: "I'll enter my date of birth", title: "Date of birth", date: $p.birthDate,
                                defaultDate: CivilDate(1990, 1, 1))
                Toggle("Selective Service applies to me (male, lived in the US between 18 and 26)", isOn: $p.selectiveServiceApplies)
                if p.selectiveServiceApplies {
                    Toggle("I have registered", isOn: $p.selectiveServiceRegistered)
                    OptionalDateRow(toggle: "I came to live in the US on a different date", title: "Arrived in the US", date: $p.arrivedInUS,
                                    defaultDate: p.residentSince)
                }
            } header: { Text("About you") } footer: {
                Text("Your date of birth is used only for the Selective Service and age-14 card rules.")
            }
            Section {
                Toggle("Married to and living with a US citizen", isOn: $p.marriedToCitizen)
                if p.marriedToCitizen {
                    CivilDatePicker(title: "Married since", date: Binding(get: { p.marriedSince ?? p.residentSince }, set: { p.marriedSince = $0 }))
                    OptionalDateRow(toggle: "My spouse became a citizen after we married", title: "Spouse a citizen since",
                                    date: $p.spouseCitizenSince, defaultDate: p.marriedSince ?? p.residentSince)
                }
            } header: { Text("Marriage") } footer: {
                Text("Used for the 3-year path to citizenship.")
            }
            Section {
                OptionalDateRow(toggle: "I know when I started living in my state", title: "Living in my state since",
                                date: $p.livingInStateSince, defaultDate: p.residentSince)
            } header: { Text("Where you live") }
            if p.cardType.isConditional {
                Section {
                    OptionalDateRow(toggle: "I already filed to remove conditions", title: "Filed on", date: $p.removalPetitionFiled,
                                    defaultDate: .today())
                }
            } else {
                Section {
                    OptionalDateRow(toggle: "I already filed to renew (I-90)", title: "Filed on", date: $p.renewalFiled, defaultDate: .today())
                }
            }
            Section {
                Button(existing == nil ? "Start" : "Save") {
                    if p.marriedToCitizen && p.marriedSince == nil { p.marriedSince = p.residentSince }
                    store.profile = p
                    NotificationScheduler.requestPermission(thenScheduleFor: store.profile)
                    if existing != nil { dismiss() }
                }
                .disabled(!datesValid)
                .bold()
            }
        }
        .navigationTitle(existing == nil ? "Set up" : "Edit your details")
    }
}
