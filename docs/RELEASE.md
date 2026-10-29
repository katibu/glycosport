# Publicació: proves privades

Objectiu actual: **TestFlight intern** a l'iPhone i **prova interna** a Google Play. Cap de les dues passa per revisió pública.

| | iPhone | Android |
|---|---|---|
| Identificador | `com.katibu.glycosport` | `com.katibu.glycosport` |
| Versió | `MARKETING_VERSION` / `CURRENT_PROJECT_VERSION` a `ios/project.yml` | `versionName` / `versionCode` a `android/app/build.gradle.kts` |
| Icona | `ios/App/Glycosport/Assets.xcassets` | `android/app/src/main/res/mipmap-*` |
| Icona de botiga | `store/app-store-icon-1024.png` | `store/play-icon-512.png` |
| Captures de botiga | `store/listing/iphone/{ca,es,en}-{1..5}-*.png` (6,5", 1284×2778), generades amb `store/tools/ios-screenshots/make.sh` (simulador iPhone 17 Pro Max, dades de demostració) | `store/listing/{ca,es,en}-{1..5}-*.png`, generades amb `store/tools/play-screenshots/make.sh` (emulador `glycosport`, dades de demostració) |
| Privacitat | `ios/App/Glycosport/PrivacyInfo.xcprivacy` | formulari «Seguretat de les dades» |

Cada pujada nova necessita un número de build més alt (`CURRENT_PROJECT_VERSION` a l'iPhone, `versionCode` a Android).

## iPhone · TestFlight intern

1. **App Store Connect → Apps → + → Nova app**
   - Plataforma: iOS · Nom: Glycosport · Idioma principal: català
   - Bundle ID: `com.katibu.glycosport` (ja registrat) · SKU: `glycosport-ios`
2. **Arxiu i pujada** (des de `ios/`):
   ```bash
   xcodegen generate
   xcodebuild archive -project Glycosport.xcodeproj -scheme Glycosport -configuration Release -destination "generic/platform=iOS" -archivePath build/Glycosport.xcarchive -allowProvisioningUpdates
   xcodebuild -exportArchive -archivePath build/Glycosport.xcarchive -exportOptionsPlist ExportOptions.plist -exportPath build/export -allowProvisioningUpdates
   ```
   El xifratge ja consta com a exempt (`ITSAppUsesNonExemptEncryption = NO`), així que TestFlight no demana documents.
3. **TestFlight → Proves internes**: crea un grup, afegeix-t'hi i instal·la l'app des de l'app TestFlight de l'iPhone. Cada build dura 90 dies.

L'app nova no comparteix dades amb la versió instal·lada des d'Xcode, perquè l'identificador ha canviat. Cal tornar a entrar a CareLink Connect i tornar a triar el rellotge.

## Android · Prova interna de Google Play

1. **Clau de pujada** (una sola vegada, fora del repositori):
   ```bash
   mkdir -p ~/.glycosport-keys && keytool -genkeypair -v -keystore ~/.glycosport-keys/glycosport-upload.jks -alias upload -keyalg RSA -keysize 4096 -validity 10000
   ```
   Desa la contrasenya en un gestor de contrasenyes. Copia `android/keystore.properties.example` a `android/keystore.properties` i posa-hi la contrasenya. El fitxer no entra a git.
2. **Paquet** (des de `android/`): `./gradlew bundleRelease` genera `app/build/outputs/bundle/release/app-release.aab`.
3. **Play Console → Crea una app**: nom Glycosport · idioma català · app · gratuïta.
4. **Contingut de l'app** (Play el demana abans de publicar a cap canal):
   - Política de privacitat: https://glycosport.yogaiabcn.org/privacy-policy.html
   - Accés a l'app: cal tenir MiniMed Mobile o un compte de LibreLinkUp o de Dexcom Share amb un sensor que pugi lectures; sense cap d'aquestes fonts, Glycosport no mostra glucosa
   - Anuncis: no · Públic objectiu: 18+ · Classificació de contingut: qüestionari
   - Seguretat de les dades. Amb MiniMed Mobile no surt res del telèfon, però si l'usuari tria LibreLinkUp (Abbott) o Dexcom Share (Dexcom), l'app envia el seu compte i en rep la glucosa. Per això:
     - Es recullen dades: **sí**. Tipus: *Informació personal → Adreça electrònica / ID d'usuari* (l'usuari de LibreLinkUp o Dexcom Share; la contrasenya s'envia amb ell) i *Salut i forma física → Informació de salut* (la glucosa que torna Abbott o Dexcom).
     - Per a cadascun: recollida **opcional** (només si tries aquesta font), **no tractada de manera efímera**, finalitat **funcionalitat de l'app**.
     - Es comparteixen dades: **no**. L'enviament a Abbott o a Dexcom el fa l'usuari en triar la font i escriure-hi el seu compte, i Play no el compta com a compartir.
     - Xifrades en trànsit: **sí** (HTTPS). Al telèfon, el compte es desa xifrat amb una clau de l'Android Keystore.
     - Esborrat: **sí**. Desconnectar la font a Ajustos o desinstal·lar l'app esborra el compte i les lectures; el desenvolupador no en té cap còpia.
   - Apps de salut: gestió de malalties/diabetis, informativa, no és un dispositiu mèdic
5. **Proves → Prova interna → Crea una versió**: puja l'`.aab` i accepta la signatura d'apps de Google Play. Afegeix el teu correu a la llista de persones que fan proves i obre l'enllaç d'inscripció des del telèfon.

## iPhone · Privacitat a App Store Connect

- Pràctiques de privacitat: **No es recullen dades.** Apple considera recollida una dada que surt del telèfon i que el desenvolupador o els seus socis poden veure. La glucosa i el compte de CareLink, LibreLinkUp o Dexcom Share només van al compte del mateix usuari a Medtronic, Abbott o Dexcom, que no són socis de Glycosport, i el desenvolupador no en rep res.
- Fitxa i notes per a la revisió: `store/listing/app-store.md`.

**Per publicar a producció més endavant:** un compte personal creat després del 13/11/2023 necessita abans una **prova tancada amb almenys 12 persones durant 14 dies seguits**.

## Abans d'una publicació pública

- [x] Web i política de privacitat a https://glycosport.yogaiabcn.org (privacy-policy.html), amb el correu de contacte.
- Revisar l'ús dels noms MiniMed, CareLink i Medtronic a la fitxa: són marques de Medtronic, i Glycosport fa servir CareLink de manera no oficial. El mateix per a FreeStyle Libre i LibreLinkUp (Abbott) i Dexcom Share (Dexcom), que també es fan servir de manera no oficial.
- [x] Fitxes en català, castellà i anglès: `store/listing/google-play.md`, `store/listing/app-store.md` i l'apartat 5 de `CONNECT-IQ-STORE.md`. LibreLinkUp i Dexcom Share hi consten com a beta fins que es provin amb comptes reals.
- Captures de pantalla de l'iPhone per a l'App Store.
