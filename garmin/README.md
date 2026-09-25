# Glycosport Data Field

Data Field per a Enduro 3. Compila amb Connect IQ SDK 9.2.0 i implementa la recepció, validació i persistència del payload enviat per l'app iOS.

Mostra la lectura, la tendència i els minuts transcorreguts durant una activitat.
A partir de deu minuts la marca explícitament com a `STALE`. També envia
telemetria esportiva disponible mitjançant `Activity.Info`. L'HRV no es calcula
al Data Field perquè Connect IQ hi denega l'accés directe als intervals RR.

## Registre ràpid de CH i insulina

Durant una activitat, amb el Data Field visible en un Enduro 3 tàctil:

- toca la meitat esquerra per preparar una anotació de CH;
- toca la meitat dreta per preparar una anotació d'insulina;
- amb el selector obert, toca el terç esquerre per reduir la quantitat, el terç
  dret per augmentar-la i el terç central per confirmar-la;
- els passos són de 5 g per a CH i 0,5 U per a insulina, amb una finestra de 15
  segons que es renova després de cada ajust.

En camps mitjans o grans, la part inferior mostra una icona vectorial de coberts
amb `+` a l'esquerra i una xeringa amb `+` a la dreta, totes dues dins la zona
segura de l'esfera. Durant els tres primers registres, la capçalera mostra una
pista breu. En obrir el selector, els terços queden representats com `−`, `OK`
i `+`; HC s'identifica en taronja, insulina en violeta i la confirmació en verd.
La vista compacta conserva només la informació essencial de glucosa.

La quantitat ràpida es configura als ajustos del Data Field a Garmin Connect o
Connect IQ. Si l'iPhone no està disponible, les anotacions queden en cua al
rellotge i s'envien a Glycosport quan torna la connexió. Aquesta funció només
registra fets; no calcula ni recomana dosis.
