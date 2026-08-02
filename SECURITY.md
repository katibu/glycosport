# Seguretat

Aquest projecte processa potencialment dades de salut. Durant el PoC només s'han d'utilitzar dades fictícies.

- No desis credencials, tokens ni identificadors en codi, fixtures o logs.
- Les credencials futures de CareLink han de romandre al Keychain de l'iPhone.
- El Garmin no ha de rebre mai credencials ni identificadors de pacient.
- No registris payloads complets; redueix-los a estats i metadades no sensibles.
- Cap component pot escriure a la bomba ni modificar la teràpia.

TODO: definir un canal privat per comunicar vulnerabilitats abans de distribuir el projecte.

