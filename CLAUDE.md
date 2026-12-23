# Green Card Helper

iPhone app (SwiftUI, iOS 17+) that reminds green card holders of their deadlines and explains the rules in plain English and Spanish. On-device only: no account, no network code, no server.

- `GreenCardCore/`: the rules (`Resources/rules.json`) and every date calculation, as a Swift package with no UI. Tests: `swift test --package-path GreenCardCore`. The app compiles these same files directly (see `project.yml`).
- `GreenCardHelper/`: the SwiftUI app. Project made by XcodeGen from `project.yml` (`xcodegen generate`; the `.xcodeproj` isn't committed).
- Spanish UI text lives in `tools/es_strings.py`; run `python3 tools/es_strings.py` after changing any UI string (CI fails if a string has no translation). Rule text is in `rules.json`, English and Spanish side by side.
- Every rule in `rules.json` has a citation, official source links and a `lastChecked` date. `lawyerReviewed` stays false until an immigration lawyer has checked it. Change a rule and its date calculation together, with a test.
- Dates are `CivilDate` (no time zone). Never do date math on `Date` in the local time zone.
- Never add networking, analytics or third-party SDKs. Demo data (`-demo` launch argument) is never saved.
- Use only made-up data in tests and screenshots.
- TestFlight: `tools/release_testflight.sh` (README, "TestFlight"). Raise `CURRENT_PROJECT_VERSION` in `project.yml` before each upload. Key and issuer IDs come from `ASC_KEY_ID` / `ASC_ISSUER_ID`; never commit them or the key. Upload only when the owner says so. Keep `GreenCardHelper/Resources/PrivacyInfo.xcprivacy` true to what the app does (no tracking, no data collected).

<!-- lab-rules:start -->
## Useful AI Lab rules

This repository is part of the Useful AI Lab (usefulailab.org). The full rules, and the script that checks them, are in the lab's site repo: `docs/lab-rules.md` and `tools/audit-repos.js` in github.com/dcreey/useful-ai-lab. In short:

- No running cost: no paid servers or paid/metered APIs, AI included. No tracking, ads or third-party scripts.
- No secrets in the repo, ever. No private tooling blocks (such as `rtk-instructions`) in committed files.
- Pin everything: actions by commit SHA with the version as a comment, containers by digest, dependencies in a lock file or `==`, tools a workflow installs by version, downloaded binaries by sha256.
- Workflows: top-level `permissions:`, `persist-credentials: false` on checkout, values reach `run:` scripts through `env:`. Keep the Security workflow, CI and Dependabot green.
- Every search, filter, selection and other user action is kept in the URL's query parameters (a site's pages, and an app's web pages and deep links), so reload, back/forward and shared links restore it. Never anything personal (income, usage, copays, names, addresses, health details).
- Where it makes sense, every search result, record or page view has a "Copy for AI" button and Ask Claude / ChatGPT / Grok / Perplexity links, so a person can take what's on screen to their own AI. The site sends nothing itself; personal inputs only by the person's choice, never in a link.
- Every site keeps `sitemap.xml`, `llms.txt` and `robots.txt` current and consistent with the other lab sites, and updates them in the same change as its pages, data files or description. robots.txt allows everyone, AI crawlers included.
- Commit freely; push to main only when the owner says so (main is live).
<!-- lab-rules:end -->
