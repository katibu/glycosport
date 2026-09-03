# Gycosport — estat funcional i arquitectura

Actualitzat: 3 de setembre de 2026.

## Propòsit

Gycosport és una aplicació informativa i de només lectura que relaciona glucosa,
teràpia i activitat esportiva. El desenvolupament actual se centra en iPhone i
Garmin Enduro 3, però el domini està pensat per incorporar Android, Suunto,
COROS i altres ecosistemes sense lligar l'anàlisi a un únic fabricant.

Gycosport no controla la bomba, no administra insulina, no calcula dosis i no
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
- Recuperació posterior de glucosa de CareLink i arxiu independent per sessió.
- Nom personalitzat, eliminació confirmada i retenció controlada.
- Exportació CSV i JSON de sessions, mostres i glucosa recuperada.
- Interfície en català, castellà i anglès.

### Garmin Data Field

- Mostra glucosa, tendència, antiguitat i objectiu temporal durant l'activitat.
- Demana una lectura nova cada cinc minuts.
- Envia a l'iPhone pols, zona, potència, velocitat, cadència, distància,
  calories, altitud, desnivell, temperatura, posició i estat del temporitzador.
- Calcula HRV RMSSD amb intervals RR al rellotge i l'envia amb cada mostra
  d'activitat. Una absència d'intervals vàlids no interromp la glucosa.

### Garmin Glance

- Vista compacta amb glucosa, tendència i antiguitat.
- Pantalles detallades de mètriques, bomba i sensor.
- Actualització sota demanda i interval configurable.
- Missatges explícits quan CareLink o MiniMed Mobile no tenen dades recents.

## Flux de dades

```text
MiniMed 780G → MiniMed Mobile → CareLink → Gycosport iPhone
                                              ↕
                                      Garmin Connect Mobile
                                              ↕
                                 Enduro 3 Glance / Data Field
```

L'Enduro 3 envia telemetria esportiva a Gycosport. Gycosport conserva les
sessions localment, recupera la glucosa que falti i genera l'anàlisi conjunta.

## HRV: decisió actual

Connect IQ no exposa la mètrica nocturna HRV Status a un Data Field. Sí que
ofereix intervals batec-a-batec durant l'execució. Per reduir dependències i
evitar obligar l'usuari a sincronitzar Garmin amb Apple Health:

1. El Data Field calcula RMSSD durant l'activitat amb una finestra mòbil de fins
   a 120 intervals RR vàlids (250–2.000 ms).
2. Gycosport desa HRV inicial, final i mitjana per sessió.
3. Les sessions anteriors continuen sent compatibles; no s'inventa cap valor si
   els intervals RR no es van recollir.
4. El camp de la nit anterior queda preparat, però no es completa fins que hi
   hagi accés oficial a Garmin Connect Health API.

La captura d'intervals s'activa només quan el Data Field és visible i s'atura en
sortir-ne. Això evita un servei permanent i limita el consum de bateria.

## Garmin Connect Developer Program

Connect IQ i Garmin Connect Developer Program són programes diferents. Es pot
desenvolupar i publicar una aplicació Connect IQ sense accés a les API de Garmin
Connect. Gycosport sol·licitarà el programa oficial per perfeccionar:

- HRV nocturna i valors de referència;
- recuperació d'HRV i FIT per a sessions antigues;
- importació autoritzada d'activitats i mètriques de salut;
- OAuth 2.0 en comptes d'usar interfícies privades.

No s'implementaran APIs privades de Garmin Connect: serien fràgils, podrien
incomplir condicions del servei i convertirien una funció de salut en una
dependència difícil de verificar.

## Persistència i compatibilitat

Es mantenen temporalment els identificadors interns `com.katibu.glycogephyra`,
el URL scheme `glycogephyra` i els UUID Connect IQ existents. El nom visible és
Gycosport. Aquesta decisió conserva el Keychain, les dades locals, la selecció de
dispositiu i les instal·lacions Garmin existents. Els identificadors només es
migraran amb una migració explícita i provada.

## Full de ruta

1. Validar HRV RMSSD a l'Enduro 3 amb activitats reals.
2. Sol·licitar Garmin Connect Developer Program i integrar Health/Activity API.
3. Estabilitzar autenticació i historial CareLink de pacient.
4. Preparar perfil CareLink de familiar/partner mantenint el mateix domini.
5. Separar connectors de dispositiu i portar l'aplicació a Android.
6. Afegir connectors oficials per Suunto, COROS i altres plataformes.
7. Preparar revisió de privacitat, seguretat, marca i publicació.

## Criteri de punt estable

Un punt es marca estable quan passen les proves iOS, compilen Data Field i
Glance, no hi ha dades personals versionades i es valida el flux físic essencial.
