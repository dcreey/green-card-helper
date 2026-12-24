# Green Card Reminders

Reminders and plain-language help for green card holders, so they stay on the right side of the rules. A free iPhone app, in English and Spanish, that runs entirely on the phone: no account, no server, nothing sent anywhere. (On the App Store it is "Green Card Reminders"; the repo and bundle ID keep the original name, GreenCardHelper.)

Project page: https://usefulailab.org/projects/green-card-helper

**Status: proof of concept.** The rules have not been reviewed by an immigration lawyer yet (see [REPORT.md](REPORT.md)). It explains the rules; it is not legal advice.

| Today | Citizenship | Trips | A rule | Help |
| --- | --- | --- | --- | --- |
| ![](docs/screenshots/en-2-today.png) | ![](docs/screenshots/en-3-citizenship.png) | ![](docs/screenshots/en-4-trips.png) | ![](docs/screenshots/en-6-rule-address.png) | ![](docs/screenshots/es-7-help.png) |

## What it does

- **Set up** from your card: card type (10-year, or 2-year from marriage or investment), "resident since" and "expires" dates, and optionally date of birth, marriage to a US citizen and when you moved to your state.
- **Reminders** (local notifications only) for: reporting a new address within 10 days (AR-11), renewing a 10-year card in its last 6 months (I-90), the 90-day window to remove conditions on a 2-year card (I-751 / I-829), a new card at 14, Selective Service, the earliest citizenship filing date, coming back before 180 days or a year abroad, a reentry permit before a long trip, and tax time.
- **Trips**: counts days abroad the way USCIS does (the day you leave and the day you return count as days in the US), warns before 180 days (at about 5 months) and before a year, warns when days in the US for citizenship (913 in 5 years, 548 in 3) are getting low, and includes planned trips so you can see how a trip would move your citizenship date. Add, edit and delete trips by hand.
- **Find trips automatically** (optional, off by default): with location on, the app notices when the phone leaves and comes back to the US and adds the trip for you to check. It decides "in the US or not" on the phone from built-in border data (Natural Earth, no geocoding service), so a trip to Windsor or Tijuana counts; within about 1.5 km of a border river it doesn't guess. When it finds you've left (or you add a trip that has started), it tells you right away how long this trip can last before it matters and how many days abroad are left before the days-in-the-US count for citizenship is at risk. Two modes: only when you open the app (While Using), or also in the background with the phone's low-power location (Always).
- **Have you moved?**: with location on, after 5 days in a row somewhere new in the US (more than 25 km from your home area) it asks. Yes sets the 10-day address reminder (AR-11), which repeats until you mark it done; No means it never asks about that place again.
- **Citizenship**: the earliest N-400 filing date on the 5-year path and, if married to a citizen, the 3-year path: 90-day early filing, marriage and spouse-citizenship dates, physical presence (913 / 548 days), and trips of a year or more. It says which rule set the date.
- **Rules**: 19 rules in plain words, each with its law citation, links to the official sources and the date they were last checked.
- **Help**: says plainly that it is not legal advice and links to free and low-cost legal help (DOJ lists, the National Immigration Legal Services Directory, USCIS's guide to avoiding scams).

## Run it

Needs a Mac with Xcode 16 or later and [XcodeGen](https://github.com/yonaskolb/XcodeGen) 2.45.4.

```sh
xcodegen generate                                  # makes GreenCardHelper.xcodeproj from project.yml
open GreenCardHelper.xcodeproj                     # run on a simulator or phone
swift test --package-path GreenCardCore            # unit tests for every rule and date calculation
python3 tools/es_strings.py                        # after changing UI text: regenerate the Spanish strings
```

## TestFlight

`tools/release_testflight.sh` archives, signs and uploads one build. It runs only from a clean working tree on `main` with `main` pushed, and runs the unit tests first. Raise `CURRENT_PROJECT_VERSION` in `project.yml` and commit before each upload (Apple rejects a repeated build number). It needs the lab's App Store Connect API key in `~/.appstoreconnect/private_keys/AuthKey_<key id>.p8` and the key and issuer IDs in the environment (never in the repo):

```sh
ASC_KEY_ID=... ASC_ISSUER_ID=... tools/release_testflight.sh            # NO_UPLOAD=1 stops after exporting the signed build
```

The app icon is drawn by `swift tools/make_icon.swift GreenCardHelper/Resources/Assets.xcassets/AppIcon.appiconset/icon-1024.png`.

Launch arguments for trying it: `-demo` shows made-up sample data (never saved), `-tab N` opens a tab, `-rule <id>` opens a rule.

Layout: `GreenCardCore/` holds the rules (`Sources/GreenCardCore/Resources/rules.json`) and all date math, with tests; `GreenCardHelper/` is the SwiftUI app. Research, sources and decisions are in [RESEARCH.md](RESEARCH.md), [SOURCES.md](SOURCES.md) and [DECISIONS.md](DECISIONS.md).

## Cost

Nothing to run. The app has no server, no paid services, no AI, no analytics and no ads; reminders are local notifications. Publishing it on the App Store needs an Apple Developer account ($99 a year).

## Privacy

Everything stays on the phone in the app's own storage (encrypted while the phone is locked). The app contains no networking code. Links to official pages open in the browser only when tapped.

Location is off unless you turn it on. When it's on, the app keeps only what the features need: the days you were in or outside the US, your home area and places you stayed rounded to about 1 km, and your "not moved" answers. No trail of locations, no exact coordinates, nothing sent anywhere (not even to a geocoding service). Trips → Find trips automatically → Delete location history removes it; Delete all data removes everything. The App Store privacy label is "Data Not Collected", because nothing leaves the phone. Design and limits: DECISIONS.md #23–29.

## Data sources

- Rules: official sources listed in [SOURCES.md](SOURCES.md) and in each rule.
- US borders with Canada and Mexico: [Natural Earth](https://www.naturalearthdata.com/) 1:10m Admin 0 – Countries, release v5.1.2, **public domain** (no permission or credit needed; credited anyway). `python3 -I tools/make_us_borders.py` downloads the pinned file, checks its SHA-256 and regenerates `GreenCardCore/Sources/GreenCardCore/USBorderData.swift`; only that file is committed and the app never downloads anything. Sea boundaries and coasts are typed in (`USGeography.swift`). DECISIONS #30.

## License

MIT. See [LICENSE](LICENSE). The border data is from Natural Earth, which is in the public domain.
