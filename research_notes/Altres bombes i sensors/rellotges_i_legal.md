# CGM/pump data on sports watches: existing apps, data sourcing, and the legal/ToS landscape (EU/Spain, US context)

Research date: 2026-10-07. This is research, not legal advice. Where sources were thin or not primary, that is flagged.

## 1. Official manufacturer integrations (Dexcom, Abbott, Medtronic, Tandem/Omnipod) with watches

### Takeaway
Dexcom is the only CGM maker with an official Garmin integration (Connect IQ widget + data field, G6/G7, phone with Dexcom app required, explicitly "secondary display / passive monitoring"). Abbott has no official Garmin integration as of Sept 2026. Medtronic's only official watch path is Apple Watch via MiniMed Mobile (780G, iOS only), with no Garmin or Wear OS support found.

### Cited Findings
- Dexcom Connect IQ app (widget) shows current glucose, trend and 3 h history; a separate Dexcom Connect IQ data field shows glucose alongside activity metrics during runs/rides — [Wareable](https://www.wareable.com/garmin/garmin-watch-blood-glucose-monitoring-app-dexcom-cgm); [Garmin blog](https://www.garmin.com/en-US/blog/health/how-garmin-and-dexcom-work-together/)
- Launched US-only at first; a later update added Canada, UK, France and Germany — [Wareable](https://www.wareable.com/garmin/garmin-watch-blood-glucose-monitoring-app-dexcom-cgm). Garmin France issued an expansion press release in April 2023 — [Garmin FR PDF](https://www.garmin.com/fr-FR/newsroom/wp-content/uploads/2023/04/CP-Garmin-Dexcom-Connect-IQ.pdf)
- Garmin Spain published a Spanish-language newsroom release ("Las personas con diabetes ahora pueden ver los datos de MCG de Dexcom en su reloj inteligente o ciclocomputador Garmin") — [Garmin ES newsroom](https://www.garmin.com/es-ES/newsroom/?p=45). This strongly suggests Spain is covered, but I did not confirm availability in the Spanish Connect IQ store directly.
- Users outside supported countries reported the data field was unavailable (forum thread "dexcom datafield outside the usa") — [Garmin forums](https://forums.garmin.com/sports-fitness/cycling/f/accessories-sensors/308492/dexcom-datafield-outside-the-usa)
- Requirements (Dexcom UK page): Dexcom G6 or G7, a compatible phone running the Dexcom app with an active data connection, phone within Bluetooth range (about 6 m) of both the sensor and the Garmin device. The page labels it "secondary display of data" for "passive monitoring only" and warns against therapeutic decisions (for example insulin dosing) based on the Garmin display — [Dexcom UK](https://www.dexcom.com/en-gb/garmin)
- Dexcom G7 also offers "Direct to Watch" on Apple Watch, but that path cannot share real-time data with health-app partners such as Sugarmate or Happy Bob — [Dexcom FAQ](https://www.dexcom.com/en-us/faqs/will-my-apple-watch-share-glucose-data-with-health-apps-like-sugarmate-or-happy-bob)
- Abbott: "Dexcom paid to be on Garmin watches, while Abbott ... has not"; Libre reaches Garmin users only through third-party developers (Sept 2026 commentary) — [Vora blog](https://askvora.com/blog/sugar-sense-cgm-glucose-garmin-watch) (secondary source, opinionated)
- Medtronic: MiniMed Mobile can show pump and sensor data on an Apple Watch, only for 780G users; only the Apple version supports a smartwatch. The pump must be within about 20 ft of the phone and the app must be running — [ADCES danatech](https://www.adces.org/danatech/apps-dtx/find-apps-tools/product-detail/minimed-mobile-app); EMEA guide: [Medtronic PDF](https://resources.cloud.medtronic-diabetes.com/sites/prd/files/documents/2024-01/emea-sof-2300007_getting_started_minimed_mobile_with_apple_watch-.pdf); Spanish guide: [Medtronic ES PDF](https://resources.cloud.medtronic-diabetes.com/sites/prd/files/documents/2024-04/guia_de_inicio_minimed_mobile_iwacth.pdf)
- Medtronic's US precedent for a cleared secondary display: MiniMed Connect (uploader + app + CareLink Connect) was cleared under 21 CFR 862.1350 / product code PJT on 8 May 2015 — [FDA K151236](https://www.accessdata.fda.gov/cdrh_docs/pdf15/K151236.pdf)
- Tandem: the t:slim mobile app was authorised by Health Canada (Sept 2025), and the FDA cleared an Android Tandem Mobi app in Nov 2025, with a limited release in Dec 2025 — [BusinessWire](https://www.businesswire.com/news/home/20250904665715/en); no watch app was found.

### Inferences
- The official Garmin route covers only Dexcom. Medtronic users (Glycosport's audience) have no official Garmin or Android-watch option, so Glycosport fills a real gap.
- Dexcom's own wording ("secondary display", "passive monitoring", "no therapeutic decisions") is the template that regulators and stores already accept. Glycosport's disclaimers should mirror it.

### Gaps
- Exact current country list for the Dexcom Connect IQ apps, and Spain store availability: not confirmed from a primary Dexcom/Garmin page.
- Whether Abbott's Libre app offers an Apple Watch complication in Spain: not verified.
- Omnipod 5 and Tandem watch features: none found (absence in results, not proof that none exist).

## 2. Third-party Connect IQ CGM apps and Garmin store policy

### Takeaway
A healthy ecosystem of third-party Connect IQ CGM apps already lives in the Garmin store, using Dexcom Share, LibreLinkUp, Nightscout and local xDrip+/AAPS sources, and some are even paid (Sugar Sense). None found supports Medtronic CareLink directly. Garmin's written rule says FDA-regulated medical apps cannot go in the store unless they carry documentation or a "not for medical treatment, educational purposes" disclaimer. This is enforced unevenly; one rejection is documented.

### Cited Findings
- Sugar Sense (Estonia, Connect IQ widget + data field, shipped Aug 2026): reads Libre 2/2+/3/3+ via LibreLinkUp, Dexcom G6/G7 via Dexcom Share, and any Nightscout site. Runs on 140+ Garmin watches/Edge units. The Garmin display is Premium at $9.99/month or $39.99/year. It refreshes over Bluetooth via Garmin Connect on the phone. The disclaimer says it "is not a medical device and is not intended to diagnose, treat, cure or prevent any disease" — [the5krunner](https://the5krunner.com/2026/09/02/sugar-sense-libre-dexcom-and-nightscout-glucose-on-garmin/); [Garmin dev forum post](https://forums.garmin.com/developer/connect-iq/f/app-ideas/441105/sugar-sense-real-time-cgm-glucose-display-for-garmin-watches)
- CGM+ / watchface.io: supports Dexcom G6/G7 (needs Dexcom Share enabled), Libre 1/2/3 via LibreLinkUp, Nightscout (URL + optional API secret), and local xDrip+, AndroidAPS and Spike — [watchface.io docs](https://watchface.io/docs/cgm-glucose-monitors); [Dexcom setup](https://watchface.io/docs/cgm/dexcom-installation); [Nightscout setup](https://watchface.io/docs/cgm/nightscout-installation)
- A Connect IQ developer "bruder_jakob" has published glucose data fields for years (mentioned in comments) — [the5krunner](https://the5krunner.com/2026/09/02/sugar-sense-libre-dexcom-and-nightscout-glucose-on-garmin/)
- Gluroo / GotCGM offer smartwatch glucose display paths — [Gluroo blog](https://gluroo.com/blog/glucrew/blood-sugar-readings-smartwatch-gluroo/)
- Prototype Garmin apps reading LibreLinkUp: LibreGlucoseWatcher — [zff.dev](https://zff.dev/pleonex/LibreGlucoseWatcher)
- Garmin "App Approval Exceptions" wiki: apps subject to FDA mobile medical app or clinical decision support guidance may need to include documentation, or update their description to say the app is "not intended to be used for the purposes of medical treatment and is intended for educational purposes only". Otherwise they cannot be on the Connect IQ store, though developers may distribute outside it — [Garmin dev wiki](https://forums.garmin.com/developer/connect-iq/w/wiki/10/app-approval-exceptions/revision/8)
- A developer reported rejection of a medical-staff app as "not approvable ... without FDA approval"; community advice was to reframe the app as generic. Outcome unresolved — [Garmin forum](https://forums.garmin.com/developer/connect-iq/f/connect-iq-web-store/442110/getting-approval-for-medical-app/2056150)

### Inferences
- Precedent strongly favours approval for a read-only glucose display with a clear "not a medical device / not for treatment decisions" disclaimer in the store description. Sugar Sense and CGM+ show this passes review even for paid apps.
- Glycosport's Medtronic source is a genuine differentiator; no store competitor was found that reads CareLink directly. Nightscout-based apps reach Medtronic users only if they run a CareLink-to-Nightscout bridge.

### Gaps
- No documented takedown of a CGM Connect IQ app was found.
- Install counts and popularity figures for these apps were not retrieved.
- Garmin's current Connect IQ developer agreement text on medical apps was not fetched directly. The wiki page is a community/Garmin wiki revision and may be dated.

## 3. Apple App Store and Google Play policies for CGM-display apps

### Takeaway
Apple 1.4.1 subjects medical apps to "greater scrutiny" and requires accuracy disclosure, doctor reminders and a link to clearance if one exists. Apple 5.1.1(ix) says healthcare apps "should be submitted by a legal entity", not an individual. That second rule is the bigger practical risk for a personal developer. Google Play requires a Health apps declaration, a privacy policy and, for non-device apps, a specific "not a medical device" disclaimer. Open-source CGM clients (xDrip4iOS, Spike) have historically been kept out of the App Store.

### Cited Findings
- Apple 1.4.1: "Medical apps that could provide inaccurate data or information, or that could be used for diagnosing or treating patients may be reviewed with greater scrutiny." Apps must disclose data and methodology for accuracy claims. They "should remind users to check with a doctor", and if "your medical app has received regulatory clearance, please submit a link" — [Apple App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/)
- Apple 5.1.1(ix): apps in "highly regulated fields (such as ... healthcare ...)" or "that require sensitive user information should be submitted by a legal entity that provides the services, and not by an individual developer" — [Apple](https://developer.apple.com/app-store/review/guidelines/)
- Apple 5.1.3: HealthKit data may not be used for marketing, advertising or use-based data mining — [Apple](https://developer.apple.com/app-store/review/guidelines/)
- Developers report 1.4.1 rejections for apps connected to external medical hardware, with Apple asking for regulatory clearance documentation for the hardware and evidence the app works as described — [Apple dev forums](https://developer.apple.com/forums/thread/713352); [drobinin.com](https://drobinin.com/consulting/healthkit-medical/building-medical-and-healthkit-apps-on-ios/) (consultant summary)
- xDrip4iOS is not in the App Store and has been distributed through TestFlight or self-build. A Ukrainian team republished the code as "Shuggah" on the App Store after adding a privacy statement and disclaimer. Spike is no longer developed — [AAPS docs](https://androidaps.readthedocs.io/en/latest/RemoteFeatures/FollowingOnly.html); [diabetes.org.uk forum](https://forum.diabetes.org.uk/boards/threads/i-miss-spike-how-can-i-get-bs-on-watch.107415)
- Google Play: all developers must complete the Health apps declaration (rolled out 2024). Apps that are medical devices/SaMD must hold clearance and are labelled "Medical Device". Non-device apps must include a disclaimer that the app is "not a medical device and does not diagnose, treat, cure, or prevent any medical condition" and remind users to consult a professional. A privacy policy is required in Play Console and in the app — [Google Play Help: Health apps declaration](https://support.google.com/googleplay/android-developer/answer/14738291); [Health Content and Services policy](https://support.google.com/googleplay/android-developer/answer/9878878)
- Store-accepted third-party CGM display apps exist (Sugar Sense free on iOS and Android; Gluroo) — [the5krunner](https://the5krunner.com/2026/09/02/sugar-sense-libre-dexcom-and-nightscout-glucose-on-garmin/); [Gluroo](https://gluroo.com/blog/glucrew/blood-sugar-readings-smartwatch-gluroo/)

### Inferences
- The main App Store risk for Glycosport is probably 5.1.1(ix), an individual developer account in healthcare, more than 1.4.1. Publishing under a legal entity (an autonomous-worker or company account) would reduce it. Also, the Spike/xDrip4iOS problems involved apps acting as primary receivers with alarms, not pure displays.
- A second risk is reviewers asking for CareLink authorisation or Medtronic permission, since the app logs into a third-party medical cloud with user credentials. No documented case was found either way.

### Gaps
- No primary source on why Spike was removed (the commonly cited reason, Apple objecting to medical-device behaviour without clearance, is not verified here).
- No sources found on Nightguard, Glucose Live or Sugarmate App Store review history.

## 4. EU MDR 2017/745: is a read-only display of CGM data a medical device? Spain AEMPS; FDA comparison

### Takeaway
Under MDCG 2019-11 (Rev.1 June 2025), software whose action on data is limited to storage, archival, communication or simple search is generally not MDSW. A pure secondary display with no alarms, analysis or dosing advice and a clear non-medical intended purpose has a reasonable argument for being outside the MDR. Adding alarms, predictions or therapy advice would likely move it into MDSW, probably Class IIa or higher under Rule 11. No AEMPS-specific position on CGM displays was found. In the US, CGM secondary displays are a Class II, 510(k)-exempt device type (PJT), so the US treats them as devices, though with a light touch.

### Cited Findings
- MDCG 2019-11 is the EU guidance on qualification and classification of software under MDR/IVDR. Rev.1 was published 17 June 2025 — [GMP Insiders](https://gmpinsiders.com/mdcg-2019-11-rev1-mdr-ivdr/); [mdrregulator.com](https://mdrregulator.com/news/revised-mdcg-2019-11-guidance-updated-approach-to-qualification-and-classification-of-medical-software); EC document: [health.ec.europa.eu](https://health.ec.europa.eu/document/download/b45335c5-1679-4c71-a91c-fc7a4d37f12b_en)
- Software is not MDSW if its action on data is limited to storage, archival, communication or simple search. MDSW requires an action for the benefit of individual patients beyond those — [arXiv analysis of MDSW intent](https://arxiv.org/pdf/2202.12049); [Swissmedic info sheet](https://gnius.esante.gouv.fr/sites/default/files/2024-03/Download%20the%20information%20sheet%20Swissmedic%20on%20Medical%20device%20software.pdf); [Penningtons Manches](https://www.penningtonslaw.com/news-publications/latest-news/2020/new-guidance-on-the-classification-of-software-as-medical-devices)
- Software that supports individual clinical decisions (diagnosis, therapy, monitoring) may qualify as MDSW, and intended purpose must be documented and consistent across labelling — [GMP Insiders summary](https://gmpinsiders.com/mdcg-2019-11-rev1-mdr-ivdr/)
- Spain: Spanish professional literature applies the EC/MEDDEV qualification criteria to health apps. Andalusia's quality agency runs a voluntary app quality seal (31 recommendations). This is not a device authorisation — [SEFH presentation](https://61congreso.sefh.es/ponencias/Salud_en_tu_movil-Regulacion_y_criterios_de_calidad_def.pdf)
- US: 21 CFR 862.1350 covers CGM secondary displays (product code PJT): Class II, special controls, exempt from 510(k). Special controls require protection against unauthorised access or modification of data, and labelling must warn: "Dosing decisions should not be made based on this device." — [Cornell LII 21 CFR 862.1350](https://www.law.cornell.edu/cfr/text/21/862.1350); [FDA classification PJT](https://www.accessdata.fda.gov/scripts/cdrh/cfdocs/cfpcd/classification.cfm?ID=PJT); [BeuDamed PJT](https://beudamed.com/fda_classifications/PJT)
- History: Dexcom Share secondary displays went through de novo (DEN140038, Jan 2015), then the type was made 510(k)-exempt. In parallel, the FDA moved MDDS (software that only transfers, stores, converts or displays device data) to enforcement discretion — [regdatalab DEN140038](https://www.regdatalab.com/510k/DEN140038); [MobiHealthNews](https://blue-harvest.mobihealthnews.com/news/fda-approves-dexcoms-cgm-accessory-app-days-after-relevant-draft-guidance); [charities.org](https://charities.org/news/regulation-and-cyber-security-our-diabetes-devices)

### Inferences
- EU qualification hinges on intended purpose. Glycosport should state it in store listings, the app and the website: "personal, informative display of data already available in the official app, not for monitoring or treatment decisions, no alarms". It should avoid features that "act on" the data: hypo/hyper alarms, predictions, insulin or carb suggestions, and possibly colour-coded "action" prompts. Trend arrows and a history graph copied from the source are closer to "communication/display", but this is a grey zone.
- Medtronic's watch and app features are CE-marked parts of its system. A third-party replica of those displays could be argued to be an accessory or a display of a device. The risk is higher if marketed for diabetes management, lower if marketed as a personal sports dashboard.
- Under the FDA, a CGM secondary display is a device even if 510(k)-exempt (registration, listing, QMS and labelling obligations apply). Whether FDA would exercise discretion over a free personal app is uncertain. For an EU-only launch this matters less, but US App Store storefronts are worth considering.
- Because this is a grey zone, a short opinion from an EU MDR regulatory consultant, or a query to AEMPS (Área de Productos Sanitarios), before commercial launch would be the prudent step.

### Gaps
- Could not extract the full MDCG 2019-11 Rev.1 text (the PDF did not parse), so its specific examples (for example any glucose or remote-monitoring example, and the Rule 11 wording) are not quoted here. Rule 11 says software providing information used for diagnostic or therapeutic decisions is Class IIa, rising to IIb or III by severity, and software for monitoring physiological processes is IIa. That comes from general knowledge, not verified against the source in this session.
- No AEMPS publication specifically on CGM secondary displays or follower apps was found.
- Current FDA MDDS / Device Software Functions guidance (2022 update) was not fetched directly.

## 5. Terms-of-service and technical risk of unofficial follower APIs; GDPR

### Takeaway
Manufacturers break unofficial clients mainly through technical changes, not legal action. Abbott's October 2025 LibreLinkUp change (new mandatory headers, minimum version) broke xDrip, Nightscout-Connect and others with HTTP 403. Dexcom pushed commercial third parties such as Sugarmate onto its official Partner API. No lawsuit or account ban against end users of follower apps was found. For Medtronic CareLink, open-source followers exist and Medtronic fixed CareLink security CVEs in Dec 2025, but no deliberate block was found. Keeping data on-device minimises GDPR exposure, but health data stays special-category data.

### Cited Findings
- LibreLinkUp, Oct 2025: Abbott added a mandatory `Account-Id` header (SHA-256 of the user id), required client version 4.16.0+, and changed the product id. Clients without these got 403 at authorisation — [nightscout-connect PR #53](https://github.com/nightscout/nightscout-connect/pull/53); [PR #73](https://github.com/nightscout/nightscout-connect/pull/73)
- xDrip's LibreLinkUp web follower saw rising 403 reports. Earlier, Libre 3 follower 403 issues also occurred — [xDrip discussion #3808](https://github.com/NightscoutFoundation/xDrip/discussions/3808); [#2893](https://github.com/NightscoutFoundation/xDrip/discussions/2893)
- nightscout-librelink-up exposes a `LINK_UP_VERSION` env var because Abbott enforces app versions — [timoschlueter/nightscout-librelink-up](https://github.com/timoschlueter/nightscout-librelink-up)
- Dexcom: Sugarmate lost connectivity after a Dexcom server change (outside the US from October, then US in November; year not stated in snippet, likely 2021). Sugarmate then joined the Dexcom Partner API. Sugarmate had been acquired by Tandem — [Home Assistant community](https://community.home-assistant.io/t/help-with-dexcom-integration/364836); [Diabetes Connections podcast](https://diabetesconnections.libsyn.com/in-the-news-sugarmate-update-new-bg-meter-approved-t1d-scholarships-and-more) (secondary, dates uncertain)
- CareLink: xDrip4iOS has a CareLink follower that signs in through Medtronic's login page, keeps the session alive, and warns that Medtronic may require re-login — [xDrip4iOS docs](https://xdrip4ios.readthedocs.io/en/latest/connect/careLink/). Open-source clients include carelink-python-client and xDripCareLinkFollower — [recessim wiki](https://wiki.recessim.com/view/Special:MobileDiff/2486)
- CareLink Network CVEs: CVE-2025-12994 (account enumeration via a security-questions endpoint) and CVE-2025-12996 (plaintext passwords in internal logs), affecting versions before 4 Dec 2025 — [INCIBE](https://www.incibe.es/en/incibe-cert/early-warning/vulnerabilities/cve-2025-12994); [MITRE CVE-2025-12996](https://cveawg.mitre.org/api/cve/CVE-2025-12996)
- GDPR: health data is a special category (Art. 9). The GDPR does not apply to processing "by a natural person in the course of a purely personal or household activity" (Art. 2(2)(c)) — [Regulation (EU) 2016/679](https://eur-lex.europa.eu/eli/reg/2016/679/oj)

### Inferences
- The most likely failure mode for Glycosport is a sudden CareLink API or auth change, similar to Abbott's Oct 2025 header change. Design for graceful failure: a clear "data source unavailable" state on the watch, never stale values shown as current, and a quickly updatable client.
- Post-CVE hardening by Medtronic (for example rate limits or bot detection on login/security endpoints) could plausibly affect unofficial clients. This is speculation; no evidence was found.
- ToS: using credentials with an unofficial client probably breaches the manufacturer's terms of use (not verified against CareLink's ToS text). The practical risk falls mainly on the user's account and on store reviewers. Distributing commercially (charging, as Sugar Sense does) raises the profile.
- GDPR: if Glycosport as developer never receives the data (credentials and glucose stay on the phone and watch, no backend, no analytics containing health data), the developer is probably not a controller of that health data. The user's own use falls under the household exemption. Crash reporting or analytics SDKs that capture glucose or credentials would change this. Store privacy labels (Apple nutrition label, Play Data safety) must still be accurate.
- The Android MiniMed Mobile notification-reading path avoids network ToS issues but depends on notification format and on Play's policies for the NotificationListenerService permission. Play's handling of that permission was not researched here.

### Gaps
- No primary Dexcom announcement on Share API restrictions was found. Sugarmate timeline dates are uncertain.
- The CareLink terms of use were not fetched. Whether they explicitly prohibit third-party clients is unverified.
- No documented account suspensions of follower-app users by Abbott, Dexcom or Medtronic were found.
- Google Play's policy on NotificationListenerService for health-data scraping was not researched.
