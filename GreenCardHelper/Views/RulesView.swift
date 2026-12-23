import SwiftUI

struct RulesView: View {
    @EnvironmentObject var store: Store
    /// `-rule <id>` opens one rule at launch (used to take screenshots).
    @State private var path: [String] = {
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "-rule"), i + 1 < args.count { return [args[i + 1]] }
        return []
    }()

    var body: some View {
        NavigationStack(path: $path) {
            List {
                Section { DisclaimerBanner() }
                Section {
                    ForEach(store.rules.rules) { rule in
                        let t = rule.text(for: AppLanguage.current)
                        NavigationLink {
                            RuleDetailView(rule: rule)
                        } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(t.title).font(.headline)
                                Text(t.summary).font(.subheadline).foregroundStyle(.secondary)
                            }
                        }
                    }
                } footer: {
                    Text("Rules last checked against official sources on \(CivilDate(iso: store.rules.lastChecked)?.formatted ?? store.rules.lastChecked).")
                }
            }
            .navigationTitle("Rules")
            .navigationDestination(for: String.self) { id in
                if let r = store.rules.rule(id) { RuleDetailView(rule: r) }
            }
        }
    }
}

struct RuleDetailView: View {
    let rule: Rule

    var body: some View {
        let t = rule.text(for: AppLanguage.current)
        List {
            Section {
                Text(t.summary).font(.headline)
                Text(t.body)
            }
            Section("Official sources") {
                ForEach(rule.sources, id: \.url) { s in
                    Link(destination: s.url) {
                        VStack(alignment: .leading) {
                            Text(s.title)
                            Text(s.url.host() ?? "").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                LabeledContent("Law", value: rule.citation)
                LabeledContent("Last checked", value: CivilDate(iso: rule.lastChecked)?.formatted ?? rule.lastChecked)
            }
            Section {
                if !rule.lawyerReviewed {
                    Label("Not yet reviewed by an immigration lawyer.", systemImage: "exclamationmark.bubble").foregroundStyle(.orange)
                }
                DisclaimerBanner()
            }
        }
        .navigationTitle(t.title)
        .navigationBarTitleDisplayMode(.inline)
    }
}
