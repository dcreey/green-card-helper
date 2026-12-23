# Report: Green Card Helper proof of concept (2026-12-22)

## Summary

A working iPhone app (SwiftUI, iOS 17+, English and Spanish) that sets up from a person's green card, schedules local reminders for every dated obligation found in the research, counts days abroad the way USCIS does, shows the earliest citizenship filing date on the 5-year and 3-year paths and says which rule set it, explains 18 rules in plain words with citations, official links and last-checked dates, says it is not legal advice, and links to free legal help. No account, no network code, no cost to run.

- 51 unit tests for the date calculations and rule data: all pass (`swift test --package-path GreenCardCore`).
- The app builds with `xcodebuild` (Xcode 27.3, iOS Simulator SDK) and runs in its own simulator (`green-card-helper`, iPhone 17, iOS 26.5). Screenshots of every screen in English and Spanish are in `docs/screenshots/`.
- Rule text has **not** been reviewed by a lawyer. Every rule says so in the app.

## What I found

- **The citizenship countdown is already served; the rest isn't.** N400Tracker (free + $4.99, on-device, 6 languages) and Green Card Trips (subscription) count days abroad and estimate the N-400 date. None of the apps surveyed covers the 10-day address rule, the I-90 window, the I-751/I-829 90-day window (the costliest deadline to miss: status ends automatically), the age-14 card, Selective Service, the voting trap or tax residency, and none is open source or shows a source for each rule. That is this app's gap to fill. Details in RESEARCH.md.
- **USCIS's own worked example pins the early-filing math**: a June 10, 2010 anniversary gives March 12, 2010, i.e. anniversary minus 90 calendar days. It's the first unit test.
- **Several things existing calculators simplify** that this app handles: the 3-year path needs 3 full years of marriage *and* of the spouse's citizenship on the filing day (the 90-day window doesn't shorten those); a trip of a year or more pushes the date to return + 4 years 1 day (2 years 1 day on the 3-year path); physical presence is counted backward from the filing date and can push the date later; departure and return days count as present.
- **Selective Service is changing right now.** The FY2026 NDAA (December 2025) makes registration automatic from about December 18, 2026; reports conflict on whether the implementing rule is final, and sss.gov now splits its pages at men born on or after December 18, 2000. The app tells men to check their status at sss.gov instead of assuming.
- **Sources that blocked automated reading**: eCFR (regulation text read on Cornell LII instead), USCIS's early filing calculator and the State Department SB-1 page (HTTP 403). These are marked unverified in `rules.json` and SOURCES.md.

## What works (verified)

