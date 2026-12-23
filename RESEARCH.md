# Research: the rules green card holders trip over

Researched 2026-12-22 from official sources (USCIS pages and Policy Manual, the statute and regulations as published by Cornell's Legal Information Institute, IRS, Selective Service). eCFR (ecfr.gov) blocks automated reading behind a check page, so regulation text was read on Cornell LII instead; a lawyer should confirm against the official eCFR. The State Department returning-resident page and USCIS's early filing calculator refused automated requests (HTTP 403) and are cited but marked unverified. Every rule below is stored in `GreenCardCore/Sources/GreenCardCore/Resources/rules.json` with its citation, source links and last-checked date. Nothing here is legal advice.

## 1. Address change (AR-11): 10 days

- **Rule.** Every noncitizen must report each change of address "within ten days" (INA 265(a), 8 U.S.C. 1305(a)). Failing to is a misdemeanor (fine up to $200 and/or up to 30 days) and can be grounds for removal unless "reasonably excusable or not willful" (8 U.S.C. 1306(b)).
- **How.** USCIS (uscis.gov/ar-11): the change-of-address tool in a USCIS online account meets the legal requirement and updates pending cases almost immediately; a paper AR-11 also meets it but does not update pending cases. A and G visa holders and visa-waiver visitors are exempt; VAWA, T and U applicants use other procedures.
- **App.** "I moved" asks the move date and shows/reminds the deadline as move date + 10 days (reminders the day after and 3 days before). A move on December 22 must be reported by January 1.

## 2. Renewing a 10-year card (I-90)

- **Rule.** A replacement is required when the card "will be expiring within six months" (8 CFR 264.5(b)(2)), or is lost, stolen or destroyed. USCIS: renew if the card "is either expired or will expire within the next six months." Status does not expire with the card, but the card is the proof (and adults must carry it, INA 264(e), 8 U.S.C. 1304(e): misdemeanor, up to $100 / 30 days).
- **After filing.** The I-90 receipt notice plus the expired card is evidence of status for 36 months from the card's expiration date (USCIS, "Replace Your Green Card").
- **Conditional cards** don't use I-90 to remove conditions (USCIS I-90 page; 8 CFR 264.5(d)).
- **Age 14.** A new card is required when the holder turns 14, unless the card expires before the 16th birthday (8 CFR 264.5(b)(8)). The regulation itself states no filing deadline; check the I-90 instructions.
- **App.** Window opens on the first day from which six calendar months later reaches the expiry date (so an August 31 expiry opens March 1, not February 28). Reminders when the window opens and 30 days before expiry.

## 3. Removing conditions on a 2-year card (I-751 / I-829): the 90-day window

- **Rule.** Joint I-751: "within the 90-day period immediately preceding the second anniversary" of obtaining conditional residence (8 CFR 216.4(a)(1)); the card's expiry date is that anniversary. USCIS: filing before the window "may be rejected." Missing it terminates status automatically and USCIS issues a Notice to Appear; late filing only with a written showing of good cause (8 CFR 216.4(a)(6)).
- **Waivers** (divorce, abuse, hardship, death of spouse) may be filed any time before the card expires.
- **After filing.** A properly filed I-751 extends status 48 months past expiry (USCIS removal-of-conditions page). For I-829 the page states no extension length; the app doesn't state one.
- **I-829** (EB-5 investors): same 90-day window (USCIS I-829 page, 8 CFR 216.6).
- **Citizenship clock** starts at the conditional "resident since" date.
- **App.** Window = expiry − 90 days through expiry − 1 day (exactly 90 days). Reminders at opening, a month in, and 2 weeks before the end.

## 4. Travel: 180 days, 6 months, 1 year, reentry permits

- **Counting.** USCIS counts the day of departure and the day of return as days in the US (Policy Manual Vol. 12, Part D, Ch. 4). The app uses this everywhere: a trip leaving the 1st and returning the 3rd is 1 day abroad.
- **More than 180 days.** A returning LPR is regarded as "seeking admission" if absent "for a continuous period in excess of 180 days" (INA 101(a)(13)(C)(ii)).
- **More than 6 months, less than 1 year.** Presumed to break continuous residence for naturalization; rebuttable with evidence such as keeping US employment, immediate family staying in the US, keeping the US home (INA 316(b); 8 CFR 316.5(c)(1)(i); Policy Manual Vol. 12, Part D, Ch. 3).
- **1 year or more.** Breaks continuous residence (8 CFR 316.5(c)(1)(ii)) unless N-470 applies; the card is an entry document only after "a temporary absence of less than 1 year" (8 CFR 211.1(a)(2)). Without a reentry permit, a returning resident (SB-1) visa may be needed.
- **Abandonment.** Even short trips can lead to a finding of abandonment if the person's life appears to be elsewhere (USCIS travel page: ties, employment, filing taxes as a resident).
- **Reentry permit (I-131).** Valid 2 years from issuance (8 CFR 223.3(a)(1)); must be physically present in the US when filing and complete biometrics before leaving (I-131 instructions, per USCIS search result and AAO decisions); not renewable from abroad; filed by mail.
- **N-470.** Preserves continuous residence (not physical presence) for certain employment abroad; must be filed before a continuous year abroad (USCIS N-470 page).
- **App.** Travel thresholds use elapsed days from departure (resolving a day early on purpose): more than 180 days = "over 180 days / more than 6 months"; returning on or after the departure anniversary = "a year or more". Return-by dates: departure + 180 days, and the anniversary − 1 day. Physical presence keeps the USCIS count. Ongoing trips get reminders on days 150, 170, 335 and 355. Planned trips over 180 days get a reentry-permit reminder 90 days before departure.

## 5. Naturalization timing

- **5-year path** (INA 316(a), 8 U.S.C. 1427(a)): 5 years continuous residence after admission as LPR, physically present at least half (913 days), 3 months in the state or USCIS district.
- **3-year path** (INA 319(a)): married to and living in marital union with a US citizen for the 3 years immediately preceding filing, spouse a citizen for those 3 years; 548 days physical presence in those 3 years; the union is required "only up until the time of filing" but the marriage must survive until the oath (Policy Manual Vol. 12, Part G, Ch. 3).
- **90-day early filing** (INA 334(a), 8 CFR 334.2(b)): file up to 90 days before completing the residence period. USCIS's worked example: anniversary June 10, 2010 → earliest filing March 12, 2010, i.e. **anniversary − 90 calendar days** (Policy Manual Vol. 12, Part D, Ch. 6). Filing earlier is denied. Applies to the 3-year path too (Part G, Ch. 3).
- **State residence for early filers.** "Jurisdiction for filing will be based on the three-month period immediately preceding the examination" when that period falls within the statutory period (Part D, Ch. 6).
- **After a break** (absence of 1 year or more): Table 2 of Part D, Ch. 3: 5-year applicants may apply 4 years 6 months after returning, or 4 years and 1 day after (but must overcome the presumption of a break); 3-year applicants 2 years 6 months, or 2 years and 1 day.
- **App algorithm** (`NaturalizationCalculator`, all tested):
  1. early = resident since + N years − 90 days;
  2. 3-year path: no earlier than marriage + 3 years and spouse's citizenship + 3 years (the 90-day window doesn't shorten these);
  3. each trip of a year or more (return on or after the departure anniversary): no earlier than return + 4y 1d (2y 1d), with the 4y 6m (2y 6m) date shown too; 90-day early filing is not applied on top (no source says it is);
  4. physical presence counted backward from the filing date over N years, counted only from the resident-since date; if short of 913/548, move the date later until it's met (assuming no further trips);
  5. warnings for trips of more than 180 days but under a year in the period, being abroad now, state residence not met, no state date.

