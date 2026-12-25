# Cambi di mercato per le valute fuori dalla BCE

## Perché
La BCE pubblica 30 valute: per le altre (dong, peso argentino, sol peruviano…) oggi il cambio
si scrive solo a mano. Davide vuole prenderlo da internet anche per quelle.

## Cosa
- Seconda fonte: **Currency API** di fawazahmed0 (licenza CC0, gratis, senza
  chiave né limiti, 200+ valute, cambio per giorno).
  - `https://cdn.jsdelivr.net/npm/@fawazahmed0/currency-api@<giorno|latest>/v1/currencies/<da>.json`
  - riserva: `https://<giorno|latest>.currency-api.pages.dev/v1/currencies/<da>.json`
  - risposta: `{"date": "2026-12-25", "<da>": {"<a>": 0.000036, …}}` (codici minuscoli)
  - per oggi e i giorni futuri si chiede `latest`, come con Frankfurter.
- Si usa **solo se una delle due valute non è BCE**; le coppie BCE restano
  a Frankfurter.
- Nuova fonte `FxSource.market` (valore di testo in più: nessuna migrazione).
  I cambi salvati in `fx_rates` non dicono la fonte: si ricava dalla coppia.
- Provvisorio: stesse regole della BCE (`ecb` o `market`).
- Interfaccia:
  - riga del cambio "· mercato 25 dic · aggiornato" invece di "· BCE …";
  - il pulsante del dialogo diventa "Aggiorna cambio" e c'è per tutte le
    valute;
  - nel selettore delle valute, sotto le valute fuori dalla BCE, "cambio di
    mercato" invece di "cambio manuale".
- Rete: solo codici di valuta e data; `User-Agent` = `appUserAgent`; 5 s per
  indirizzo; se il primo indirizzo fallisce si prova il secondo.
- Nessun pacchetto nuovo.

## Approcci
1. **Currency API solo per le valute non BCE** (scelto): la BCE resta la fonte
   ufficiale dove c'è; due indirizzi.
2. Currency API per tutte: una fonte sola, ma non ufficiale anche per l'euro.
3. ExchangeRate-API gratuita: solo il cambio di oggi, citazione obbligatoria,
   limiti. Scartato.

## Lasciato a chi costruisce
- Una valuta che Currency API non conosce si comporta come offline (cambio a
  mano).
- Lo storico di Currency API parte dal 2 marzo 2024: per i giorni prima si
  chiede quel giorno (il cambio più vicino che c'è).
- L'aggiornamento automatico salta una coppia senza cambio e passa alla
  prossima; dopo tre coppie a vuoto si ferma (manca la rete).