- Setup screen; editing details; deleting all data (Help).
- Today: upcoming deadlines sorted by date with "open now: N days left", "in N days", "past due" (red) and, for Selective Service under 26, "late: you can still register" (orange). "I moved" sets the 10-day AR-11 deadline and reminders.
- Citizenship: both paths, the limiting rule, anniversary and 90-day date, days present vs required with a progress bar, warnings (presumed break, broken residence, abroad now, state residence).
- Trips: days abroad in the last 5 and 3 years, current-trip return-by dates, add/edit/delete, planned trips feed the citizenship date.
- Rules: list and detail with official links, citation, last-checked date, "not yet reviewed by an immigration lawyer."
- Spanish: every UI string and every rule translated; dates formatted in Spanish; checked on screen (`docs/screenshots/es-*.png`). CI fails if a string lacks a translation.
- Demo data (`-demo`) is never saved: found and fixed a bug where it overwrote the saved profile.
- SwiftLint (the lab's mistake-only rules) is clean.

## What doesn't, or wasn't verified

- **Xcode on this Mac isn't fully set up**: Xcode 27.3 needs its first-launch system components (CoreSimulator 1215.3; 1174.21 is installed), which need an administrator. Until then `xcrun simctl` and `xcodebuild test`/`run` on a simulator hang or refuse ("Simulator device support disabled"). I worked around it: built with `xcodebuild build`, then installed, launched and screenshotted with the system `simctl` binary directly, and ran the unit tests on the Mac with `swift test` (the engine is a Swift package for this reason). Several `xcodebuild -runFirstLaunch` processes are waiting on this Mac (some started by other sessions); I stopped only my own tasks. **The owner should run Xcode once (or `sudo xcodebuild -runFirstLaunch`).**
- **Notifications weren't seen firing.** The reminder plan is unit-tested, but granting notification permission needs a tap in the simulator, and the simulator tap tool also needs the Xcode setup above. The scheduling code (`NotificationScheduler`) is untested on a device.
- **No UI tests, and no tapping through the setup flow**: screens were checked by launching into each state (`-demo`, `-tab`, `-rule`, and a made-up profile file), not by tapping.
- CI and Dependabot files are written but have never run (no GitHub repo yet). CI runs `swift test` on a macOS runner, an XcodeGen build, SwiftLint and the Spanish check.
- No app icon yet; the "Check it with AI" section needs the repo to be public and listed in `projects.js`.

## What an immigration lawyer must check

Every rule in `GreenCardCore/Sources/GreenCardCore/Resources/rules.json` (English and Spanish), then set `lawyerReviewed: true` per rule. In particular:

1. **Early filing math**: earliest N-400 = anniversary − 90 days, and February 29 resident-since dates rolled to March 1 (USCIS's calculator may say February 28).
2. **After a 1-year absence**: whether 90-day early filing can be applied on top of "4 years and 1 day after returning" (the app doesn't), and whether the app should show 4y1d or 4y6m as the headline date (it shows 4y1d with a warning, and 4y6m beside it).
3. **Day counting**: departure and return days counted as days in the US for *all* thresholds (USCIS says this for physical presence); 181+ days = "more than 6 months" and "in excess of 180 days"; 365+ days = "1 year or more."
4. **Physical presence look-back** when filing early: counted over the N years before the filing date, only from the resident-since date.
5. **3-year path**: marriage and spouse's citizenship must each total 3 years on the filing day; what to show after a separation, a spouse's naturalization mid-way, or a divorce.
6. **State residence for early filers**: the app warns rather than moving the date, relying on "the three-month period immediately preceding the examination."
7. **I-751/I-829 window**: expiry − 90 days through the day before expiry; the 48-month I-751 extension; that a joint filing before the window "may be rejected"; whether to say anything about I-829 extensions (the app says nothing).
8. **I-90**: the 6-month window rule for month-end dates; the 36-month receipt extension; the age-14 rule and how soon after the birthday to file.
9. **Travel wording**: "treated as seeking admission" after 180 days, abandonment risk on shorter trips, reentry permit (filed in the US, biometrics before leaving, 2 years, not renewable abroad), SB-1, N-470.
10. **Selective Service**: the automatic-registration change and what LPRs must do now; the 26–31 explanation for naturalization; the "applies to me (male…)" question wording.
11. **Voting and false claims of citizenship**: the app quotes USCIS that permanent residents cannot vote in elections; some localities allow noncitizen voting in local elections.
12. **Tax residency**: the plain-language summary (worldwide income, treaty tie-breaker as abandonment evidence, expatriation tax for long-term residents). A tax professional should also check this one.
13. **The disclaimer and the legal-help list** (DOJ pro bono list, DOJ recognized organizations/accredited representatives, National Immigration Legal Services Directory, USCIS scam guide), and the Spanish translations of all of the above (ideally by a Spanish-speaking practitioner).
14. **Anything the app should refuse to calculate** and send to legal help instead (arrests or convictions, prior removal, military service, long absences already taken, conditional residents whose I-751 is pending at naturalization, etc.).

## Next steps

1. Run Xcode's first-launch setup on this Mac; then add a UI test for setup → Today, and check notifications fire on a device.
2. Find an immigration lawyer or legal aid group to review the rules (the project page already asks for this); record reviewer and date per rule.
3. App icon, then a TestFlight build.
4. Publish the repo, add it to `projects.js` `links`, and let CI and the Security workflow run.
5. Export/import of trips (CSV) so people can move phones without an account; an N-400 travel-history export.
6. More languages (Chinese, Tagalog, Vietnamese, Portuguese, Arabic are common among new LPRs), and VoiceOver and Dynamic Type checks.
7. Re-check every source on a schedule (the `lastChecked` dates) and when USCIS fees, forms or the Selective Service rule change.
