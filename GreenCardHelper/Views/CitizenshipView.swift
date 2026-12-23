import SwiftUI

struct CitizenshipView: View {
    @EnvironmentObject var store: Store

    var body: some View {
        NavigationStack {
            List {
                Section { DisclaimerBanner() }
                if let p = store.profile {
                    let today = store.today
                    let results = NaturalizationCalculator.all(p, today: today)
                    ForEach(results, id: \.path) { r in
                        Section(r.path == .fiveYear ? "5-year path" : "3-year path (married to a citizen)") {
                            ResultView(result: r, today: today)
                        }
                    }
                    if !p.marriedToCitizen {
                        Section {
                            Text("Married to a US citizen? Add the marriage in Help → Edit your details to see the 3-year path.")
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                    Section("Rules behind this") {
                        ForEach(["naturalization-5-year", "naturalization-3-year", "physical-presence", "continuous-residence", "state-residence", "selective-service"], id: \.self) { id in
                            if let rule = store.rules.rule(id) {
                                NavigationLink(rule.text(for: AppLanguage.current).title) { RuleDetailView(rule: rule) }
                            }
                        }
                        Link("Check with USCIS's early filing calculator", destination: URL(string: "https://www.uscis.gov/early-filing-calculator")!)
                    }
                }
            }
            .navigationTitle("Citizenship")
        }
    }
}

struct ResultView: View {
    let result: NaturalizationResult
    let today: CivilDate

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Earliest filing date").font(.subheadline).foregroundStyle(.secondary)
            Text(result.earliestFiling.formatted).font(.title2.bold())
            if result.earliestFiling <= today {
                Text("By this app's count you can file now.").foregroundStyle(.green).font(.subheadline.bold())
            } else {
                Text("\(today.days(to: result.earliestFiling)) days from today").font(.subheadline)
            }
            Text(reason).font(.footnote).foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
        LabeledContent("Anniversary (\(result.path.years) years)", value: result.anniversary.formatted)
        LabeledContent("90-day early filing from", value: result.earlyFilingDate.formatted)
        VStack(alignment: .leading, spacing: 4) {
            LabeledContent("Days in the US before that date", value: "\(result.presenceAtEarliest) / \(result.presenceRequired)")
            ProgressView(value: min(1, Double(result.presenceAtEarliest) / Double(result.presenceRequired)))
        }
        if let w = result.dateWithoutPresumption {
            LabeledContent("Without having to rebut a break", value: w.formatted)
        }
        ForEach(result.warnings, id: \.self) { w in
            Label(text(for: w), systemImage: "exclamationmark.triangle").font(.footnote).foregroundStyle(.orange)
        }
    }

    private var reason: String {
        switch result.limitingFactor {
        case .earlyFilingWindow: return String(localized: "Set by the 90-day early filing rule: 90 days before your green card anniversary.")
        case .marriage: return String(localized: "Set by your marriage: 3 years of marriage must be complete on the day you file.")
        case .spouseCitizenship: return String(localized: "Set by your spouse's citizenship: they must have been a citizen for the 3 years before you file.")
        case .longAbsence: return String(localized: "Set by a trip of a year or more, which broke continuous residence. This date assumes you can rebut the presumption of a break.")
        case .physicalPresence: return String(localized: "Set by physical presence: you need more days in the US first. This assumes no trips beyond those you entered.")
        }
    }

    private func text(for w: NaturalizationWarning) -> String {
        switch w {
        case let .presumedBreak(days, departed):
            return String(localized: "Trip from \(departed.formatted): \(days) days abroad (more than 6 months). USCIS presumes this broke continuous residence unless you show otherwise.")
        case let .brokenResidence(days, departed):
            return String(localized: "Trip from \(departed.formatted): \(days) days abroad (a year or more). This breaks continuous residence. Talk to a lawyer.")
        case .currentlyAbroad:
            return String(localized: "You are abroad now. The date assumes you come back tomorrow.")
        case let .stateResidence(met):
            return String(localized: "You reach 3 months in your state on \(met.formatted). Early filers may count the 3 months before the interview; check with USCIS.")
        case .noStateDate:
            return String(localized: "You also need 3 months in your state or USCIS district before filing. Add the date in your details to check it.")
        }
    }
}
