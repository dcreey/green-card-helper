import SwiftUI

/// Free and low-cost legal help directories. Official (Department of Justice, USCIS) first, then the nonprofit directory.
struct LegalHelp: Identifiable {
    let name: LocalizedStringKey
    let detail: LocalizedStringKey
    let url: URL
    var id: URL { url }

    static let directories: [LegalHelp] = [
        LegalHelp(name: "DOJ: free legal service providers",
                  detail: "The Justice Department's list of organizations and lawyers that give free (pro bono) immigration help, by state.",
                  url: URL(string: "https://www.justice.gov/eoir/list-pro-bono-legal-service-providers")!),
        LegalHelp(name: "DOJ: recognized organizations and accredited representatives",
                  detail: "Nonprofits approved to give immigration legal help, often at low cost.",
                  url: URL(string: "https://www.justice.gov/eoir/recognition-accreditation-roster-reports")!),
        LegalHelp(name: "National Immigration Legal Services Directory",
                  detail: "Search nonprofit free or low-cost immigration legal services near you (Immigration Advocates Network).",
                  url: URL(string: "https://www.immigrationadvocates.org/legaldirectory/")!),
        LegalHelp(name: "USCIS: find legal services and avoid scams",
                  detail: "Who can legally help you, and how to avoid notarios and other scams.",
                  url: URL(string: "https://www.uscis.gov/scams-fraud-and-misconduct/avoid-scams/find-legal-services")!)
    ]
}

struct HelpView: View {
    @EnvironmentObject var store: Store
    @State private var editing = false
    @State private var confirmDelete = false

    var body: some View {
        NavigationStack {
            List {
                Section("Not legal advice") {
                    Text("This app explains general rules from official sources and reminds you of dates. It is not legal advice, does not file anything for you, and cannot decide your case. Rules change, and your situation may have details the app doesn't know about (for example arrests, long trips, past immigration problems, or military service). Check important dates with USCIS and get help from a lawyer or a DOJ-accredited representative.")
                    Text("Only lawyers and DOJ-accredited representatives may give immigration legal advice. \"Notarios\" and immigration consultants may not.")
                        .font(.footnote)
                }
                Section("Free and low-cost legal help") {
                    ForEach(LegalHelp.directories) { d in
                        Link(destination: d.url) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(d.name).font(.headline)
                                Text(d.detail).font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                Section("Your details") {
                    Button("Edit your details") { editing = true }
                    Button("Delete all data", role: .destructive) { confirmDelete = true }
                }
                Section("Privacy") {
                    Text("Everything you enter stays on this phone, in the app's own storage. There is no account, no server, no tracking and no ads. The app contains no networking code; links open in your browser only when you tap them. Reminders are local notifications created on the phone. Location is off unless you turn on Find trips automatically; then the app keeps only the days you were in or outside the US and areas rounded to about 1 km, decided on the phone, and you can delete that history at any time (Trips → Find trips automatically).")
                }
                Section {
                    Link("About this project (usefulailab.org)", destination: URL(string: "https://usefulailab.org/projects/green-card-helper")!)
                    Text("Free and open source (MIT license). Made by the Useful AI Lab.").font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Help")
            .sheet(isPresented: $editing) {
                NavigationStack {
                    SetupView(existing: store.profile)
                        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { editing = false } } }
                }
            }
            .confirmationDialog("Delete all data?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete everything", role: .destructive) { store.deleteEverything() }
            } message: {
                Text("Your details, trips and reminders will be removed from this phone. This cannot be undone.")
            }
        }
    }
}
