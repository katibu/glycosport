# Registre inicial de riscos

| Risc | Impacte | Mitigació inicial |
|---|---|---|
| Dada obsoleta presentada com a actual | Crític | Timestamp obligatori i estat visual explícit |
| Exposició de credencials | Crític | Keychain, redacció de logs i cap secret al Garmin |
| Funció accidental d'escriptura a la bomba | Crític | Arquitectura estrictament de lectura i revisió de codi |
| Missatges Garmin perduts | Alt | ACK, seqüència, retry limitat i cache local |
| Background d'iOS insuficient | Alt | Mesura real, actualització oportunista i pla B separat |
| Canvis a l'API privada de CareLink | Alt | Adaptador, fixtures de contracte i errors explícits |
| Llicències incompatibles | Mitjà | Inventari SPDX abans de reutilitzar codi |

