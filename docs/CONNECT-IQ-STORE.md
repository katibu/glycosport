# Publicar el Glance i el Data Field a la botiga Connect IQ

Glycosport té dues apps de rellotge, que es publiquen per separat a la botiga Connect IQ de Garmin:

| | Data Field | Glance |
|---|---|---|
| Projecte | `garmin/` | `garmin-glance/` |
| Tipus (manifest) | `datafield` | `watch-app` amb glance |
| Nom al rellotge | Glycosport Data Field | Glycosport |
| Identificador (UUID) | `3e74eb5a-e908-43ac-a501-6ffbe9d2eeb1` | `db5bfba7-6181-4712-8390-173d06dc5aec` |
| API mínima | 3.2.0 | 4.0.0 |
| Permisos | Communications, UserProfile, Positioning | Communications, Background |
| Idiomes | català, anglès, castellà | català, anglès, castellà |
| Rellotges | 29 models (apartat 7) | 29 models (apartat 7) |
| Paquet | `garmin/bin/GlycosportDataField.iq` | `garmin-glance/bin/GlycosportGlance.iq` |
| Botiga | [Glycosport Data Field](https://apps.garmin.com/apps/1002fcd5-1165-4dee-a6b4-d09109d43e53) | [Glycosport](https://apps.garmin.com/apps/add1f749-4db7-46ca-8d2a-78a7886d686a) |

**No canviïs mai els UUID.** L'app de l'iPhone i la d'Android els tenen escrits al codi per parlar amb el rellotge. Una app amb un altre UUID no rebria cap lectura.

## 1. Abans de començar

1. **Compte de desenvolupador de Garmin:** entra a [developer.garmin.com](https://developer.garmin.com/connect-iq/) amb el teu compte Garmin i accepta l'acord de desenvolupador de Connect IQ.
2. **Clau de signatura:** tots dos paquets se signen amb `~/Library/Application Support/Garmin/ConnectIQ/Keys/developer_key.der`. És la mateixa clau per a totes les versions futures. **Fes-ne una còpia de seguretat.** Si la perds, no podràs publicar actualitzacions d'aquestes apps.
3. **Política de privacitat:** https://glycosport.yogaiabcn.org/privacy-policy.html (és `web/privacy-policy.html`, ja publicada).

## 2. Generar els paquets `.iq`

El `.iq` és el fitxer que es puja a la botiga. Conté la build de cada rellotge declarat al manifest, en mode release. Des de l'arrel del projecte:

```bash
SDK="$(ls -d "$HOME/Library/Application Support/Garmin/ConnectIQ/Sdks/"* | tail -1)/bin"; KEY="$HOME/Library/Application Support/Garmin/ConnectIQ/Keys/developer_key.der"; export JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home; (cd garmin && "$SDK/monkeyc" -e -r -f monkey.jungle -o bin/GlycosportDataField.iq -y "$KEY") && (cd garmin-glance && "$SDK/monkeyc" -e -r -f monkey.jungle -o bin/GlycosportGlance.iq -y "$KEY")
```

`-e` empaqueta per a la botiga, `-r` treu la informació de depuració i `-y` signa amb la teva clau. Els paquets de la versió 0.1.0 ja estan generats (29/09/2026).

## 3. Pujar cada app

A la botiga Connect IQ, entra a l'àrea de desenvolupador i fes **Upload an App** per a cadascuna:

1. **Puja el `.iq`.** La botiga el valida i hi llegeix el tipus d'app, els rellotges, els permisos i els idiomes.
2. **Versió:** `0.1.0` per a la primera. A cada actualització, puja-la (0.1.1, 0.2.0…).
3. **Fitxa:** nom, descripció i novetats en cada idioma (apartat 5), categoria i, per al Data Field, els tipus d'activitat.
4. **Icones:** puja les dues de `store/connect-iq/`. Totes dues són de 500×500 i sRGB, amb el símbol blanc sobre fons argila. Garmin no accepta icones amb fons negre ni transparent.
   - `icon-500-color.png`: argila `#C27A56`, per als rellotges AMOLED (Epix, Venu, Forerunner 965…).
   - `icon-500-lowcolor.png`: `#AA5555`, el to de la paleta de 64 colors més proper, per als rellotges MIP (Enduro, Fenix, Instinct…).
   - **Cover image, de 500×500 i com a màxim 300 kB:** `cover-500.png`, el logo sencer en blanc sobre argila. Serveix per a totes dues apps.
5. **Imatge destacada (hero), de 1440×720:** `hero-datafield-1440x720.jpg` per al Data Field i `hero-glance-1440x720.jpg` per al Glance. Només porten el logo i captures del rellotge, sense text, així que serveixen per als tres idiomes.
6. **Captures de pantalla:** vegeu l'apartat 6.
7. **Política de privacitat i contacte:** https://glycosport.yogaiabcn.org/privacy-policy.html i `glycosport@yogaiabcn.org`.
8. **Preu:** gratuïta.
9. **Envia-la a revisió.** Garmin revisa cada app i envia un correu quan l'aprova o la rebutja. Sol trigar pocs dies.

## 4. Categoria i tipus d'activitat

- **Data Field:** marca tots els tipus d'activitat on té sentit, perquè els usuaris el trobin des de la configuració de cada activitat: córrer, córrer per muntanya, córrer en cinta, ciclisme, ciclisme de muntanya, gravel, senderisme, caminar, alpinisme, esquí de muntanya, rem i entrenament de força. No hi posis natació: a l'aigua el rellotge perd la connexió amb el telèfon.
- **Glance:** categoria **Salut i forma física** (Health & Fitness).

## 5. Textos de les fitxes

Tots dos textos deixen clar que:
- calen el telèfon i l'app Glycosport;
- no és un dispositiu mèdic;
- les marques són dels seus titulars.

### Data Field

**Català**

> **Nom:** Glycosport Data Field
>
> **Descripció:**
> La glucosa del sensor a la pantalla d'entrenament, sense deixar l'activitat.
>
> Glycosport Data Field mostra la glucosa, la tendència i quants minuts fa de la lectura mentre corres, pedales o fas muntanya. Si la lectura és antiga, ho indica clarament perquè no la confonguis amb l'actual.
>
> • Anota hidrats de carboni i insulina des del rellotge amb dos tocs, amb quantitats ràpides que tries a la configuració.
> • Mostra l'objectiu temporal de la bomba quan és actiu. És un paràmetre de MiniMed Mobile, i per tant només surt amb Medtronic.
> • Envia al telèfon la freqüència cardíaca, el desnivell, la velocitat i la posició de l'activitat, perquè l'app Glycosport en guardi la sessió amb la glucosa.
>
> Necessita l'app Glycosport al telèfon i l'app Garmin Connect.
> iPhone: https://apps.apple.com/app/id6817328267
> Android: https://play.google.com/store/apps/details?id=com.katibu.glycosport
>
> Les lectures arriben de Medtronic (provat amb la MiniMed 780G): a l'iPhone, del teu compte de CareLink; a Android, de la notificació de MiniMed Mobile al mateix telèfon. En beta, també de FreeStyle Libre (LibreLinkUp) i de Dexcom (Dexcom Share), a l'iPhone i a Android.
>
> Informatiu i només de lectura. No és un dispositiu mèdic, no controla la bomba i no substitueix les seves alarmes. No l'utilitzis per prendre decisions de tractament ni de dosis d'insulina.
>
> Glycosport no està afiliat a Medtronic, Abbott, Dexcom ni Garmin. MiniMed i CareLink són marques de Medtronic; FreeStyle Libre i LibreLinkUp, d'Abbott; Dexcom i Dexcom Share, de Dexcom, Inc.
>
> **Novetats (0.1.0):** Primera versió.

**Castellano**

> **Nombre:** Glycosport Data Field
>
> **Descripción:**
> La glucosa del sensor en la pantalla de entrenamiento, sin salir de la actividad.
>
> Glycosport Data Field muestra la glucosa, la tendencia y cuántos minutos hace de la lectura mientras corres, pedaleas o haces montaña. Si la lectura es antigua, lo indica claramente para que no la confundas con la actual.
>
> • Anota hidratos de carbono e insulina desde el reloj con dos toques, con cantidades rápidas que eliges en la configuración.
> • Muestra el objetivo temporal de la bomba cuando está activo. Es un parámetro de MiniMed Mobile, por lo que solo aparece con Medtronic.
> • Envía al teléfono la frecuencia cardíaca, el desnivel, la velocidad y la posición de la actividad, para que la app Glycosport guarde la sesión con la glucosa.
>
> Necesita la app Glycosport en el teléfono y la app Garmin Connect.
> iPhone: https://apps.apple.com/app/id6817328267
> Android: https://play.google.com/store/apps/details?id=com.katibu.glycosport
>
> Las lecturas llegan de Medtronic (probado con la MiniMed 780G): en iPhone, de tu cuenta de CareLink; en Android, de la notificación de MiniMed Mobile en el mismo teléfono. En beta, también de FreeStyle Libre (LibreLinkUp) y de Dexcom (Dexcom Share), en iPhone y en Android.
>
> Informativo y solo de lectura. No es un dispositivo médico, no controla la bomba y no sustituye sus alarmas. No lo utilices para tomar decisiones de tratamiento ni de dosis de insulina.
>
> Glycosport no está afiliado a Medtronic, Abbott, Dexcom ni Garmin. MiniMed y CareLink son marcas de Medtronic; FreeStyle Libre y LibreLinkUp, de Abbott; Dexcom y Dexcom Share, de Dexcom, Inc.
>
> **Novedades (0.1.0):** Primera versión.

**English**

> **Name:** Glycosport Data Field
>
> **Description:**
> Your sensor glucose on the training screen, without leaving your activity.
>
> Glycosport Data Field shows glucose, trend and how many minutes old the reading is while you run, ride or hike. When a reading is old it says so clearly, so it is never mistaken for the current one.
>
> • Log carbohydrates and insulin from the watch with two taps, using quick amounts you choose in the settings.
> • Shows the pump's temporary target when it is active. It is a MiniMed Mobile setting, so it appears with Medtronic only.
> • Sends heart rate, climb, speed and position to the phone, so the Glycosport app saves the session together with glucose.
>
> Requires the Glycosport app on your phone and the Garmin Connect app.
> iPhone: https://apps.apple.com/app/id6817328267
> Android: https://play.google.com/store/apps/details?id=com.katibu.glycosport
>
> Readings come from Medtronic (tested with the MiniMed 780G): on iPhone, from your CareLink account; on Android, from the MiniMed Mobile notification on the same phone. In beta, also from FreeStyle Libre (LibreLinkUp) and Dexcom (Dexcom Share), on iPhone and Android.
>
> Informational and read-only. Not a medical device; it does not control the pump or replace its alarms. Do not use it to make treatment or insulin-dosing decisions.
>
> Glycosport is not affiliated with Medtronic, Abbott, Dexcom or Garmin. MiniMed and CareLink are trademarks of Medtronic; FreeStyle Libre and LibreLinkUp are trademarks of Abbott; Dexcom and Dexcom Share are trademarks of Dexcom, Inc.
>
> **What's new (0.1.0):** First release.

### Glance

**Català**

> **Nom:** Glycosport
>
> **Descripció:**
> La glucosa del sensor d'un cop d'ull, des de la llista de glances del rellotge.
>
> El glance de Glycosport mostra la glucosa, la tendència i quants minuts fa de la lectura. Cada vegada que l'obres, demana una lectura nova al telèfon. Si ho actives a l'app, s'actualitza sol cada 5, 10, 15 o 30 minuts.
>
> En obrir-lo, té quatre pàgines:
> • Glucosa, amb la gràfica de les últimes hores
> • Mètriques: mitjana, temps en rang, per sobre i per sota
> • Bomba: insulina activa, objectiu temporal, reservori i bateria
> • Sensor: estat, calibració, connexió i canvi
>
> Les pàgines de mètriques, bomba i sensor fan servir dades de CareLink, i per tant només s'omplen amb l'iPhone i CareLink. Amb MiniMed Mobile, LibreLinkUp o Dexcom Share es mostren la glucosa i la tendència.
>
> Necessita l'app Glycosport al telèfon i l'app Garmin Connect.
> iPhone: https://apps.apple.com/app/id6817328267
> Android: https://play.google.com/store/apps/details?id=com.katibu.glycosport
>
> Les lectures arriben de Medtronic (provat amb la MiniMed 780G): a l'iPhone, del teu compte de CareLink; a Android, de la notificació de MiniMed Mobile al mateix telèfon. En beta, també de FreeStyle Libre (LibreLinkUp) i de Dexcom (Dexcom Share), a l'iPhone i a Android.
>
> Informatiu i només de lectura. No és un dispositiu mèdic, no controla la bomba i no substitueix les seves alarmes. No l'utilitzis per prendre decisions de tractament ni de dosis d'insulina.
>
> Glycosport no està afiliat a Medtronic, Abbott, Dexcom ni Garmin. MiniMed i CareLink són marques de Medtronic; FreeStyle Libre i LibreLinkUp, d'Abbott; Dexcom i Dexcom Share, de Dexcom, Inc.
>
> **Novetats (0.1.0):** Primera versió.

**Castellano**

> **Nombre:** Glycosport
>
> **Descripción:**
> La glucosa del sensor de un vistazo, desde la lista de glances del reloj.
>
> El glance de Glycosport muestra la glucosa, la tendencia y cuántos minutos hace de la lectura. Cada vez que lo abres, pide una lectura nueva al teléfono. Si lo activas en la app, se actualiza solo cada 5, 10, 15 o 30 minutos.
>
> Al abrirlo tiene cuatro páginas:
> • Glucosa, con la gráfica de las últimas horas
> • Métricas: media, tiempo en rango, por encima y por debajo
> • Bomba: insulina activa, objetivo temporal, reservorio y batería
> • Sensor: estado, calibración, conexión y cambio
>
> Las páginas de métricas, bomba y sensor usan datos de CareLink, por lo que solo se rellenan con iPhone y CareLink. Con MiniMed Mobile, LibreLinkUp o Dexcom Share se muestran la glucosa y la tendencia.
>
> Necesita la app Glycosport en el teléfono y la app Garmin Connect.
> iPhone: https://apps.apple.com/app/id6817328267
> Android: https://play.google.com/store/apps/details?id=com.katibu.glycosport
>
> Las lecturas llegan de Medtronic (probado con la MiniMed 780G): en iPhone, de tu cuenta de CareLink; en Android, de la notificación de MiniMed Mobile en el mismo teléfono. En beta, también de FreeStyle Libre (LibreLinkUp) y de Dexcom (Dexcom Share), en iPhone y en Android.
>
> Informativo y solo de lectura. No es un dispositivo médico, no controla la bomba y no sustituye sus alarmas. No lo utilices para tomar decisiones de tratamiento ni de dosis de insulina.
>
> Glycosport no está afiliado a Medtronic, Abbott, Dexcom ni Garmin. MiniMed y CareLink son marcas de Medtronic; FreeStyle Libre y LibreLinkUp, de Abbott; Dexcom y Dexcom Share, de Dexcom, Inc.
>
> **Novedades (0.1.0):** Primera versión.

**English**

> **Name:** Glycosport
>
> **Description:**
> Your sensor glucose at a glance, from the watch's glance list.
>
> The Glycosport glance shows glucose, trend and how many minutes old the reading is. Every time you open it, it asks the phone for a fresh reading; turn on automatic updates in the app to refresh it every 5, 10, 15 or 30 minutes.
>
> Open it for four pages:
> • Glucose, with a chart of the last hours
> • Metrics: average, time in range, above and below
> • Pump: active insulin, temporary target, reservoir and battery
> • Sensor: state, calibration, connection and change
>
> The metrics, pump and sensor pages use CareLink data, so they are filled only on iPhone with CareLink. With MiniMed Mobile, LibreLinkUp or Dexcom Share they show glucose and trend.
>
> Requires the Glycosport app on your phone and the Garmin Connect app.
> iPhone: https://apps.apple.com/app/id6817328267
> Android: https://play.google.com/store/apps/details?id=com.katibu.glycosport
>
> Readings come from Medtronic (tested with the MiniMed 780G): on iPhone, from your CareLink account; on Android, from the MiniMed Mobile notification on the same phone. In beta, also from FreeStyle Libre (LibreLinkUp) and Dexcom (Dexcom Share), on iPhone and Android.
>
> Informational and read-only. Not a medical device; it does not control the pump or replace its alarms. Do not use it to make treatment or insulin-dosing decisions.
>
> Glycosport is not affiliated with Medtronic, Abbott, Dexcom or Garmin. MiniMed and CareLink are trademarks of Medtronic; FreeStyle Libre and LibreLinkUp are trademarks of Abbott; Dexcom and Dexcom Share are trademarks of Dexcom, Inc.
>
> **What's new (0.1.0):** First release.

### Permisos

La botiga mostra els permisos a la fitxa. Si Garmin demana justificar-los, aquest és el motiu de cadascun:

| Permís | App | Per a què |
|---|---|---|
| Communications | totes dues | Rebre les lectures del telèfon i enviar-hi l'activitat i les anotacions de CH i insulina. |
| UserProfile | Data Field | Saber l'esport de l'activitat i les zones de freqüència cardíaca de l'usuari. |
| Positioning | Data Field | Guardar la posició de cada mostra de la sessió al telèfon (mai s'envia enlloc més). |
| Background | Glance | Actualitzar el glance cada 5–30 minuts sense obrir-lo, només si l'usuari ho activa. |

## 6. Captures de pantalla

Les builds de **depuració** porten una lectura d'exemple (`garmin-shared/SampleReading.mc`): 128 mg/dL baixant, amb historial, mètriques, bomba i sensor. La lectura només es crea si el rellotge encara no en té cap. Les builds de publicació (`-r`) no la contenen.

Per fer les captures d'un rellotge (per exemple, `fr965`):

```bash
SDK="$(ls -d "$HOME/Library/Application Support/Garmin/ConnectIQ/Sdks/"* | tail -1)/bin"; KEY="$HOME/Library/Application Support/Garmin/ConnectIQ/Keys/developer_key.der"; export JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home; "$SDK/connectiq" & sleep 5; cd garmin-glance && "$SDK/monkeyc" -d fr965 -f monkey.jungle -o bin/sim.prg -y "$KEY" && "$SDK/monkeydo" bin/sim.prg fr965
```

Per al Data Field, fes el mateix des de `garmin/`. Al simulador, inicia una activitat (menú **Simulation**) perquè el camp es mostri a la pantalla de dades. Desa cada captura des del menú del simulador.

Si el simulador mostra «There is no data connection… connect an Android device to ADB», tanca l'avís. Surt perquè l'app demana una lectura al telèfon, i el simulador només pot fer de telèfon amb un mòbil Android connectat per cable. Per a les captures no cal: la lectura d'exemple ja hi és.

Captures a fer:
- **Data Field:** la lectura d'exemple i la pantalla d'anotar CH. Per a aquesta última, toca el camp amb el ratolí. Si el simulador no respon al toc, inicia abans una activitat des del menú **Simulation**.
- **Glance:** les pàgines de glucosa, mètriques, bomba i sensor (toca per passar de pàgina).

Captures actuals del Data Field (`store/connect-iq/screenshots/`): Enduro 3 i fēnix 8, amb una lectura recent i una de fa 20 minuts, i Edge 840. Per a la lectura antiga, fes una còpia de `garmin/` i `garmin-shared/` i canvia el `ts` de `SampleReading.mc` a `now - 1200`. L'hero del Data Field porta la captura del fēnix 8. Cada captura va dins de la imatge de l'aparell del simulador (`Devices/<model>/<model>.png`), a la posició de pantalla que dona el seu `simulator.json`.

Fes-les com a mínim en un rellotge de pantalla MIP (Enduro 3 o Fenix 7) i en un d'AMOLED (Forerunner 965 o Venu 3). Aprofita-ho per comprovar que tot cap bé a la pantalla gran. Les pàgines del Glance s'escalen des del disseny de l'Enduro 3, i no s'han revisat visualment en pantalles de 390 a 454 px.

## 7. Rellotges

Les dues apps declaren 36 rellotges rodons, tots amb l'API necessària:

- **Enduro:** Enduro 3
- **Fenix:** Fenix 7, 7 Pro, 7S, 7S Pro, 7X, 7X Pro, Fenix 8 (43 i 47 mm), Fenix 8 Pro 47 mm, Fenix 8 Solar (47 i 51 mm), Fenix 9 (43 i 47 mm), Fenix 9 Pro (43, 47 i 51 mm), Fenix 9 Pro Solar (47 i 51 mm), Fenix E
- **Epix:** Epix Pro (42, 47 i 51 mm)
- **Forerunner:** 255, 255 Music, 255S, 255S Music, 265, 265S, 955, 965, 970
- **Instinct:** Instinct 3 AMOLED (45 i 50 mm)
- **Venu:** Venu 3 i 3S

El Data Field també funciona en 14 Edge: 530, 540, 550, 830, 840, 850, 1030, 1030 Bontrager, 1030 Plus, 1040, 1050, 1060, Explore 2 i MTB. El Glance no, perquè els Edge no tenen glances. Els Edge 530, 540 i 550 no tenen pantalla tàctil: hi surt la glucosa, però no s'hi poden anotar CH ni insulina.

L'Instinct 3 Solar queda fora: té una pantalla de 176 px amb una finestreta secundària, i caldria un disseny propi.

## 8. Versió beta

La botiga permet pujar una **app beta** que només pots instal·lar tu, per provar-la en producció abans de publicar-la. La beta, però, ha de tenir **un altre UUID** al manifest. Com que les apps del telèfon només reconeixen els UUID actuals, una beta no rebria cap lectura, tret que les apps del telèfon també n'acceptessin els UUID. Per a aquesta primera versió, és més senzill publicar directament: la revisió de Garmin ja fa de filtre.

## 9. Després de l'aprovació

- Afegeix a la fitxa de Google Play, i a la d'App Store quan la facis, que el Glance i el Data Field es troben a la botiga Connect IQ.
- Per a cada actualització: genera els `.iq`, puja'ls com a versió nova de la mateixa app a la botiga i escriu-ne les novetats.

## Fonts

- [Publishing to the Connect IQ Store](https://developer.garmin.com/connect-iq/core-topics/publishing-to-the-store/)
- [Submit an App](https://developer.garmin.com/connect-iq/submit-an-app/)
- [Get your app ready for the updated Connect IQ On-Device Store](https://forums.garmin.com/developer/connect-iq/b/news-announcements/posts/get-your-app-ready-for-the-updated-connect-iq-on-device-store): dues icones (64 colors i color complet) i tipus d'activitat per als Data Fields
- [Connect IQ Brand Guidelines](https://developer.garmin.com/brand-guidelines/connect-iq/)
