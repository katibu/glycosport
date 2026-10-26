# Product

<!-- impeccable:product-schema 1 -->

## Platform

adaptive

## Users

Primary user today: the author, a person with type 1 diabetes who uses a Medtronic MiniMed 780G pump with MiniMed Mobile and trains with a Garmin watch (Enduro 3). Glycosport is first their own tool; once proven it opens to other people in the same situation: MiniMed 780G users who do sport with a Garmin watch.

Their situation: mid-activity, sweating, moving, often outdoors and in bright light, glancing at the wrist for one or two seconds. The job is to know glucose and its direction without stopping, log carbohydrates or insulin with a few taps, and afterwards understand how glucose responded to the session.

## Product Purpose

Glycosport shows the pump's glucose on the Garmin watch during sport and stores it next to the activity, so each workout can be read as activity and glucose together. Success: the watch always shows a reading that is current or is clearly marked as not current, entries made on the watch reach the session, and sessions explain how glucose responded.

## Positioning

A read-only bridge between the Medtronic MiniMed ecosystem (any system that uploads to CareLink on iPhone, MiniMed Mobile notifications on Android; tested with the 780G) and Garmin, built around sport: the Data Field lives inside the activity screen, carbohydrates and insulin are logged from the watch, and every session pairs heart rate, pace, elevation and glucose with the response up to an hour later. It never controls the pump and has no server of its own.

## Operating Context

- Data path on iPhone: pump → MiniMed Mobile → CareLink (Medtronic cloud) → Glycosport → Garmin Connect → watch. CareLink receives each reading about 6 minutes late, so a 5–11 minute old reading is normal.
- Data path on Android: pump → MiniMed Mobile notification → Glycosport (notification listener) → Garmin Connect → watch. Near real time; the notification carries only glucose and trend.
- Surfaces: iPhone app (SwiftUI), Android app (Jetpack Compose), Connect IQ Glance and Data Field (29 Garmin models), and web pages in `web/` (per language a landing page, `ca.html`, `es.html`, `en.html`, and a guide, `ca-guia.html`, `es-guia.html`, `en-guia.html`, plus the privacy policy `privacy-policy.html`, built by `store/tools/make-guide.py`) plus store listings (App Store, Google Play, Connect IQ).
- iOS cannot relaunch an app the user swiped away; the watch then stops updating until the app is opened. The Glance warns «Obre Glycosport i comprova cobertura».
- Current status: private testing (TestFlight, Google Play internal testing, sideloaded watch apps).

## Capabilities and Constraints

- Read only: no pump control, no dose calculation, no replacement for MiniMed Mobile or sensor alarms. This disclaimer appears in the apps and on the web.
- Freshness rules shared by phone and watch: recent ≤ 10 min, stale > 15 min; a stale reading is never shown or sent as current.
- Range colours shared by phone and watch: white in range, dark orange above range up to 250 mg/dL, raspberry below range or above 250.
- Glance: opens and asks the phone; four detail pages (glucose, metrics, pump, sensor); optional background refresh every 5/10/15/30 min (iPhone).
- Data Field: glucose, trend, age, temporary target; asks the phone every 2 minutes; logs carbs (5 g steps) and insulin (0.5 U steps) with tap zones; queues entries when the phone is away.
- Sessions: activity telemetry plus glucose, CH/insulin entries, comparison of up to 3 sessions, export JSON/CSV, import JSON, Apple Health (iPhone).
- Languages: Catalan, Spanish, English. Units: mg/dL and mmol/L.
- iPhone needs iOS 18.2+ and a CareLink account; Android needs 8.0+ with MiniMed Mobile on the same phone.
- Garmin apps must not change their typography (owner's decision).
- Planned, not yet confirmed feasible: Suunto and COROS support, ideally with an equivalent of the Glance and the Data Field. Feasibility is being studied; never present it as available.
- One shared, custom design language across iPhone and Android (dark app, IBM Plex, own tab bar), using native system pieces only where they matter (switches, share sheet, file pickers).

## Brand Commitments

- Name: Glycosport. A personal project, not an organisation's product.
- Logo: the approved "balance" mark (a horizontal bar balanced on a soft, almost triangular drop) with the name below; always more air above than below; used all white on dark grounds. Assets in `store/logo/`.
- Accent: clay #C27A56 (earth tones; turquoise rejected as too close to Garmin). Switches that are on are green. Carbohydrates are orange/vermilion and insulin violet in charts.
- Typeface in the apps and web: IBM Plex (SIL OFL).
- Contact: glycosport@yogaiabcn.org.
- Voice: plain, direct Catalan first, with Spanish and English versions; explains what to do rather than apologising.

## Evidence on Hand

- Real app screenshots and store assets in `store/listing/` and `store/connect-iq/`.
- Sync logs and session exports from real use (not to be published; they contain health data).
- No users other than the author yet, no testimonials, no clinical validation, no published store listing. Do not invent any of these.

## Product Principles

1. Never show a reading as more current than it is; age and freshness are always visible.
2. Readable in one glance under effort: size, contrast and colour carry the state before any text does.
3. Read only and honest about limits: say where data comes from and what Glycosport cannot do.
4. The athlete stays in control of their data: it lives on the phone, exports are explicit, nothing goes to a Glycosport server.
5. The same rules everywhere: phone, watch and web use the same freshness and colour meanings.

## Accessibility & Inclusion

Outdoor, in-motion reading: high contrast and large numerals on the watch; colour is never the only signal of state (age text and «--» back it up). All user-facing text in Catalan, Spanish and English.
