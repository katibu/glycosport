# Open-source diabetes loops and data bridges/aggregators as data sources for Glycosport

Scope: data sources a read-only third-party app (iPhone SwiftUI + Android Compose, Garmin watch) could use to get glucose and ideally IOB. Research date: 2026-10-07. Items marked "(prior knowledge, not verified this session)" are not source-backed and belong to the writer's caution list.

## Nightscout: API, auth, real-time channel, hosting, prevalence, latency

### Takeaway
Nightscout is the universal hub: almost every open-source loop and bridge (AAPS, Trio/Loop, xDrip+, xDrip4iOS, Juggluco) can upload to it, and its REST API (v1 simple, v3 with JWT and history/sync) exposes entries, treatments and devicestatus (where loops put IOB/COB). Supporting one Nightscout reader covers most DIY users on both iOS and Android, via the cloud.

### Cited Findings
- API v1 paths: CGM data in `/api/v1/entries`, treatments in `/api/v1/treatments`, profiles in `/api/v1/profile`, status/settings in `/api/v1/status.json` — [Nightscout API (wearenotwaiting docs)](https://wearenotwaiting.readthedocs.io/en/latest/Nightscout/EN/Technical%20info/api.html)
- API v3 auth: exchange an access token at `/api/v2/authorization/request/{accessToken}` for a JWT, then send it as `Bearer`; collections are entries, treatments, devicestatus, profile, food, settings; supports SEARCH (filter/sort/paginate/projection), `lastModified` and `history` (changes since a timestamp, deletions flagged `isValid:false`); the docs also reference socket/websocket channels for storage and alarm updates — [cgm-remote-monitor API3 tutorial](https://github.com/nightscout/cgm-remote-monitor/blob/master/lib/api3/doc/tutorial.md)
- xDrip+'s local `/pebble` and `/sgv.json` endpoints "emulate" Nightscout's `/pebble` and `/api/v1/entries/sgv.json?count=24`, i.e. the Nightscout sgv.json format is the de facto lingua franca for watch apps — [xDrip Local Web Services](https://github.com/NightscoutFoundation/xDrip/blob/master/Documentation/technical/Local_Web_Services.md)
- Hosting: options listed by the community are NS10BE, T1Pal, Nightscout.Pro, Serendipity Bio and Nightscout4u, plus free DIY cloud hosting; Gluroo markets itself as an alternative to Nightscout hosting — [Nightscout docs](https://nightscout.readthedocs.io/en/latest/), [Gluroo blog](https://gluroo.com/blog/glucrew/nightscout-heroku-alternative-free/)
- Prices: NS10BE €4.99/month (discounts for 3/6/12 months) — [ns.10be.de pricing](https://ns.10be.de/en/pricing.html); T1Pal CAD$210/year (run by Ben West, Nightscout co-developer, up to 5 patients); Nightscout Pro CAD$70/year — [BC Diabetes summary PDF](https://www.bcdiabetes.ca/wp-content/uploads/bcdpdfs/Nightscout-subscription-services.pdf)
- Heroku free tier ended November 2022, pushing users to paid hosts or alternatives — [Gluroo blog](https://gluroo.com/blog/glucrew/nightscout-heroku-alternative-free/)
- GlucoDataHandler (Android) reads Nightscout via the pebble interface and gets IOB/COB from Nightscout and AAPS — [GlucoDataHandler GitHub](https://github.com/pachi81/GlucoDataHandler)

### Inferences
- For Glycosport, Nightscout is the single highest-leverage source-agnostic connector: it works identically on iPhone and Android (plain HTTPS), covers AAPS, Trio, Loop, iAPS, xDrip+, xDrip4iOS and Juggluco users, and gives IOB/COB via `devicestatus` (loop-specific JSON shapes: `openaps.iob.iob` for AAPS/Trio/iAPS vs `loop.iob.iob` for Loop — prior knowledge, not verified this session).
- Read-only access should use a Nightscout token with a `readable` role rather than the API_SECRET (role model is prior knowledge, not verified this session).
- Latency = uploader cadence (typically each CGM reading, ~1-5 min) + poll interval; websocket (socket.io) can cut poll lag but adds complexity; polling `/api/v1/entries/sgv.json?count=1` every 1-5 min is the common pattern.
- Legal: Nightscout is AGPL-3.0 server software owned by the user; reading one's own instance with a user-provided token carries no third-party ToS issue (licence is prior knowledge).

### Gaps
- No reliable 2026 figure for the number of active Nightscout instances; could not verify current Serendipity Bio / Nightscout4u prices or whether Gluroo exposes a Nightscout-compatible read API for third parties.
- Did not fetch the exact websocket event names (`dataUpdate` on v1 socket.io; v3 `storage` channel) from primary source.

## xDrip+ (Android) and xDrip4iOS (iOS)

### Takeaway
xDrip+ exposes data to other apps on the same Android phone two ways: a local HTTP server on 127.0.0.1:17580 (Nightscout-compatible `/sgv.json`, `/pebble`) and "Broadcast locally" intents; this is the standard pattern most Garmin CGM watch faces use. xDrip4iOS offers no local inter-app API on iOS; its outbound paths are Nightscout, Apple Health, Dexcom Share, Calendar and contact-image.

### Cited Findings
- Local web server enabled in Inter-App settings; listens on `127.0.0.1:17580` (HTTP) and `17581` (HTTPS) — [xDrip Local Web Services](https://github.com/NightscoutFoundation/xDrip/blob/master/Documentation/technical/Local_Web_Services.md)
- Endpoints: `/pebble`, `/sgv.json` (params `steps`, `heart`, `tasker`, `brief_mode=Y`, `no_empty=Y`, `all_data=Y`, `sensor=Y`, `collector=Y`), `/status.json` (bgHigh/bgLow), `/tasker/SNOOZE`, `/steps/set/…`, `/heart/set/…`; response includes `units_hint` — same source
- Default bound to loopback only; "Open Web Service" exposes it on WiFi/LAN/Bluetooth; when a secret is set, external requests need an `api-secret` header with SHA1 of the secret — same source
- Garmin watch faces (e.g. watchface.io CGM+) are configured against xDrip/AAPS local servers; with AAPS they also show IOB, TBR, COB — [watchface.io xDrip/AAPS setup](https://watchface.io/docs/cgm/xdrip-installation)
- Open-source Garmin faces built on this pattern: [swissalpine GARMIN-xDrip-Spike-Nightscout-Watchface](https://github.com/swissalpine/GARMIN-xDrip-Spike-Nightscout-Watchface), [MTR93600 Garmin-xDrip-Watchface](https://github.com/MTR93600/Garmin-xDrip-Watchface)
- xDrip4iOS sharing services: Nightscout (glucose, plus treatment/AID info), Apple Health (writes glucose on the same iPhone), Dexcom Share, Calendar Share, Contact Image (Apple Watch complication trick), OS-AID Share (special build only) — [xDrip4iOS Sharing and Services](https://xdrip4ios.readthedocs.io/en/latest/use/sharingAndServices/)
- The old xDrip+ readthedocs Inter-app page now returns an "archived, not maintained" notice — [xdrip.readthedocs.io interapp](https://xdrip.readthedocs.io/en/latest/use/interapp)

### Inferences
- On Android, Glycosport could (a) poll `http://127.0.0.1:17580/sgv.json` (no extra permission beyond INTERNET; cleartext to localhost needs a network security config exception) or (b) register a receiver for the xDrip broadcast `com.eveningoutpost.dexdrip.BgEstimate` (extras such as `com.eveningoutpost.dexdrip.Extras.BgEstimate`, `.BgSlope`, `.Time`; prior knowledge, primary doc not retrieved). Option (a) is simpler and identical to Juggluco and AAPS (same JSON format).
- Note: the Garmin watch itself can call `127.0.0.1:17580` through Garmin Connect Mobile's proxy (that is how existing faces work); Glycosport could also skip the phone app for this path, but that conflicts with its current phone-relay architecture.
- On iOS, xDrip4iOS data reaches Glycosport only via Nightscout (near real time) or HealthKit (real time-ish, since xDrip4iOS writes directly). No App Group or URL-scheme API exists for third parties.
- xDrip+ does not compute IOB unless treatments are entered; IOB in `/sgv.json` comes mainly when AAPS is the source.

### Gaps
- Could not retrieve the primary doc for broadcast extras/permissions (xDrip "Identify receiver" setting, Android 8+ implicit broadcast restrictions). Release/maintenance cadence in 2026 not verified.

## Juggluco (Android, also Wear OS)

### Takeaway
Juggluco reads sensors directly (Libre 1/2/2+/3/3+, Dexcom G7/ONE+, Sibionics, Accu-Chek SmartGuide, CareSens Air, Aidex) and re-exposes glucose via broadcasts, an xDrip-compatible local web server on port 17580, Nightscout upload, Health Connect and LibreView; Garmin is served through its own Kerfstok watch app.

### Cited Findings
- Supported sensors, data sharing (broadcasts, built-in web server, Nightscout, Health Connect, LibreView), Wear OS and Kerfstok (Garmin) — [Juggluco GitHub](https://github.com/j-kaltes/Juggluco/)
- Repo activity snapshot: ~459 stars, 184 forks, 192 open issues, 433 commits — same source (snapshot as fetched)
- Web server simulates Nightscout, accessible as `http://[IP]:17580/sgv.json`, used by Garmin devices; Juggluco also sends to Garmin via Kerfstok — [Hammerhead community thread](https://support.hammerhead.io/hc/en-us/community/posts/50014677228699-CGM-connection-I-ve-done-my-very-best)
- GlucoDataHandler lists Juggluco as a local source (via broadcast) — [GlucoDataHandler GitHub](https://github.com/pachi81/GlucoDataHandler)

### Inferences
- Same integration code as xDrip+ (sgv.json on 17580, or the `glucodata.Minute` broadcast — broadcast name is prior knowledge, not verified). One "local Nightscout-compatible server" connector on Android covers xDrip+, Juggluco and AAPS.
- Juggluco carries no IOB (no pump); it logs insulin from NovoPen 6/Echo Plus, per the README.
- Legal: Juggluco reads Abbott/Dexcom sensors by reverse-engineering; Glycosport only consumes its output, so the exposure is indirect, but avoid marketing it as a "supported medical integration".

### Gaps
- No primary source fetched for exact Juggluco broadcast action names, Health Connect write latency or 2026 release cadence.

## AndroidAPS (Android)

### Takeaway
AAPS is the main open-source Android loop; it supports many Bluetooth pumps and has a built-in Garmin plugin that runs a local HTTP server (default port 28891, `/sgv.json`) plus Connect IQ messaging, exposing glucose, IOB, COB, temp basal and profile. It also uploads to Nightscout (NSClient) and is the main IOB source on Android.

### Cited Findings
- Bluetooth pumps supported: Accu-Chek Combo, Accu-Chek Insight, DanaR, DanaRS, Dana-i, Diaconn G8, EOPatch2, Omnipod DASH, Medtrum Nano, Medtrum 300U, Equil 5.3 — [AAPS Compatible Pumps](https://androidaps.readthedocs.io/ru/latest/Getting-Started/CompatiblePumps.html)
- Garmin plugin: local HTTP server (port configurable), endpoints `/get`, `/carbs`, `/connect`, `/sgv.json`; Connect IQ messaging to known app IDs; fields: glucose (delta-encoded list), IOB and basal IOB, COB, temp basal %, targets, pump connection status, profile name, heart rate back from the watch — [AAPS GarminPlugin.kt](https://github.com/nightscout/AndroidAPS/blob/master/plugins/sync/src/main/kotlin/app/aaps/plugins/sync/garmin/GarminPlugin.kt)
- Test URL `http://127.0.0.1:28891/sgv.json?count=12&brief_mode=true`; AAPS ≥ 3.2.0.4 needed; watch faces then show IOB, TBR, COB — [watchface.io setup](https://watchface.io/docs/cgm/xdrip-installation)
- GlucoDataHandler gets IOB/COB from AAPS — [GlucoDataHandler GitHub](https://github.com/pachi81/GlucoDataHandler)
- Following options: Nightscout-based followers (Nightwatch, Nightguard, xDrip+ follower, xDrip4iOS, Sugarmate), devices like M5Stack/SugarPixel — [AAPS Following Only](https://androidaps.readthedocs.io/en/latest/RemoteFeatures/FollowingOnly.html)

### Inferences
- Glycosport on Android can read AAPS by polling `127.0.0.1:28891/sgv.json` (glucose plus IOB/COB in the AAPS extension of the format) — the cleanest way to get IOB locally. Old Medtronic (Paradigm/x22-x54 via RileyLink) and Omnipod Eros are also supported per the full docs page (prior knowledge; the fetched snippet only listed Bluetooth pumps).
- AAPS also sends local broadcasts ("Data Broadcaster", `info.nightscout.client.NEW_SGV`, xDrip-style BgEstimate) — prior knowledge, not verified this session.
- YpsoPump: not in the fetched list; treat as unsupported unless verified.

### Gaps
- Exact JSON fields returned by AAPS `/sgv.json` (e.g. `iob`, `cob`, `tbr` keys) not confirmed from source. No 2026 release date verified.

## Loop / Trio / iAPS (iOS)

### Takeaway
On iOS, loop apps do not expose data to other apps locally; third parties read them via Nightscout (IOB/COB in devicestatus) or Apple Health (glucose, insulin delivery, carbs). Trio ships its own Garmin watch face and data field (sideloaded, data sent straight from Trio over Bluetooth), and a community "trio-garmin-companion" exists.

### Cited Findings
- Trio Garmin: two components, a watch face and an activity data field; no Garmin Connect needed in background; updates with each loop cycle; shows glucose, IOB, COB etc.; display-only; sideloaded via OpenMTP and compiled per watch model unless prebuilt — [TrioDocs Smart Watch](https://triodocs.org/configuration/settings/devices/smart-watch/)
- Trio PR adding Garmin commands for temp target, override, carbs and bolus — [nightscout/Trio PR #1587](https://github.com/nightscout/Trio/pull/1587)
- Community "trio-garmin-companion" for fēnix 8: watch face (IOB/COB/temp basal, delta, glucose, trend, loop age, 2 h graph) and watch app with bolus/carbs; data from Trio over Bluetooth through Garmin Connect — [k9track/trio-garmin-companion](https://github.com/k9track/trio-garmin-companion)
- TrioDocs does not mention third-party Garmin apps receiving Trio data — [TrioDocs Smart Watch](https://triodocs.org/configuration/settings/devices/smart-watch/)

### Inferences
- Trio users already have a Garmin solution; Glycosport's value for them is weaker unless its data field is better for sport. Running two Garmin data consumers concurrently is fine (separate Connect IQ apps).
- Pumps (prior knowledge, not verified this session): Loop supports Omnipod DASH/Eros and older Medtronic (via RileyLink); Trio adds Dana-i/RS and Medtrum in recent versions. iAPS is largely superseded by Trio.
- iOS integration path for Glycosport: Nightscout first; HealthKit as a no-cloud option (Loop/Trio write glucose, insulin delivery and carbs to Health — prior knowledge).

### Gaps
- No primary source fetched for current Loop/Trio pump lists, Live Activity details, or whether Trio's Garmin transmission protocol is documented for reuse.

## Apple HealthKit and Android Health Connect as sources

### Takeaway
HealthKit is real-time only when the writer writes in real time (xDrip4iOS, loops); Dexcom's own app delays Health by 3 hours, so it is useless for live display. Health Connect is the Android analogue (Juggluco writes to it).

### Cited Findings
- Dexcom G7 data reaches Apple Health after a three-hour delay; sync happens every 3 hours — [Dexcom FAQ](https://www.dexcom.com/en-us/m/faqs/how-do-i-share-my-glucose-data-with-the-apple-health-app)
- Third-party apps reading via HealthKit still face the 3-hour delay; only Dexcom's real-time partner API avoids it — [Levels support](https://support.levels.com/article/482-how-to-connect-dexcom-g7-to-levels-for-sensors-obtained-elsewhere)
- xDrip4iOS writes glucose to Apple Health on the same iPhone — [xDrip4iOS Sharing](https://xdrip4ios.readthedocs.io/en/latest/use/sharingAndServices/)
- Juggluco supports Health Connect — [Juggluco GitHub](https://github.com/j-kaltes/Juggluco/)

### Inferences
- HKObserverQuery with `enableBackgroundDelivery` for blood glucose is allowed, but iOS throttles delivery (frequency `.immediate` is not guaranteed; prior knowledge). Acceptable as secondary source, not primary for sport.
- HealthKit has `insulinDelivery` samples (basal/bolus) but no IOB; Glycosport would have to compute IOB itself — a medical-logic risk best avoided.
- Health Connect: background reads require the background-read permission (Android 14+) and are rate limited; prior knowledge.
- Medtronic/MiniMed Mobile and Abbott LibreLink HealthKit behaviour not verified.

### Gaps
- No verified data on which apps write glucose to Health Connect in real time, or on Health Connect read latency.

## Glooko/diasend and Tidepool

### Takeaway
Both are retrospective clinical platforms, not real-time sources. Glooko's API is a B2B partner program; Tidepool has public developer docs but no evidence of real-time push suitable for a watch.

### Cited Findings
- Glooko offers an API and EHR integration program (SMART on FHIR) for device makers, pharma, health systems and digital health partners; unifies 200+ devices — [Glooko third-party data FAQ](https://support.glooko.com/hc/en-us/articles/115003858589-What-third-party-fitness-and-health-data-can-I-sync-with-my-Glooko-account), [apis.io Glooko](https://apis.io/providers/glooko/)
- Glooko partnerships with Dexcom and Insulet — [Glooko press release](https://glooko.com/news_reg/glooko-partners-with-dexcom-and-insulet-to-add-leading-insulin-pump-and-cgm-devices-to-its-platform/)
- Tidepool is a nonprofit with developer docs for accessing data; welcome page gives no auth/partner/real-time detail — [Tidepool dev docs](https://dev-docs.tidepool.org/docs/welcome)

### Inferences
- Not viable for a live watch display; skip for Glycosport. Tidepool's Loop-derived "Tidepool Loop" status is not relevant to read access.

### Gaps
- Tidepool auth flow, partner requirements and data latency not retrieved; Glooko API terms not public.

## Existing Garmin Connect IQ CGM apps: data-source patterns

### Takeaway
The dominant pattern is the watch (via Garmin Connect Mobile's HTTP proxy) polling a Nightscout-compatible `sgv.json`: either a cloud Nightscout URL or a phone-local server (xDrip+ 17580, Juggluco 17580, AAPS 28891). Loop apps (AAPS, Trio) also push directly via Connect IQ messaging to their own watch apps.

### Cited Findings
- watchface.io CGM+ uses xDrip+/AAPS local servers; AAPS adds IOB/TBR/COB — [watchface.io](https://watchface.io/docs/cgm/xdrip-installation)
- Open-source faces for xDrip/Spike/Nightscout — [swissalpine](https://github.com/swissalpine/GARMIN-xDrip-Spike-Nightscout-Watchface), [MTR93600](https://github.com/MTR93600/Garmin-xDrip-Watchface)
- AAPS uses both HTTP and Connect IQ messaging — [GarminPlugin.kt](https://github.com/nightscout/AndroidAPS/blob/master/plugins/sync/src/main/kotlin/app/aaps/plugins/sync/garmin/GarminPlugin.kt)
- Juggluco: web server + Kerfstok watch app — [Juggluco GitHub](https://github.com/j-kaltes/Juggluco/)
- Trio: own watch face/data field fed over Bluetooth by the iPhone app — [TrioDocs](https://triodocs.org/configuration/settings/devices/smart-watch/)
- GlucoDataHandler aggregates many Android sources (AAPS, Juggluco, xDrip+, ESEL/Eversense, Dexcom BYODA, LibreLinkUp, Dexcom Share, Medtrum, Nightscout, notification reading incl. CamAPS FX and Dexcom G6/G7) and re-broadcasts; Garmin support via xDrip+ web-service format — [GlucoDataHandler GitHub](https://github.com/pachi81/GlucoDataHandler)

### Inferences
- Recommended source-agnostic design for Glycosport: normalise everything to a Nightscout-like record `{sgv, date, direction/delta, iob?, cob?}`. Connectors in priority order:
  1. Nightscout (iOS + Android, cloud; IOB/COB from devicestatus).
  2. Android local: `http://127.0.0.1:{17580|28891}/sgv.json` (xDrip+, Juggluco, AAPS, GlucoDataHandler compatible).
  3. Existing proprietary: CareLink (iOS), MiniMed Mobile notification (Android) — keep.
  4. HealthKit / Health Connect as fallback (no IOB, variable latency; Dexcom 3 h delay).
- Android notification reading (as GlucoDataHandler does) generalises Glycosport's current MiniMed approach to CamAPS FX, Dexcom, Eversense apps.
- iOS has no local inter-app glucose channel; cloud (Nightscout, vendor clouds) or HealthKit are the only options.

### Gaps
- Not surveyed: Connect IQ store apps that read LibreLinkUp/Dexcom Share directly from the watch; Garmin's own Dexcom partnership data field behaviour.
