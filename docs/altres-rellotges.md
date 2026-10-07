# Suunto i COROS

Estudi inicial del 6 d'octubre de 2026, fet amb fonts públiques. Cal validar-lo
amb la documentació de cada SDK i amb un rellotge real. Les tasques són a
[`PLAN.md`](../PLAN.md), secció «Altres rellotges».

## Conclusions

| | Equivalent del Data Field | Equivalent del Glance | Com arribaria la glucosa |
|---|---|---|---|
| **Suunto** | Probablement sí (SuuntoPlus Sports Apps) | No: les apps només funcionen amb un mode d'esport actiu | Glycosport com a sensor Bluetooth LE propi |
| **COROS** | No: no hi ha apps ni camps de dades de tercers | No | Cap via al rellotge; només importar activitats després |

### Suunto

- Des de març de 2026 qualsevol desenvolupador pot fer **SuuntoPlus Sports
  Apps**: JavaScript, HTML i CSS, amb l'extensió SuuntoPlus Editor per a VS Code.
  Es publiquen a la botiga de Suunto, a «Made by Suunto Community», després d'una revisió.
- Funcionen **només amb un mode d'esport actiu**, com a màxim 2 per mode. No hi ha
  consulta ràpida fora d'activitat.
- Es fan servir amb els **botons del rellotge**, cosa que permetria anotar CH i insulina.
- Es poden connectar a **dispositius Bluetooth LE externs**, que s'emparellen des del
  rellotge. Al fòrum hi ha desenvolupadors connectant sensors propis, amb poca
  documentació sobre l'emparellament.
- **No consta** que una app pugui parlar amb una app del telèfon ni amb Internet
  durant l'activitat. La configuració es fa des de l'app de Suunto i les dades de
  l'activitat queden al fitxer, que es pot llegir després amb la Suunto Cloud API.
- **Via proposada:** Glycosport, al telèfon, fa de perifèric BLE amb un servei propi
  (glucosa, tendència, antiguitat) i l'app SuuntoPlus s'hi connecta.
  - **Android:** factible.
  - **iPhone:** iOS limita la publicitat BLE en segon pla i cal provar-ho.
- **Rellotges compatibles:** Suunto 9 Peak Pro, Race, Race 2, Vertical i Vertical 2.
- La Cloud API de Suunto (no les apps del rellotge) només s'obre a empreses i
  organitzacions, «no per a ús personal».

### COROS

- No té plataforma d'apps ni de camps de dades de tercers al rellotge.
- Té una **Partner API** al núvol (OAuth, webhooks, activitats, rutes GPX) per a
  plataformes establertes amb empresa registrada i base d'usuaris.
- Disfressar la glucosa de sensor estàndard (per exemple, de freqüència cardíaca)
  falsejaria les dades de l'entrenament: descartat.
- **Possible ara:** importar a Glycosport l'activitat de COROS (fitxer FIT o Partner
  API) i unir-la amb la glucosa a la sessió, sense res al rellotge.

## A qui escriure

