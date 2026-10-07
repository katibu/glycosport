# Real-time CGM data access routes for a third-party phone app (Dexcom, Abbott Libre, Medtronic Simplera/Guardian, Eversense, others; Spain focus)

Research date: 2026-10-07. Budget-limited pass (~17 tool calls). Items marked [older] date from before 2025; items marked [unverified] could not be confirmed from a primary source in this pass.

## Dexcom G6 / G7 / ONE+: Share follower API, official Developer API, Apple Health / Health Connect, Garmin partnership

### Takeaway
The only practical near-real-time cloud route for a third-party app is the unofficial Dexcom Share (follower) API (EU accounts: `shareous1.dexcom.com`), used by pydexcom, Nightscout and most watch apps. The official Dexcom Developer API is retrospective (1 h delay US, 3 h outside US incl. EU), and Apple Health / Health Connect writes from the Dexcom app are also 3 h delayed. The real-time Garmin Connect IQ integration runs on a separate invite-only "Partner Web API" that third parties cannot reuse. Glucose only, no insulin data.

### Cited Findings
- **Share API base URLs** (unofficial, reverse-engineered): US `https://share2.dexcom.com/ShareWebServices/Services/`, outside-US (OUS, incl. Europe/Spain) `https://shareous1.dexcom.com/ShareWebServices/Services/`, Japan `https://share.dexcom.jp/ShareWebServices/Services/` — [pydexcom const.py](https://raw.githubusercontent.com/gagebenne/pydexcom/main/pydexcom/const.py)
- **Share auth flow**: `General/AuthenticatePublisherAccount` (gets account ID), then `General/LoginPublisherAccountById` (gets session ID), then `Publisher/ReadPublisherLatestGlucoseValues` (max 1440 minutes / 288 readings, one per 5 min). Application ID `d89443d2-327c-4a6f-89e5-496bbb0317db` for US and OUS, `d8665ade-9673-4e27-9ff6-92db4ce13d13` for JP — [pydexcom const.py](https://raw.githubusercontent.com/gagebenne/pydexcom/main/pydexcom/const.py)
- Share uses the **publisher's** (patient's) credentials, not the follower's. Username, email, phone (+prefix) or account UUID are accepted. The Share service is only enabled once **at least one follower** has been set up. Dexcom Stelo is not compatible with Share. OUS accounts are managed at uam2.dexcom.com — [pydexcom README](https://github.com/gagebenne/pydexcom)
- pydexcom describes the official Dexcom Developer API as "retrospective", not real-time — [pydexcom README](https://github.com/gagebenne/pydexcom)
- **Official Developer API (v3)**: EGV data is delayed 1 h on the US server and 3 h on OUS and Japan servers, a delay aligned with regulators to prevent real-time clinical decisions. Production hosts: `api.dexcom.com` (US), `api.dexcom.eu` (EU), `api.dexcom.jp` (JP). OAuth2 user consent — [Momentum: Dexcom API developer guide](https://www.themomentum.ai/blog/dexcom-api-integration-developer-guide); [Dexcom API docs](https://developer.dexcom.com/docs/) (the specific data-delay doc URL returned 404 on fetch)
- **Partner Web APIs (real-time)**: FDA-cleared in 2021 for *invited* third-party developers; the first partners were Garmin and Livongo — [MobiHealthNews](https://www.mobihealthnews.com/news/dexcom-gets-fda-nod-its-new-api-integration); [BusinessWire 2021](https://www.businesswire.com/news/home/20210715006049/en) [older]
- **Garmin**: Garmin was the first company outside Dexcom to use the real-time partner software. The Dexcom Connect IQ widget shows real-time glucose, a trend arrow and a 3 h history; the data field shows glucose and trend during activities. Supported for G6 and G7 on fēnix, Forerunner, epix, Venu, vívoactive and Enduro — [Healthline DiabetesMine](https://www.healthline.com/diabetesmine/garmin-and-dexcom-diabetes-data); [Wearable Technologies](https://wearable-technologies.com/news/people-with-diabetes-who-use-dexcom-g6-cgm-can-now-view-their-data-on-garmin-smartwatch-or-cycling-computer); [BusinessWire Oct 2021](https://www.businesswire.com/news/home/20211013005069/en) [older]
- **Apple Health**: Apple Health receives Dexcom G7 data after a three-hour delay, not in real time — [Dexcom FAQ (US)](https://www.dexcom.com/en-us/m/faqs/how-do-i-share-my-glucose-data-with-the-apple-health-app); same statement on EU-region pages, e.g. [Dexcom FAQ (de-BE)](https://www.dexcom.com/de-be/faqs/wie-gebe-ich-meine-glukosedaten-an-die-app-apple-health-frei)
- **Health Connect (Android)**: the G7 app syncs to Health Connect, also with a 3 h delay — [Levels support](https://support.levels.com/article/482-how-to-connect-dexcom-g7-to-levels-for-sensors-obtained-elsewhere)
- **Direct BLE (unofficial, Android)**: Juggluco can receive Dexcom G7/ONE+ values over Bluetooth — [Juggluco GitHub](https://github.com/j-kaltes/Juggluco/)

### Inferences
- For Glycosport, Dexcom Share (EU server `shareous1`) is the same kind of route as CareLink: an unofficial web endpoint using the patient's own credentials, polled every ~5 min. Latency is the sensor's 5-min cadence plus the phone-to-cloud upload. It works the same on iPhone and Android because it is cloud-only.
- Garmin's Dexcom integration is a closed partner arrangement (cloud-to-Garmin, real-time). A small developer would have to apply to Dexcom's partner programme; there is no public evidence that this is open to small apps.
- HealthKit / Health Connect are useless for live sport display with Dexcom because of the 3 h delay.
- ToS: Share is not a published API. Using it is a terms-of-use risk similar to CareLink (account lockout or endpoint changes possible). The application ID is shared with the official app.

### Gaps
- Exact Share rate limits and server-side upload latency: no primary source found. Community figures (~5 min) are not documented here.
- I did not retrieve Dexcom's current partner-programme requirements page or the exact Share terms-of-use clause.
- Whether ONE+ (sold in Spain) uses Share identically to G7: assumed yes because it uses the Dexcom ONE+ app, which has Share/follow [unverified].

## Abbott FreeStyle Libre 2 / 2 Plus / 3 / 3 Plus: LibreLinkUp, LibreView, Apple Health, Juggluco

### Takeaway
The main cross-platform route is the unofficial LibreLinkUp follower API (`api-eu.libreview.io` / `api-eu2...` for Europe). Since about October 2025 it requires `version` ≥ 4.16.0, `product: llu.android` and an `Account-Id` header (SHA-256 of user id), and it throttles aggressively (429 with lockout up to ~15 min). On Android, Juggluco can read Libre 2/2+/3/3+ directly over BLE and push to Garmin and Health Connect. I found no reliable evidence of real-time Apple Health writes from the EU Libre apps. Glucose only.

### Cited Findings
- **LLU auth (since ~Oct 2025)**: requests without a recent client version and an `Account-Id` header are rejected. Required headers: `product: llu.android`, `version` ≥ 4.16.0, `Account-Id` = SHA-256 hex of the user id returned by login, `Authorization: Bearer <token>`. Flow: `POST /llu/auth/login`, then `GET /llu/connections` (and graph per connection). Older libraries (e.g. libre-link-unofficial-api, version 4.7.0) broke — [ValeriiVasyliev/librelink-mcp-server PR #1 (fix 403/920)](https://github.com/ValeriiVasyliev/librelink-mcp-server/pull/1); [pylibrelinkup source](https://pylibrelinkup.readthedocs.io/en/stable/_modules/pylibrelinkup/pylibrelinkup.html)
- **nightscout-connect PR #73** ("Consolidate LibreLinkUp v4 authentication"): switched product from `llu.ios` to `llu.android`, version 4.16.0, and added mandatory `Account-Id` on auth and data requests to avoid 403. It handles HTTP 429 and body-level 429 throttling by honouring the lockout/`Retry-After` (bounded at 15 min) with no immediate retries. It supports 13 regional endpoints including CN (`api-cn.myfreestyle.cn`), with redirects (CA→US, AP→EU2, AE→EU), and can continue past terms/privacy acceptance steps, while "other account actions still require the official app" — [nightscout-connect PR #73](https://github.com/nightscout/nightscout-connect/pull/73)
- xDrip users reported increased 403 errors on the LibreLinkUp web follower — [xDrip discussion #3808](https://github.com/NightscoutFoundation/xDrip/discussions/3808)
- nightscout-librelink-up supports regions AE, AP, AU, CA, DE, EU, EU2, FR, JP, US, LA, RU and CN; default `LINK_UP_VERSION` is 4.16.0; suggested poll interval 5 min. "LibreLinkUp sometimes lags behind in reporting recent historical data" — [nightscout-librelink-up](https://github.com/timoschlueter/nightscout-librelink-up)
- An HTTP dump of the LLU protocol with Libre 3 is maintained as a community gist — [khskekec gist](https://gist.github.com/khskekec/6c13ba01b10d3018d816706a32ae8ab2)
- **Juggluco (Android, unofficial, open source)**: receives values over Bluetooth from Libre 2, 2+, 3, 3+, Sibionics GS1Sb, Dexcom G7/ONE+, Accu-Chek SmartGuide and CareSens Air. It sends to smartwatches (including Garmin via its own watch app), Health Connect, LibreView and Nightscout. A Libre 3 can be taken over from Abbott's app using the same LibreView account ("Get account ID"); the first value arrives after 2–10 min — [Juggluco GitHub](https://github.com/j-kaltes/Juggluco/); [AndroidAPS docs: Libre 3](https://androidaps.readthedocs.io/en/3.1/Hardware/Libre3.html)
- **Apple Health**: an Apple Community thread reports that Libre apps did not appear among compatible apps in Health's Blood Glucose section — [Apple Discussions](https://discussions.apple.com/thread/256202406). A search-result claim of "seamless" Libre 3 + Apple Health integration came from low-quality spam-like sites and is discarded.
- LibreLink app in Europe (Spain included since 2018) with LibreView/LibreLinkUp sharing — [Abbott press release 2018](https://abbott.mediaroom.com/2018-02-07-Abbotts-App-for-FreeStyle-R-Libre-System-Now-Available-in-Europe-for-Both-iPhone-TM-and-Android-TM) [older]

### Inferences
- LibreLinkUp is functionally analogous to CareLink Connect for Glycosport: one patient account, polled cloud data, 1-min granularity for Libre 3 in practice [unverified], works on iOS and Android. It is fragile: header and version requirements changed in 2025, and 429 lockouts mean polling should be ≥ 1–5 min with backoff.
- The `Account-Id` requirement is trivial to implement (sha256 of `user.id` from the login response).
- Apple Health is not a viable real-time route for Libre in Europe based on the evidence found.
- Juggluco is Android-only and bypasses the cloud. For an iPhone app it is irrelevant except as a Nightscout source.

### Gaps
- Abbott official partner APIs (e.g. integrations with Dexcom-like real-time partners, Abbott–Garmin or other wearables) were not researched in this pass. No official public real-time API is known to me.
- Exact LLU cloud upload latency for Libre 2 Plus vs Libre 3 Plus: no primary source found.
- Whether the Libre 3 app in Europe writes to Apple Health / Health Connect in 2026: not confirmed.

## Medtronic Simplera / Simplera Sync / Guardian 4: does the CareLink path work?

### Takeaway
Yes for the main cases: CareLink Connect (Medtronic's official follower app) covers 780G + Guardian 4 / Simplera Sync, and users report that CareLink Connect can also follow standalone Simplera (Simplera app) data, so the same CareLink follower endpoints should apply. This needs live testing. Pump-connected systems also expose insulin data; standalone CGM gives glucose only.

### Cited Findings
- CareLink Connect is "an easy way to remotely view the glucose levels and insulin pump information" and acts as a secondary display of pump and CGM data — [MiniMed: Setup CareLink Connect](https://www.minimed.com/en-us/support/product-support/780g/setup-carelink-connect-app)
- Simplera (standalone) is an all-in-one disposable sensor paired to the Simplera app for MDI users, with real-time readings and predictive alerts — [Diabetesnet](https://www.diabetesnet.com/diabetes-technology/meters-monitors/continuous-monitors/medtronic-guardian-simplera/)
- Medtronic app compatibility page (UK) lists the apps per device — [Medtronic UK compatibility](https://www.medtronic-diabetes.com/en-gb/check-compatibility-app)
- xDrip discussion (March–April 2024): xDrip companion mode (reading the Simplera app's notifications) works with Simplera; a user reports that the CareLink Connect app can read Simplera data remotely with CareLink credentials, though with fewer features — [xDrip discussion #3267](https://github.com/NightscoutFoundation/xDrip/discussions/3267) [older, 2024]
- An experimental xDrip CareLink Follower data source exists (unofficial, uses CareLink follower endpoints) — [xDripCareLinkFollower](https://github.com/benceszasz/xDripCareLinkFollower)

### Inferences
- Glycosport's existing CareLink code likely works for Simplera standalone and Guardian 4 if the patient's data uploads to CareLink and a follower/care-partner link exists. The JSON shape may differ (no pump/insulin fields), so the parser must tolerate missing pump data.
- Guardian Connect (Guardian 3/4 standalone with Guardian Connect app) historically uploaded to CareLink and was supported by CareLink follower tools [unverified for 2026].

### Gaps
- No primary 2025–2026 source confirmed the exact CareLink Connect API response for Simplera-standalone patients.
- Whether Medtronic has changed CareLink auth again in 2025–2026 (e.g. new login flow) was outside this pass. Check Glycosport's own logs.

## Eversense 365 / E3 (Senseonics)

### Takeaway
There is no public or known unofficial real-time API. A Welldoc-built next-generation app adding Apple Health and Health Connect integration is planned (US H2 2026, Europe early 2027). Today it is a weak target for Glycosport.

### Cited Findings
- Senseonics partnered with Welldoc to build a next-generation Eversense 365 app with Apple Health and Google Health Connect integration. US launch targeted for H2 2026, Europe early 2027. It keeps twiist AID integration — [Nasdaq/Senseonics release](https://www.nasdaq.com/articles/senseonics-expands-eversense-365-ecosystem-welldoc-partnership); [BioSpace](https://www.biospace.com/press-releases/senseonics-and-welldoc-partner-to-develop-next-generation-app-for-eversense-365); [Senseonics IR June 2026](https://www.senseonics.com/investor-relations/news-releases/2026/06-10-2026-130354336)
- A user blog lists missing features of the current Eversense 365 app — [Gardiner Bryant](https://gardinerbryant.com/the-missing-features-of-the-eversense-365-app/)

### Inferences
- Even after the new app, Health Connect / HealthKit writes may be batched or delayed (as with Dexcom). Real-time suitability is unknown.

### Gaps
- Eversense DMS cloud API (official or unofficial), xDrip/Nightscout support for Eversense 365: not found in this pass.
- Eversense availability and funding in Spain: not researched.

## Other CGMs relevant in Spain (Sibionics, Medtrum, CareSens Air, Accu-Chek SmartGuide)

### Takeaway
Low-cost CGMs (Sibionics GS1, CareSens Air, Accu-Chek SmartGuide) are readable over BLE on Android by Juggluco. I found no cloud follower APIs documented for them in this pass.

### Cited Findings
- Juggluco supports Sibionics GS1Sb, Accu-Chek SmartGuide and CareSens Air via Bluetooth — [Juggluco GitHub](https://github.com/j-kaltes/Juggluco/)

### Gaps
- Medtrum Nano (EasyFollow / EasyView cloud), Sibionics cloud and their Spanish market share: not researched.

## CGMs funded and most common in Spain's public health system (2025–2026)

### Takeaway
The SNS funds flash/real-time CGM for all type 1 patients and, since May 2024, for type 2 patients on multiple daily insulin doses. Regions buy through tenders, so the brand varies by community. FreeStyle Libre has historically been the dominant funded system. Dexcom ONE+ and Medtronic (with 780G) are also used, but I found no primary source with 2025–2026 brand shares.

### Cited Findings
- The SNS included flash monitoring (FreeStyle Libre) and later real-time CGM (MCG-TR) for adults with type 1 diabetes — [OCU](https://www.ocu.org/salud/derechos-paciente/noticias/sensores-flash-glucosa); [Consalud](https://www.consalud.es/politica/ministerio-sanidad/sns-amplia-financiacion-sistemas-monitorizacion-glucosa-pacientes-diabetes_101358_102.html) [older]
- From 13 May 2024 family doctors can prescribe CGM to type 2 patients on multiple daily insulin doses: ~14,400 additional patients alongside >14,300 type 1 users; ~€35 M/year — [Alicante Plaza](https://alicanteplaza.es/alicanteplaza/sanidadautorizaalosmedicosdefamiliaaprescribirmedidorescontinuosdeglucosaapacientescondiabetestipo21) (figures likely regional/Valencian, not national; the source is ambiguous)
- Extremadura: €11.6 M tender (Dec 2025) for CGM supply, co-financed by NextGenerationEU — [Onda Cero Sur Extremadura](https://ondacerosur.es/2025/12/la-junta-destina-mas-de-116-millones-para-contratar-el-suministro-de-sistemas-de-monitorizacion-continua-de-la-glucosa/)
- Navarra funds flash CGM for insulin-dependent type 2 diabetes from January 2023 — [Gobierno de Navarra](https://www.navarra.es/es/-/nota-prensa/salud-comienza-a-financiar-en-enero-dispositivos-de-monitorizacion-continua-de-glucosa-tipo-flash-para-insulinodependientes-con-diabetes-tipo-2) [older]

### Inferences
- For Glycosport's Spanish users, supporting LibreLinkUp and Dexcom Share would cover most funded CGM users beyond Medtronic pump users.

### Gaps
- No primary 2025–2026 source on brand market share in Spain or which brands won each regional tender (Catalonia, Madrid, Andalusia). Searching regional tender awards (Plataforma de Contratación) would answer it.
- Spanish funding status of Dexcom ONE+, Simplera standalone and Eversense: not confirmed.
