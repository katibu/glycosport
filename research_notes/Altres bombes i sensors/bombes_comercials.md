# Commercial insulin pumps (non-Medtronic): data flow to phone/cloud and third-party real-time access

Research date: 2026-10-07. Scope: Tandem, Insulet Omnipod, Ypsomed/CamAPS, Roche Accu-Chek, Medtrum, Dana, Beta Bionics. Context: Glycosport is read-only (iPhone + Android) and pushes glucose to a Garmin watch during sport.

## Tandem t:slim X2 and Tandem Mobi (Control-IQ / Control-IQ+): apps, cloud, API, latency, IOB

### Takeaway
Tandem pumps upload to the Tandem Source cloud via the t:slim mobile app / Tandem Mobi app **once per hour**. There is no public third-party API. The community tool tconnectsync scrapes Tandem Source's undocumented API (US and EU regions), and the author warns its CGM data lags by more than 30 minutes. That makes Tandem unusable for real-time glucose on a watch unless the CGM is read directly (Dexcom/Libre). Tandem Mobi with Control-IQ+ began shipping in Spain and 11 other markets in September 2026.

### Cited Findings
- The t:slim mobile app uploads t:slim X2 pump and therapy data to Tandem Source **every hour**. The Tandem Mobi app likewise uploads to the Tandem Cloud every hour. The app must stay logged in and can run in the background. A first upload can take "a few minutes or up to three days" — [Tandem support: Pump data not uploading to Tandem Source](https://www.tandemdiabetes.com/support-center/software-and-apps/tandem-mobi-mobile-app/article/pump-data-not-uploading-to-tandem-source); [Tandem: data sharing between t:slim mobile and Tandem Source](https://www.tandemdiabetes.com/support-center/software-and-apps/tandem-source/article/data-sharing-between-tslim-mobile-and-tandem-source)
- Tandem Source combines t:connect, t:connect HCP and t:connect Portal into one platform. The legacy t:connect web is being replaced — [Tandem Source (providers)](https://www.tandemdiabetes.com/providers/products/tconnect); [tconnectsync search summary](https://newreleases.io/project/github/jwoglom/tconnectsync/release/v3.0.0)
- tconnectsync (jwoglom, GitHub) is **unofficial**:
  - It queries Tandem's undocumented APIs and uploads basal, bolus, pump events (alarms, suspend/resume, sleep/exercise modes) and insulin profiles to Nightscout.
  - From v2.0 it uses Tandem Source only. The legacy t:connect APIs were removed.
  - It supports t:slim X2 and Mobi, with a `TCONNECT_REGION` setting for US or EU.
  - The author tested it only on a US Eastern timezone pump.
  - Default polling interval is 5 minutes.
  - Its optional CGM sync "WILL DELIVER CGM DATA WITH A SIGNIFICANT (>30 MINUTE) LAG".
  - Sources: [github.com/jwoglom/tconnectsync](https://github.com/jwoglom/tconnectsync)
- On June 30 (2025) Tandem made backwards-incompatible changes to Tandem Source's internal API, which broke tconnectsync (HTTP 404). The fix was v3.0.0 — [newreleases.io tconnectsync v3.0.0](https://newreleases.io/project/github/jwoglom/tconnectsync/release/v3.0.0)
- Tandem Mobi with Control-IQ+ is shipping to eligible customers in Belgium, the Czech Republic, Denmark, Finland, Germany, Israel, Italy, Luxembourg, **Spain**, Sweden, Switzerland and the UK (announced September 2026). Control-IQ+ predicts glucose 30 minutes ahead and adjusts insulin every 5 minutes — [BusinessWire, 2026-09-28](https://secure.businesswire.com/news/home/20260928831177/en/Tandem-Mobi-Automated-Insulin-Delivery-System-Now-Available-in-Twelve-International-Markets) (page returned 403; facts taken from the search snippet)
- The t:slim X2 mobile app is marketed in the UK and Ireland — [makingdiabeteseasier.com UK](https://www.makingdiabeteseasier.com/uk/products/tslim-x2-mobile-app)
- NHS Forth Valley (Dec 2025) gives patients instructions to create a Tandem Source account and install the app, which confirms the EU/UK workflow — [NHS Forth Valley PDF](https://nhsforthvalley.com/wp-content/uploads/2025/12/How-to-create-a-Tandem-Source-account-update-pump-software-and-install-app.pdf)

### Inferences
- With hourly uploads, any cloud-based read (official or tconnectsync) is at best about 60 minutes stale for pump data. It is useless for live glucose during sport.
- For Tandem users, Glycosport should read the CGM directly instead:
  - Dexcom Share, which is the CGM's own channel.
  - LibreLinkUp, where the CGM is Libre.
- Tandem pumps pair with Dexcom G6/G7 or Libre 2 Plus / Libre 3 Plus depending on region. This comes from background knowledge, not a source retrieved here.
- tconnectsync logs in with the user's own credentials to an undocumented API. Tandem has broken it unannounced before (June 2025). Shipping something similar inside a commercial app carries ToS and maintenance risk.
- IOB is shown in the Tandem apps, and Tandem Source pump events include boluses and basal. tconnectsync does not list IOB among its synced data types, so IOB would have to be derived.

### Gaps
- No official Tandem partner or third-party API program was found.
- Tandem's exact ToS clause on automated access was not retrieved.
- Whether the Tandem Mobi app or t:slim app writes glucose to Apple Health / Health Connect was not confirmed.
- The t:slim X2 commercial status in Spain specifically (distributor, reimbursement) was not confirmed.

## Insulet Omnipod 5 and Omnipod DASH: Glooko, VIEW/Display, third-party access, Apple Health / Health Connect

### Takeaway
In Europe, Omnipod 5 data reaches Glooko from the **Controller** (Wi-Fi or built-in SIM) about **every hour**. There is no documented third-party API, no follower app for Omnipod 5 in the EU sources found, and no evidence that the Omnipod 5 app writes to Apple Health or Health Connect. Real-time glucose for Omnipod 5 users has to come from the paired CGM's own cloud (Dexcom Share or LibreLinkUp).

### Cited Findings
- Omnipod 5 uploads to Glooko from the controller: "Omnipod 5 data should upload and be available every hour." Upload uses Wi-Fi or the built-in SIM. Cloud upload is the only method, with no PC cable — [Omnipod UK FAQ: data management](https://omnipod.com/en-gb/current-podders/resources/omnipod-5/faqs/data-management)
- HCPs see Omnipod 5 data through a Glooko ProConnect code, "at the same time it is available in their personal Glooko account" — [Omnipod UK FAQ](https://omnipod.com/en-gb/current-podders/resources/omnipod-5/faqs/data-management); [OP5 Glooko guide EN-GB](https://www.omnipod.com/sites/default/files/OP5_Glooko_GUIDE-EN_GB.pdf)
- Omnipod 5 is available in the UK and the Netherlands with Dexcom G6 and FreeStyle Libre 2 Plus, later also Dexcom G7, and in France. In England the OP5 + G7 combination did not meet the commercial threshold policy — [Omnipod UK HCP availability FAQ](https://www.omnipod.com/en-gb/hcp/products/omnipod-5/faqs/availability-and-access); [Nasdaq/Insulet achievements](https://www.nasdaq.com/articles/insulet-podd-unveils-key-achievements-omnipod-5-system)
- In Finland, Omnipod 5 data goes automatically to the Glooko cloud — [Fimlab Finland](https://fimlab.fi/en/diabetes-devices/omnipod-5-smart-pump-system/)
- Omnipod 5 App for iPhone timeline (US):
  - FDA-cleared October 2023.
  - Fully launched in the US in October 2024 with G6.
  - Dexcom G7 support for all US users in June 2025.
  - The app can control the Pod from a compatible iPhone or Android phone without the Controller.
  - Sources: [BusinessWire 2025-06-10](https://www.businesswire.com/news/home/20250610766006/en); [Drug Delivery Business](https://www.drugdeliverybusiness.com/insulet-launches-omnipod-5-iphone-app-g7/)
- Omnipod VIEW (DASH era): lets up to 12 people view PDM data, including alerts and alarms, **IOB**, last bolus, last BG, current basal program and PDM battery. Omnipod DISPLAY mirrors the PDM to the user's own phone — [Omnipod VIEW apps page](https://www.omnipod.com/VIEW); [Omnipod VIEW App Store](https://apps.apple.com/us/app/omnipod-view/id1380496833)
- An FDA GUDID record for the Omnipod (DASH) VIEW app shows "Active: false" as of 2024-07-29. This hints that it is being retired, but the source is not explicit — [AccessGUDID](https://accessgudid.nlm.nih.gov/devices/10385081120272)

### Inferences
- An hourly Glooko upload is far too slow for real time. Glooko has no public consumer API, so there is no official cloud path for a third-party app.
- For Omnipod 5 users in Spain, Glycosport would use the CGM's own cloud:
  - Dexcom Share for G6/G7.
  - LibreLinkUp for Libre 2 Plus. Omnipod 5 pairs with the Libre 2 Plus sensor directly, so whether LibreLinkUp gets data in that setup is uncertain and needs checking.
- Unofficial access exists for DASH/Eros (Loop on iOS, AndroidAPS), where the open-source app replaces the controller. This is background knowledge and not cited here. No community path to read Omnipod 5 data from the Insulet app was found.

### Gaps
- Apple Health / Health Connect writing by the Omnipod 5 app is not documented in any source found. Treat it as "not supported" until verified on the app listing.
- Omnipod 5 phone-app (Android/iPhone) availability in Spain was not confirmed. Spanish availability of Omnipod 5 itself was also not confirmed by a Spanish source.
- Whether VIEW/DISPLAY work with Omnipod 5 in the EU was not found. They appear to be DASH-only.

## Ypsomed mylife YpsoPump + mylife CamAPS FX / mylife Loop: platforms, Glooko, companion, broadcast

### Takeaway
mylife CamAPS FX runs on Android and, since 2025, iOS, including in **Spain**. It works with YpsoPump and Dexcom G6/G7 or FreeStyle Libre 3/3 Plus. It has an official **Companion** feature, which is email-invite, real-time remote monitoring of glucose, insulin and alerts on iPhone or Android. Data also goes to Glooko / myInsight+. No public API, Apple Health / Health Connect write, or xDrip-style broadcast from CamAPS was documented.

### Cited Findings
- The CamAPS FX iOS app ran a Swedish pilot in March 2025. It expanded in May 2025 to AT, DK, FI, DE, IE, LU, NO, CH and UK, and then to AU, BE, CZ, FR, IT, NL, NZ, PL and **Spain** — [Ypsomed media release](https://www.mylife-diabetescare.com/en/community/media-releases/media-release-detail/ypsomed-and-camdiab-expand-availability-of-mylife-camaps-fx-on-ios)
- CamAPS FX combines YpsoPump with Dexcom G7, FreeStyle Libre 3 or Libre 3 Plus. Older docs also list the Dexcom G6 transmitter — [Ypsomed media release](https://www.mylife-diabetescare.com/en/community/media-releases/media-release-detail/ypsomed-and-camdiab-expand-availability-of-mylife-camaps-fx-on-ios); [mylife support FAQ](https://www.mylife-diabetescare.com/en/get-started/support-faq)
- Remote monitoring of glucose and insulin data is via "companion" in the mylife CamAPS FX app. Data is shared with HCPs via Glooko. The myInsight+ data-sharing function is available in all countries and operating systems — [mylife Loop page](https://www.mylife-diabetescare.com/en/mylife-loop.html)
- Companion setup:
  - The user invites the companion by email from the Share menu.
  - The companion needs their own CamAPS FX account with a different email.
  - The feature does not work with a virtual pump.
  - Glooko is linked from the Share screen.
  - Settings restore from the cloud.
  - Source: [mylife support FAQ](https://www.mylife-diabetescare.com/en/get-started/support-faq)
- The iPhone companion feature launched on 23 September 2025 in the UK and Sweden. Caregivers see real-time glucose, insulin delivery and alerts. Companions can use iPhone or Android and follow both Android and iPhone users. Both sides must run the latest version — [Diabetes Times](https://diabetestimes.co.uk/camdiab-launches-iphone-companion-feature-for-camaps-fx/); [DISN UK](https://www.disn-uk.co.uk/news/camdiab-launches-iphone-companion-feature-for-camaps-fx)
- CamAPS FX also works with the Dana-i pump. A DRWF 2023 leaflet covers "Dana-i + CamAPS" — [DRWF PDF](https://www.drwf.org.uk/media/id0fc1ja/dana-i-camaps-drwf-2023.pdf)

### Inferences
- The companion channel is real-time but closed: a CamDiab cloud plus the CamAPS app as viewer. A third party could only read it by reverse-engineering CamDiab's follower API, which would carry high ToS risk. No such community project was found.
- Glycosport's realistic path for CamAPS users is the CGM's own cloud: Dexcom Share for G6/G7, LibreLinkUp for Libre 3. Whether LibreLinkUp still receives data while CamAPS holds the Libre 3 connection is not confirmed.

### Gaps
- Glooko upload frequency from CamAPS was not found.
- Whether CamAPS FX writes to Apple Health or Health Connect was not found.
- Whether the Android CamAPS sends any local broadcast intent (as xDrip+ does) was not found. The xDrip+ inter-app docs describe xDrip's own broadcast, not CamAPS's ([xDrip interapp](https://xdrip.readthedocs.io/en/latest/use/interapp)).
- Companion rollout outside the UK and Sweden (for example Spain) was not confirmed.

## Roche Accu-Chek Insight / Accu-Chek Solo (mySugr): data access

### Takeaway
Roche is winding down its pump business. **mySugr Pump Control for Accu-Chek Insight is retired on 29 June 2026**, and Accu-Chek pump consumables are being withdrawn (UK/IE by January 2026, Australia by June 2026). This is a dead end for Glycosport.

### Cited Findings
- The Accu-Chek Insight pump is being discontinued, so mySugr Pump Control (automatic bolus import) is retired on 29 June 2026. Historical boluses remain in the mySugr logbook, and manual logging and the bolus calculator continue. The page does not list countries — [mySugr support](https://www.mysugr.com/support/en/information-about-discontinuation-mysugr-pump-control-june-29th-2026)
- Roche is phasing out consumables for all Accu-Chek insulin pumps in the UK and Ireland by end of January 2026, and through NDSS Australia from 30 June 2026. Affected items include Spirit, FlexLink, TenderLink and Rapid-D Link — [NDSS](https://www.ndss.com.au/news/roche-insulin-pump-consumables-discontinuation/); [mySugr search summary / Accu-Chek UK](https://www.accu-chek.co.uk/products/insulin-delivery-systems/accu-chek-solo)
- The Spanish regulator AEMPS issued recalls of certain Accu-Chek Solo cannulas (leak risk) and of Insight adapters and tubing — [AEMPS Solo](https://www.aemps.gob.es/informa/cese-de-utilizacion-y-retirada-del-mercado-de-determinadas-canulas-accu-chek-solo-por-riesgo-de-fugas-de-insulina/); [AEMPS Insight](https://www.aemps.gob.es/informa/la-aemps-informa-del-cese-de-utilizacion-y-retirada-del-mercado-de-determinadas-adaptadores-y-tubos-para-bombas-de-insulina-accu-chek-insight/)

### Inferences
- Roche pumps are not worth supporting. Users on Insight and Solo will migrate to other pumps through 2026.
- Insight was historically supported by AndroidAPS (background knowledge, not cited here).

### Gaps
- An explicit Spain/EU end-of-sale date for Accu-Chek Solo and Insight was not found.
- No mySugr public API was found.

## Medtrum TouchCare Nano (A8 / 300U), EasyPatch / EasyFollow / EasyView: follower API

### Takeaway
Medtrum offers an official real-time follower app (EasyFollow, unlimited followers, pump and CGM data) backed by the Medtrum cloud (EasyView). There is no public API. An unofficial third-party app (Zukka) reportedly reads EasyView follower data. AndroidAPS has a native Nano driver, but a patch activated by AAPS cannot be used by the Medtrum app.

### Cited Findings
- EasyFollow: "share Real-Time data from your CGM and Patch Pump with loved ones", with real-time alarms and unlimited followers. EasyView is the cloud reporting and sharing site. EasyTouch (PDM companion) uploads data every 2 minutes. EasyPatch controls the pump from the phone. There are Apple Watch widgets for EasySense, EasyTouch and EasyFollow — [Medtrum apps page](https://www.medtrum.com/supports/application); [MedicalExpo Medtrum](https://www.medicalexpo.com/prod/medtrum/product-301366-1008263.html)
- EasySense uploads Medtrum CGM data to the Medtrum cloud — [App Store: Medtrum EasySense](https://apps.apple.com/ee/app/medtrum-easysense-mmol-l/id1265786281)
- Zukka (an iOS app) added "Medtrum EasyView follower mode" for patient and caregiver accounts. This is unofficial — [App Store: Zukka](https://apps.apple.com/mx/app/zukka/id6743448282)
- AndroidAPS has supported Medtrum TouchCare Nano (bases MD0201, MD8201) and 300U (MD8301) since AAPS 3.2. It supports SMB and TBR but not extended bolus. "The PDM and Medtrum App will not work with a patch activated by AAPS" — [AAPS docs: Medtrum Nano](https://androidaps.readthedocs.io/en/3.1/Configuration/MedtrumNano.html)
- Medtrum is not listed among standard Nightscout uploaders — [Nightscout supported uploaders](https://nightscout.readthedocs.io/en/latest/uploader/uploaders.html)

### Inferences
- The EasyView/EasyFollow cloud seems to update near real time (EasyTouch uploads every 2 minutes). If Medtrum users matter, it is the most promising non-Medtronic pump cloud for a third-party reader. Any access would be via an undocumented API, as Zukka does, with ToS risk.
- Medtrum pumps pair with Medtrum's own CGM (TouchCare Nano CGM). This is background knowledge, not cited.

### Gaps
- Whether Medtrum sells in Spain was not confirmed.
- iOS/Android availability per app was not stated on the Medtrum page.
- Whether EasyFollow exposes IOB, basal and boluses in detail was not confirmed beyond "pump status / insulin delivery".
- No Medtrum partner program was found.

## Dana-i / Dana RS (AnyDANA app; used with AndroidAPS / CamAPS)

### Takeaway
Dana-i (SOOIL) is controlled by the AnyDANA app on Android and iOS over BLE 5.2. It is a first-class pump for AndroidAPS (Dana RS from 2017, and Dana-i from AAPS 3.0) and for CamAPS FX. No manufacturer cloud API or follower app was found. In open-source setups data reaches Nightscout via AAPS, which Glycosport could read.

### Cited Findings
- Dana-i: BLE 5.2, "full-featured Android and iOS control via the AnyDana app", 82 g, 300 U reservoir fillable from 50 U — [AAPS docs: DanaRS and Dana-i](https://androidaps.readthedocs.io/en/3.1/Configuration/DanaRS-Insulin-Pump.html)
- AAPS supports DanaRS (2017+) and Dana-i (from AAPS 3.0). Pairing uses a 6-digit PIN on the pump — [AAPS docs](https://androidaps.readthedocs.io/en/latest/CompatiblePumps/DanaRS-Insulin-Pump.html)
- Dana-i is used with CamAPS FX in the UK (DRWF leaflet) — [DRWF PDF](https://www.drwf.org.uk/media/id0fc1ja/dana-i-camaps-drwf-2023.pdf)

### Inferences
- For Dana users on AAPS, Nightscout is the de facto real-time cloud (about 5-minute cadence), carrying glucose, IOB, COB, basal, boluses and carbs. AAPS "following only" docs describe followers ([AAPS FollowingOnly](https://androidaps.readthedocs.io/fr/3.2/_sources/RemoteFeatures/FollowingOnly.md.txt)).
- A Nightscout client in Glycosport would cover Dana, Medtrum-on-AAPS, Omnipod DASH-on-Loop/AAPS, and tconnectsync users in one integration. This is the main cross-pump opportunity.

### Gaps
- No AnyDANA cloud or follower feature was documented.
- Dana commercial availability in Spain was not confirmed.

## Beta Bionics iLet: app and data access

### Takeaway
The iLet Bionic Pancreas has an official iLet Mobile App (iOS and Android) that mirrors the pump home screen in real time and syncs to the Beta Bionics cloud. All sources are US-focused, and no CE mark or European launch was found, so treat it as **US-only**.

### Cited Findings
- The iLet app shows current glucose, trend and notifications in real time, syncs data and reports, and shares data with HCPs — [App Store: iLet](https://apps.apple.com/us/app/-/id1553486890)
- The iLet Mobile App is on both Google Play and the App Store — [Beta Bionics app pairing steps](https://www.betabionics.com/resources/ilet-app-pairing-steps); [iLet Mobile App User Guide](https://www.betabionics.com/wp-content/uploads/LA000056-iLet-Mobile-App-User-Guide-v2.3-1.pdf)
- In June 2026 Beta Bionics published a near-real-time public real-world-data dashboard. It is aggregated outcomes, not per-user data — [GlobeNewswire 2026-06-02](https://www.globenewswire.com/news-release/2026/06/02/3305268/0/en/Beta-Bionics-First-in-Automated-Insulin-Delivery-to-Publish-Near-Real-Time-Real-World-Data-on-a-Public-Website.html)
- The iLet launched with Abbott Libre integration in the US — [Drug Delivery Business](https://www.drugdeliverybusiness.com/beta-bionics-launches-ilet-abbott-libre/)

### Inferences
- iLet is not relevant to Glycosport's Spain/EU market in 2026.

### Gaps
- No evidence of a CE mark or EU sales was found. Absence is not proof.
- No third-party API was found.

## Cross-cutting: which systems are sold/used in Spain/Europe in 2026, and what this means for Glycosport

### Takeaway
In Spain in 2026 the realistic non-Medtronic pump systems are:
- Tandem Mobi (launched September 2026), and probably t:slim X2.
- Omnipod 5.
- mylife YpsoPump + CamAPS FX (Android + iOS).
- Dana-i, mainly with CamAPS or DIY AAPS.
- Possibly Medtrum.

Roche is exiting pumps, and iLet is US-only. **None of them offers an official real-time third-party API.**
- Tandem and Omnipod 5 upload to their clouds only hourly.
- CamAPS and Medtrum have real-time but closed follower channels.

The practical route for Glycosport is to read the **CGM's own cloud** (Dexcom Share / LibreLinkUp) and optionally **Nightscout** for DIY users.

### Cited Findings
- Tandem Mobi in Spain — [BusinessWire 2026-09-28](https://secure.businesswire.com/news/home/20260928831177/en/Tandem-Mobi-Automated-Insulin-Delivery-System-Now-Available-in-Twelve-International-Markets)
- CamAPS FX iOS in Spain — [Ypsomed](https://www.mylife-diabetescare.com/en/community/media-releases/media-release-detail/ypsomed-and-camdiab-expand-availability-of-mylife-camaps-fx-on-ios)
- Roche exits: mySugr Insight retired June 2026, consumables withdrawn — [mySugr](https://www.mysugr.com/support/en/information-about-discontinuation-mysugr-pump-control-june-29th-2026); [NDSS](https://www.ndss.com.au/news/roche-insulin-pump-consumables-discontinuation/)
- Upload cadences found:

  | System | Upload cadence | Source |
  |---|---|---|
  | Tandem | 60 min | [Tandem](https://www.tandemdiabetes.com/support-center/software-and-apps/tandem-mobi-mobile-app/article/pump-data-not-uploading-to-tandem-source) |
  | Omnipod 5 to Glooko | 60 min | [Omnipod](https://omnipod.com/en-gb/current-podders/resources/omnipod-5/faqs/data-management) |
  | Medtrum EasyTouch | 2 min | [Medtrum](https://www.medtrum.com/supports/application) |
  | CamAPS companion | "real-time" | [Diabetes Times](https://diabetestimes.co.uk/camdiab-launches-iphone-companion-feature-for-camaps-fx/) |

### Inferences
- Summary of official vs unofficial access:

  | System | Official third-party API | Unofficial access | Real-time? | IOB exposed |
  |---|---|---|---|---|
  | Tandem | None | tconnectsync (Nightscout) | No | Not in tconnectsync |
  | Omnipod 5 | None | None found | No | — |
  | CamAPS FX | None | None found | Companion only | Companion shows insulin data |
  | Medtrum | None | Zukka reads EasyView | Likely | Unconfirmed |
  | Dana | None | AAPS to Nightscout | Yes | Yes |
  | Roche | — | — | — | Being retired |
  | iLet | — | — | — | US-only |

- Spain-specific reimbursement and market share for each pump were not researched. That needs Spanish sources (SED, regional health services).

### Gaps
- Spanish market availability of Omnipod 5, Medtrum, Dana-i and t:slim X2 was not confirmed by Spanish sources in this pass.
- Apple Health / Health Connect behaviour of the Tandem, Omnipod 5 and CamAPS apps is undocumented in the sources found. It should be verified hands-on or from the app store listings.
