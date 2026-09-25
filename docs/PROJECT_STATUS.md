# Glycosport — estat funcional i arquitectura

Actualitzat: 3 de setembre de 2026.

## Propòsit

Glycosport és una aplicació informativa i de només lectura que relaciona glucosa,
teràpia i activitat esportiva. El desenvolupament actual se centra en iPhone i
Garmin Enduro 3, però el domini està pensat per incorporar Android, Suunto,
COROS i altres ecosistemes sense lligar l'anàlisi a un únic fabricant.

Glycosport no controla la bomba, no administra insulina, no calcula dosis i no
substitueix les aplicacions, alarmes ni dispositius mèdics oficials.

## Components actuals

### Aplicació iPhone

- Inici de sessió de pacient al web oficial de CareLink.
- Credencials opcionals protegides al Keychain i reutilitzades amb consentiment.
- Persistència i renovació separades de la capa que interpreta les lectures.
- Lectura de glucosa, tendència, antiguitat, insulina activa, objectiu temporal,
  dades de bomba, sensor i temps en rang.
- Historial CareLink de fins a 30 dies i parser compatible amb `sg.sgVal` i amb
  el format antic `target`.
- Gràfica de glucosa de 24 hores amb franja 70–180 mg/dL.
- Recepció de telemetria d'activitats Garmin.
- Agrupació i deduplicació de sessions, inclosos inicis provisionals i mostres
  finals incompletes.
- Classificació orientativa: aeròbica, anaeròbica, resistència o prolongada.
- Gràfiques de glucosa, intensitat, desnivell i pols, amb una hora posterior a
  l'exercici.
- Paleta de gràfics única i d’alt contrast, adaptada als modes clar i fosc;
  gruixos i patrons de traç permeten distingir les sèries sense dependre només
  del color.
- Recuperació posterior de glucosa de CareLink i arxiu independent per sessió.
- Nom personalitzat, eliminació confirmada i retenció controlada.
- Exportació CSV i JSON de sessions, mostres i glucosa recuperada.
- Registre persistent de CH i insulina amb hora i quantitat, marques accessibles
  als gràfics i variació observada de glucosa als 15, 30 i 60 minuts.
- Interfície en català, castellà i anglès.

### Garmin Data Field

- Mostra glucosa, tendència, antiguitat i objectiu temporal durant l'activitat.
- Registre ràpid tàctil: meitat esquerra per CH i dreta per insulina; després,
  terços esquerre/central/dret per reduir, confirmar o augmentar la quantitat.
  Les marques tenen cua local si no hi ha iPhone. Connect IQ admet explícitament
  `InputDelegate.onTap()` als Data Fields.
- Ajuda visual no intrusiva als formats mitjà/gran, controls `− / OK / +` i
  colors diferents per HC, insulina i confirmació; la vista compacta no canvia.
- Demana una lectura nova cada cinc minuts.
- Envia a l'iPhone pols, zona, potència, velocitat, cadència, distància,
  calories, altitud, desnivell, temperatura, posició i estat del temporitzador.
- No accedeix directament als sensors: Connect IQ denega
  `registerSensorDataListener` als Data Fields. Això evita que l'HRV interrompi
  la funció principal de glucosa.

### Garmin Glance

- Vista compacta amb glucosa, tendència i antiguitat.
- Pantalles detallades de mètriques, bomba i sensor.
- Actualització sota demanda i interval configurable.
- Missatges explícits quan CareLink o MiniMed Mobile no tenen dades recents.

## Flux de dades

```text
MiniMed 780G → MiniMed Mobile → CareLink → Glycosport iPhone
                                              ↕
                                      Garmin Connect Mobile
                                              ↕
                                 Enduro 3 Glance / Data Field
```

L'Enduro 3 envia telemetria esportiva a Glycosport. Glycosport conserva les
sessions localment, recupera la glucosa que falti i genera l'anàlisi conjunta.

## HRV: decisió actual

Connect IQ no exposa la mètrica nocturna HRV Status a un Data Field i l'Enduro 3
denega en temps d'execució el registre directe d'intervals batec-a-batec des
d'aquest tipus d'aplicació. Per preservar l'estabilitat de la glucosa:

1. El Data Field no inicia cap listener de sensor ni calcula RMSSD.
2. El model conserva els camps d'HRV inicial, final, mitjana i nit anterior,
   sense inventar valors absents.
3. Aquests camps es completaran mitjançant una font oficial compatible, com
   Garmin Connect Health API o dades FIT autoritzades.
4. No es fa Apple Health obligatori.

## Garmin Connect Developer Program

Connect IQ i Garmin Connect Developer Program són programes diferents. Es pot
desenvolupar i publicar una aplicació Connect IQ sense accés a les API de Garmin
Connect. Glycosport sol·licitarà el programa oficial per perfeccionar:

- HRV nocturna i valors de referència;
- recuperació d'HRV i FIT per a sessions antigues;
- importació autoritzada d'activitats i mètriques de salut;
- OAuth 2.0 en comptes d'usar interfícies privades.

No s'implementaran APIs privades de Garmin Connect: serien fràgils, podrien
incomplir condicions del servei i convertirien una funció de salut en una
dependència difícil de verificar.

## Persistència i compatibilitat

El projecte, el target i les carpetes es diuen Glycosport. Es mantenen
temporalment els identificadors interns `com.katibu.glycogephyra`, els serveis de
Keychain `com.katibu.glycogephyra.*`, el URL scheme `glycogephyra`, la carpeta de
dades `Application Support/GlycoGephyra` i els UUID Connect IQ existents. Aquesta decisió conserva el Keychain, les dades locals, la selecció de
dispositiu i les instal·lacions Garmin existents. Els identificadors només es
migraran amb una migració explícita i provada.

## Full de ruta

1. Validar HRV RMSSD a l'Enduro 3 amb activitats reals.
2. Sol·licitar Garmin Connect Developer Program i integrar Health/Activity API.
3. Estabilitzar autenticació i historial CareLink de pacient.
4. Preparar perfil CareLink de familiar/partner mantenint el mateix domini.
5. Separar connectors de dispositiu i portar l'aplicació a Android amb font local de glucosa llegida de la notificació de MiniMed Mobile, sense Internet (ADR-008).
6. Afegir connectors oficials per Suunto, COROS i altres plataformes.
7. Preparar revisió de privacitat, seguretat, marca i publicació.

## Criteri de punt estable

Un punt es marca estable quan passen les proves iOS, compilen Data Field i
Glance, no hi ha dades personals versionades i es valida el flux físic essencial.
