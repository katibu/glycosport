# Gycosport Data Field

Data Field per a Enduro 3. Compila amb Connect IQ SDK 9.2.0 i implementa la recepció, validació i persistència del payload enviat per l'app iOS.

Mostra la lectura, la tendència i els minuts transcorreguts durant una activitat.
A partir de deu minuts la marca explícitament com a `STALE`. També envia
telemetria esportiva i calcula HRV RMSSD a partir d'intervals RR mentre el Data
Field és visible.
