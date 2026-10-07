# Guia d'usuari de Glycosport

Glycosport mostra la glucosa de la bomba Medtronic (provat amb la MiniMed 780G) al rellotge Garmin i la
relaciona amb l'esport. Té tres peces:

- **L'app Glycosport** a l'iPhone o a l'Android: obté la glucosa i desa les sessions.
- **El Glance** al rellotge: consulta ràpida des de l'esfera, sense començar cap activitat.
- **El Data Field** al rellotge: la glucosa dins la pantalla d'una activitat, i anotar CH i insulina.

> Glycosport és informatiu i només de lectura. No controla la bomba, no calcula
> dosis i no substitueix les alarmes de MiniMed Mobile ni del sensor.

## Com arriba la glucosa al rellotge

**iPhone**

```
Bomba → MiniMed Mobile → CareLink (Medtronic) → Glycosport → Garmin Connect → rellotge
```

MiniMed Mobile puja les dades a CareLink cada 5 minuts i Glycosport les llegeix
d'allà. CareLink rep cada lectura uns 6 minuts després que la bomba la mesuri,
per això **és normal que el rellotge mostri una lectura de 5 a 11 minuts** i que
MiniMed Mobile vagi un valor per davant. Glycosport no pot mostrar res que
CareLink encara no tingui.

**Android**

```
Bomba → MiniMed Mobile (notificació) → Glycosport → Garmin Connect → rellotge
```

Glycosport llegeix la notificació de MiniMed Mobile al mateix telèfon. No
depèn de CareLink i la lectura arriba al rellotge gairebé al moment. La
notificació només porta la glucosa i la tendència: la insulina activa, l'objectiu
temporal i les dades de la bomba i del sensor no hi són.

## Rellotges

El Glance i el Data Field funcionen en 29 models de Garmin (Enduro, fēnix, epix,
Forerunner, Instinct 3 AMOLED i Venu 3). Està previst fer Glycosport compatible
amb rellotges **Suunto** i **COROS**; estem estudiant si s'hi pot fer
l'equivalent del Glance i del Data Field.

## Primera configuració

1. Instal·la **Garmin Connect** i aparella-hi el rellotge.
2. Instal·la el **Glance** i el **Data Field** de Glycosport des de Connect IQ.
3. Obre Glycosport:
   - **iPhone:** Ajustos → **Connectar CareLink** i entra amb el teu compte de CareLink.
   - **Android:** Ajustos → Font de dades → **Accés a les notificacions** i
     activa Glycosport.
4. Tria el rellotge:
   - **iPhone:** Ajustos → Garmin → **Aparellar o canviar rellotge**.
   - **Android:** Glycosport fa servir el rellotge aparellat a Garmin Connect; no cal triar-lo.
5. Revisa a Ajustos les unitats (mg/dL o mmol/L) i la franja objectiu.

## Perquè no deixi d'actualitzar-se

**iPhone**

- **No tanquis Glycosport lliscant-lo cap amunt al selector d'apps.** Si el
  tanques així, iOS no deixa que el rellotge ni Garmin Connect el tornin a obrir,
  i el rellotge deixa de rebre glucosa fins que tu obris l'app. Pots sortir-ne
  amb normalitat; només cal no tancar-lo del tot.
- Deixa activada l'**actualització en segon pla** per a Glycosport (Configuració
  de l'iPhone → General → Actualització en segon pla).
- Si iOS el tanca per falta de memòria (passa poques vegades), el Glance t'avisa:
  vegeu «Obre Glycosport i comprova cobertura» més avall.

**Android**

- Glycosport continua funcionant encara que tanquis l'app.
- En alguns mòbils (Samsung, Xiaomi i altres) cal excloure Glycosport de
  l'**optimització de bateria**, perquè el sistema no aturi el lector de notificacions.

## Colors i antiguitat

El valor es pinta igual a l'app i al rellotge:

- **Blanc:** dins la franja objectiu.
- **Taronja fosc:** per sobre de la franja, fins a 250 mg/dL.
- **Vermell gerd:** per sota de la franja o per sobre de 250 mg/dL.

Al costat sempre hi ha l'antiguitat de la lectura. Una lectura de fins a 10
minuts és recent; si en té més de 15, es considera obsoleta: no s'envia al
rellotge i allà es veu «--» en lloc d'un valor antic.

## El Glance

