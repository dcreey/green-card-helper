# Green Card Reminders

iPhone app (SwiftUI, iOS 17+) that reminds green card holders of their deadlines and explains the rules in plain English and Spanish. On-device only: no account, no network code, no server.

- `GreenCardCore/`: the rules (`Resources/rules.json`) and every date calculation, as a Swift package with no UI. Tests: `swift test --package-path GreenCardCore`. The app compiles these same files directly (see `project.yml`).
- `GreenCardHelper/`: the SwiftUI app. Project made by XcodeGen from `project.yml` (`xcodegen generate`; the `.xcodeproj` isn't committed).
- Spanish UI text lives in `tools/es_strings.py`; run `python3 tools/es_strings.py` after changing any UI string (CI fails if a string has no translation). Rule text is in `rules.json`, English and Spanish side by side.
- Every rule in `rules.json` has a citation, official source links and a `lastChecked` date. `lawyerReviewed` stays false until an immigration lawyer has checked it. Change a rule and its date calculation together, with a test.
- Dates are `CivilDate` (no time zone). Never do date math on `Date` in the local time zone.
- Location is optional and off by default (`LocationMonitor.swift`; rules in `GreenCardCore/LocationRules.swift` and `USGeography.swift`, DECISIONS #23–29). Keep it on-device: no `CLGeocoder` or other lookup, no raw coordinates stored (places rounded to 0.01°), no `location` background mode, and the app must work fully without it.
- Never add networking, analytics or third-party SDKs. Demo data (`-demo` launch argument) is never saved.
- Use only made-up data in tests and screenshots.
- TestFlight: `tools/release_testflight.sh` (README, "TestFlight"). Raise `CURRENT_PROJECT_VERSION` in `project.yml` before each upload. Key and issuer IDs come from `ASC_KEY_ID` / `ASC_ISSUER_ID`; never commit them or the key. Upload only when the owner says so. Keep `GreenCardHelper/Resources/PrivacyInfo.xcprivacy` true to what the app does (no tracking, no data collected).

<!-- lab-rules:start -->
## Useful AI Lab rules

This repository is part of the Useful AI Lab (usefulailab.org). The full rules are docs/lab-rules.md in github.com/dcreey/useful-ai-lab; read them before changing this repo. The ones never to break:

- No running cost: no paid servers, no paid or metered APIs (AI included).
- No tracking, ads or third-party scripts.
- No secrets in the repo, ever.
- Pin everything: actions by commit SHA, dependencies in a lock file, tools by version.
- Nothing personal in a URL or link.
- Commit freely; push to main only when the owner says so (main is live).
<!-- lab-rules:end -->
