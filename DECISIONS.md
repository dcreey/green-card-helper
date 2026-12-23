# Decisions (made overnight without the owner; each can be reversed)

1. **February 29 anniversaries become March 1.** "Resident since February 29, 2024" + 5 years = March 1, 2029 (Foundation would say February 28). The later day means a filing date can never be a day too early; USCIS's calculator may say February 28. Lawyer to confirm. (`CivilDate.adding(years:)`)
2. **Thresholds are day counts, not calendar months.** 181+ days abroad = "over 180 days" and "more than 6 months"; 365+ = "a year or more." In a leap year this warns one day earlier than a calendar year would. Conservative on purpose.
3. **Departure and return days count as days in the US**, as USCIS says for physical presence. Applied to every count (180 days, 6 months, 1 year too), though the Policy Manual says it for physical presence only.
4. **I-751/I-829 window = expiry − 90 days through expiry − 1 day** (exactly 90 days, the same counting as USCIS's N-400 example). The app calls the day before expiry the last day, though USCIS may accept a filing dated on the expiry date.
5. **I-90 window opens on the first day from which 6 calendar months later reaches the expiry date** (August 31 expiry → March 1).
6. **No 90-day early filing on top of the post-absence date** (return + 4 years 1 day). No source says early filing applies there; leaving it off can only make the date later.
7. **Physical presence is counted only from the resident-since date.** When filing 90 days early, the 5-year look-back reaches before the green card; those days aren't counted as present.
8. **State residence doesn't move the date, it warns.** For early filers USCIS bases jurisdiction on the 3 months before the interview, so the app shows when 3 months is reached rather than pushing the date.
9. **3-year path**: marriage + 3 years and spouse's citizenship + 3 years must be complete on the filing day; the 90-day window shortens only the green card period.
10. **Ongoing trips are assumed to end tomorrow** for date calculations, with a warning. Planned (future) trips are included, so the Trips tab doubles as a "what if" tool.
11. **Engine as a Swift package, compiled straight into the app.** `GreenCardCore` holds the rules and date math with no UI so `swift test` runs on a Mac without a simulator (needed tonight, see REPORT.md), in CI, and for anyone porting it. The app compiles the same source files rather than linking the package, so nothing needs to be `public`.
12. **No Xcode test target**: the unit tests are the package tests (`swift test`). UI tests are a next step.
13. **Rules as one bundled JSON file**, English and Spanish side by side, each with citation, sources (each marked verified or not), `lastChecked`, and `lawyerReviewed: false`. No remote updates (that would need a network call); a rule change ships as an app update.
14. **Spanish UI strings via `Localizable.strings` generated from `tools/es_strings.py`** (English text as the key) instead of a String Catalog: a String Catalog only fills itself in inside the Xcode app, and xcodebuild's export missed most strings. CI fails if any UI string lacks Spanish.
15. **Selective Service asks "applies to me (male…)"** rather than asking sex directly, and the reminder says "check you're registered" because registration is becoming automatic (FY2026 NDAA) and its rollout was unsettled on 2026-12-22.
16. **Reminders at 9 a.m. local**, at most 40 pending (iOS allows 64), only future ones; rescheduled from scratch on every change.
17. **Demo mode** (`-demo` launch argument) shows made-up data for screenshots and is never saved or turned into reminders.
18. **Storage**: one JSON file in Application Support with complete file protection. No iCloud sync (would add an account dependency); export/backup is a next step.
19. **Legal help links**: the two DOJ lists USCIS points to, the nonprofit National Immigration Legal Services Directory, and USCIS's "find legal services / avoid scams" page. No paid lawyer directories.
20. **Bundle ID `org.usefulailab.GreenCardHelper`**, no development team set (the owner sets signing when publishing). MIT license, copyright Dylan Yurgionas like the other lab repos.
21. **Not included on purpose**: case-status tracking (needs the network), filing anything, civics test practice (other free apps do it well), and a decision engine for complex cases (arrests, removal, abandonment): those go to the legal help screen.
