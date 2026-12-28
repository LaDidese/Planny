/// Identifica l'app nelle richieste ai servizi web (Photon, Nominatim,
/// cambi, radar). Questi servizi pubblici chiedono un User-Agent
/// riconoscibile. Deve restare uguale a `version` di `pubspec.yaml`
/// (senza il numero di build): lo controlla test/core/app_info_test.dart.
const appVersion = '0.12.0';

const appUserAgent = 'Planny/$appVersion (app di viaggio)';