## 6. Selective Service

- Men living in the US, including LPRs, aged 18 through 25 must be registered; traditionally within 30 days of the 18th birthday or of arrival if 18–25; no registration after 26 (sss.gov, via search results; USCIS Policy Manual Vol. 12, Part D, Ch. 7).
- **New (unsettled):** the FY2026 NDAA (signed December 2025) makes registration automatic from government data, starting about December 18, 2026. Reports disagree on whether the implementing rule is final. sss.gov now splits its pages at men born on or after December 18, 2000. The app tells people to check their status at sss.gov rather than assuming either way. **A lawyer must check this.**
- **Naturalization:** USCIS denies when failure to register was knowing and willful during the statutory period; under 26 generally ineligible until registered; 26–31 may need to show it wasn't knowing/willful; over 31 eligible (Part D, Ch. 7).
- **App.** Due date = max(18th birthday, arrival) + 30 days, capped at the day before the 26th birthday; nothing if arrival at 26+. Past the due date but under 26 shows "Late: you can still register until you turn 26."

## 7. Tax residency

- LPRs are US residents for federal tax for any year they are LPRs at any time (IRS green card test, IRC 7701(b)); residency lasts until status is surrendered in writing, or terminated administratively or judicially. Residents report worldwide income (IRS, Taxation of Resident Aliens), Form 1040, usually due April 15.
- Being treated as a resident of another country under a tax treaty (Forms 8833/8854) ends long-term-resident status for expatriation-tax purposes (IRS Expatriation Tax page); USCIS lists filing taxes as a resident among the signs you haven't abandoned residence.
- **App.** Explanation only, plus an annual April 1 reminder.

## 8. Also included

- **Voting / false claims of citizenship** (USCIS rights and responsibilities page; 18 U.S.C. 611; INA 212(a)(10)(D), 237(a)(6)): one of the most damaging and least known mistakes.

## Existing apps and tools (surveyed 2026-12-22)

| Tool | What it does | Cost / privacy | Missing |
| --- | --- | --- | --- |
| USCIS Early Filing Calculator (web) | Resident since + 5/3 years − 90 days | Free, official | Ignores trips, physical presence, marriage dates; no reminders |
| N400Tracker (iOS/Android) | Filing date, physical presence, continuous-residence warnings, trip planner, civics practice; 6 languages | Free + $4.99 lifetime; no account, on-device | No AR-11, I-90, I-751, Selective Service, tax; not open source; no per-rule sources |
| Green Card Trips (iOS) | Trip log, impact simulator, physical presence, earliest N-400 with 90-day window | $9.99/mo, $44.99/yr or $99.99 lifetime; on-device | Same gaps; expensive |
| GC Travel Tracker (iOS) | 180-day / 1-year risk, days outside | $5.99; local storage | Citizenship timing partial; no renewal/address rules |
| AtlasDays, Visa Tracker, iReside, Tax Days | Generic multi-country day counters (some with the 913-day threshold) | Free/freemium | Not green-card specific beyond day counts |
| Naturalize (web/app) | Eligibility dates, syncs across devices | Account/sync | Not on-device-only |
| Case-status apps (e.g. Lawfully) | Track pending USCIS cases | Need receipt numbers, network | Not about ongoing obligations |

**What's missing everywhere:** a free, open-source app that covers the *whole life* of a green card, not just the citizenship countdown: the 10-day address rule, the I-90 six-month window, the I-751/I-829 90-day window (the most costly deadline to miss), the age-14 card, Selective Service, the voting trap, tax residency; that explains *why* each date is what it is with a link to the official source; that handles the 3-year path's marriage and spouse-citizenship constraints and long-absence rules; in English and Spanish; with free legal-aid directories built in. The citizenship day-counter alone is well served (N400Tracker is good, cheap and private); this app's value is the rest.