| Empresa | Contacte | Per a què |
|---|---|---|
| Suunto | **partners@suunto.com** | Programa de socis i desenvolupament SuuntoPlus. Responen en unes dues setmanes si t'accepten. |
| Suunto Espanya | Pàgina de mitjans de suunto.com/es-es (no s'ha pogut confirmar cap adreça directa) | Contacte local, sobretot per a comunicació i esportistes |
| COROS | **api@coros.com** | Partner API i preguntes tècniques |
| COROS | sales@coros.com | Col·laboracions comercials i de socis |

**Nota sobre Andreu Simón:** és corredor de trail amb diabetis tipus 1, de Sant
Vicenç dels Horts, però és **ambaixador de Garmin**, no de Suunto (blog de Garmin
Espanya, informe sobre la diabetis). No l'esmentem a Suunto ni a COROS. Pot ser
un contacte interessant per a Glycosport a Garmin. Hi ha contacte directe: és amic del
fill de l'autor. Abans de proposar-li provar Glycosport, cal saber quina bomba i
quin sensor fa servir: ara Glycosport només llegeix sistemes de Medtronic (CareLink a
l'iPhone, MiniMed Mobile a Android), provat amb la 780G.

## Esborranys

Els correus s'envien des de glycosport@yogaiabcn.org. Abans d'enviar, cal
substituir `[Nom]` pel teu nom.

### Suunto (partners@suunto.com), en anglès

**Subject:** SuuntoPlus app idea: real-time glucose for athletes with type 1 diabetes

> Hello,
>
> I live with type 1 diabetes, use a Medtronic MiniMed 780G pump and train
> regularly. I have built Glycosport, a personal, read-only project that shows the
> pump's glucose on the watch during sport and stores it next to each activity.
>
> It already works on Garmin: an iPhone and Android app, plus a Connect IQ Glance
> and a Data Field. The Data Field shows glucose, trend and age of the reading
> inside the activity screen, and lets the athlete log carbohydrates and insulin
> with a few taps. It is in private testing now and runs on 29 Garmin models.
>
> I would like to bring the same experience to Suunto, and SuuntoPlus Sports Apps
> look like the right place. Before starting, I would appreciate your guidance on:
>
> 1. Is there a supported way for a SuuntoPlus app to receive live data from a
>    companion phone app during an activity, other than the phone acting as a
>    Bluetooth LE peripheral?
> 2. If BLE is the way, is a custom GATT service from a phone (Android and iPhone)
>    an accepted approach, and are there limits we should know about?
> 3. Can an individual developer publish such an app, and is there any policy for
>    apps that display health data such as glucose? Glycosport never controls the
>    pump or calculates doses.
> 4. Would Suunto be interested in collaborating or testing it with athletes with
>    diabetes?
>
> For athletes with diabetes, seeing glucose and its direction without stopping
> makes training safer and more confident. I think it would be a valuable addition
> to the SuuntoPlus catalogue.
>
> Thank you,
> [Nom]
> Glycosport · glycosport@yogaiabcn.org

### Suunto Espanya, en castellà

**Asunto:** Glucosa en tiempo real en relojes Suunto para deportistas con diabetes

> Hola:
>
> Vivo con diabetes tipo 1, llevo una bomba Medtronic MiniMed 780G y entreno con
> regularidad. He desarrollado Glycosport, un proyecto personal y de solo lectura
> que muestra la glucosa de la bomba en el reloj mientras haces deporte y la guarda
> junto a cada actividad.
>
> Ya funciona con Garmin: una app para iPhone y Android, y un Glance y un Data Field
> de Connect IQ. El Data Field muestra la glucosa, la tendencia y la antigüedad de la
> lectura dentro de la pantalla de la actividad, y permite anotar hidratos e insulina
> con pocos toques. Ahora está en pruebas privadas.
>
> Me gustaría llevar la misma experiencia a los relojes Suunto mediante las
> SuuntoPlus Sports Apps, y querría saber si hay alguna vía, además del Bluetooth,
> para que una app del reloj reciba datos del teléfono durante la actividad, o una
> API pública pensada para ello. También me interesaría saber si Suunto colaboraría
> en las pruebas con deportistas con diabetes.
>
> Para quien entrena con diabetes, ver la glucosa y su dirección sin parar da
> seguridad y confianza. Creo que sería una aportación muy útil para la comunidad
> Suunto.
>
> Muchas gracias,
> [Nom]
> Glycosport · glycosport@yogaiabcn.org

### COROS (api@coros.com, còpia a sales@coros.com), en anglès

**Subject:** Real-time glucose on COROS watches for athletes with type 1 diabetes

> Hello,
>
> I live with type 1 diabetes, use a Medtronic MiniMed 780G pump and train
> regularly. I have built Glycosport, a personal, read-only project that shows the
> pump's glucose on the watch during sport and stores it next to each activity.
>
> It already works on Garmin, with an iPhone and Android app plus a Connect IQ
> Glance and Data Field: glucose, trend and age of the reading inside the activity
> screen, and quick carbohydrate and insulin logging from the watch. It is in
> private testing now.
>
> I would love to offer the same to COROS users and would appreciate your
> guidance:
>
> 1. Is there, or is there planned, any way for third parties to show live data on
>    a COROS watch during an activity (a data field, an app, or a supported
>    Bluetooth profile for custom values)?
> 2. If not yet, could a small, non-commercial project like Glycosport access the
>    Partner API to import COROS activities and pair them with glucose after the
>    workout?
> 3. Would COROS be interested in collaborating or testing it with athletes with
>    diabetes?
>
> For athletes with diabetes, seeing glucose and its direction without stopping
> makes training safer. Glycosport never controls the pump or calculates doses.
>
> Thank you,
> [Nom]
> Glycosport · glycosport@yogaiabcn.org

## Fonts

- [Suunto obre SuuntoPlus a tots els desenvolupadors (the5krunner)](https://the5krunner.com/2026/03/11/suunto-opens-suuntoplus-to-all-developers-a-direct-challenge-to-garmins-connect-iq/)
- [Què són les SuuntoPlus Sports Apps (Suunto API Zone)](https://apizone.suunto.com/suuntoplus-sports-apps)
- [SuuntoPlus Editor](https://apizone.suunto.com/suuntoplusEditor)
- [Preguntes freqüents de Suunto API Zone](https://apizone.suunto.com/faq)
- [Programa de socis de Suunto](https://www.suunto.com/es-es/Noticias/suunto-da-la-bienvenida-a-las-empresas-dispuestas-a-participar-en-su-programa-para-socios-un-ecosistema-digital-para-el-deporte-y-la-vida-activa/)
- [Fòrum de Suunto: sensors BLE propis](https://forum.suunto.com/post/189965)
- [Fòrum de Suunto: CGM](https://forum.suunto.com/post/129919)
- [COROS: Partner API i api@coros.com](https://support.coros.com/hc/en-us/articles/53181766856724)
- [COROS: apps de tercers](https://support.coros.com/hc/en-us/articles/360040256531)
- [Garmin Espanya: informe sobre la diabetis, amb Andreu Simón](https://www.garmin.com/es-ES/blog/?p=6868)
- [Andreu Simón (226ERS)](https://www.226ers.com/en/pages/andreu-simon)