Desplaça't per l'esfera fins al Glance de Glycosport.

- Cada vegada que l'obres, demana la glucosa al telèfon.
- Mostra el valor, la fletxa de tendència i «actualitzat fa X min».
- **«Sense dades servidor · CareLink: X min»** (iPhone): MiniMed Mobile fa estona que no
  puja dades a CareLink. Revisa MiniMed Mobile, la cobertura o el Bluetooth de la bomba.
- **«Obre Glycosport i comprova cobertura»:** el telèfon fa més de 10 minuts que
  no respon. Normalment vol dir que Glycosport s'ha tancat a l'iPhone, o que el
  telèfon no té Internet o és lluny del rellotge. Obre Glycosport, comprova la
  cobertura i el Bluetooth, i el rellotge es tornarà a actualitzar.

Toca el Glance per veure quatre pantalles: **Glucosa**, **Mètriques** (mitjana,
insulina activa, objectiu temporal, temps en rang), **Bomba** (insulina i
bateria) i **Sensor** (estat, canvi, calibració i connexió). Amb Android, les
dades de bomba i sensor no estan disponibles.

A l'iPhone, a Ajustos → Garmin pots activar l'**actualització automàtica del Glance** cada
5, 10, 15 o 30 minuts, perquè la lectura ja hi sigui quan l'obris.

## El Data Field

Afegeix-lo a una pantalla de dades de l'activitat (a la configuració de
l'activitat al rellotge).

- Mostra la glucosa, la tendència, l'antiguitat i l'objectiu temporal si està actiu.
- Durant l'activitat demana una lectura nova al telèfon cada 2 minuts.
- Envia al telèfon la freqüència cardíaca, el ritme, el desnivell i la resta de
  dades de l'activitat, que formen la sessió a l'app.

**Anotar CH o insulina**

1. Toca la **meitat esquerra** per a CH o la **meitat dreta** per a insulina.
2. Ajusta la quantitat: toca el **terç esquerre** per restar i el **terç dret**
   per sumar (CH de 5 en 5 g, insulina de 0,5 en 0,5 U).
3. Toca el **centre** per desar-ho. Si no confirmes en 15 segons, s'anul·la.

Les quantitats inicials (10 g i 1 U) es poden canviar a la configuració del Data
Field a Connect IQ. Si en aquell moment el telèfon no és a prop, l'anotació es
guarda al rellotge i s'envia quan torna la connexió.

## Les sessions a l'app

Cada activitat feta amb el Data Field es converteix en una sessió a la pestanya
**Sessions**:

- Corbes d'activitat i glucosa, amb les anotacions de CH (taronja) i d'insulina
  (violeta) com a línies verticals.
- Resposta de la glucosa durant la sessió i l'hora següent.
- Comparació de fins a 3 sessions.
- Canviar el nom, afegir o esborrar anotacions i eliminar la sessió.
- **Importar HRV d'un fitxer FIT** de Garmin per afegir la variabilitat cardíaca.

## Exportar i importar

A Ajustos → Dades i exportació:

- **Exportar sessions:** tria **JSON complet** (és el que es pot tornar a
  importar) o **CSV** (per a fulls de càlcul), i comparteix el fitxer per correu,
  missatge, AirDrop o desa'l a Arxius.
- **Importar sessions (JSON):** recupera sessions d'una exportació anterior,
  també d'un altre telèfon. No duplica les que ja tens.

Els fitxers contenen glucosa i localització: comparteix-los només amb persones de confiança.

## Apple Salut (iPhone)

A Ajustos pots activar **Desar a Apple Salut**: Glycosport hi escriu la glucosa
de CareLink i el CH i la insulina de les sessions, sense duplicats.

## Si alguna cosa no va

- **El rellotge no s'actualitza:** obre Glycosport al telèfon. Comprova que
  Garmin Connect està connectat al rellotge.
- **L'app diu que la sessió de CareLink ha caducat:** torna a connectar CareLink a Ajustos.
- **Glycosport i MiniMed Mobile no coincideixen:** a l'iPhone és el retard
  normal de CareLink (vegeu més amunt).
- **Per enviar-nos un problema** (iPhone): Ajustos → Sincronització → **Registre** i
  comparteix-lo amb la icona de compartir. El registre no conté valors de
  glucosa ni dades d'identificació.

Contacte: glycosport@yogaiabcn.org
