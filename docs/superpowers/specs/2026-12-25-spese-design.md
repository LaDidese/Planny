# Spese (da solo)

Data: 25/12/2026. Scelte di Davide nel brainstorming: "Spese da solo",
"Cambio automatico da internet, con riserva offline", schermata "B"
(elenco, totale e categorie), scontrino facoltativo, scontrino come file
della spesa ("B").

## Perché
Il prossimo viaggio in cui Davide userà l'app lo farà da solo. Vuole sapere
in ogni momento quanto ha speso e in cosa, anche quando paga in una valuta
diversa da quella del viaggio (per esempio in yen ragionando in euro). La
scheda Spese oggi è un segnaposto. La lettura del perché è di Claude e
Davide non l'ha corretta.

## Obiettivi
- **Registrare una spesa** in pochi tocchi: importo, valuta, categoria,
  data, nota facoltativa, scontrino facoltativo.
- **Valute diverse:** ogni spesa si converte nella valuta del viaggio
  (`Trip.baseCurrency`) con il cambio del giorno, scaricato da internet. Se
  non c'è rete si usa l'ultimo cambio salvato. Il cambio si può sempre
  correggere a mano.
- **Totali stabili:** il cambio usato viene salvato nella spesa. Se il
  cambio di mercato si muove, le spese già registrate non cambiano.
- **La scheda Spese mostra:**
  - in alto una card con il totale nella valuta del viaggio e una barra
    divisa per categoria, con le percentuali;
  - sotto, le spese raggruppate per giorno (il più recente in alto), con il
    totale di ogni giorno;
  - per ogni spesa: icona della categoria, nota (o il nome della categoria
    se la nota è vuota), importo; se la valuta è diversa, importo originale
    e importo convertito; un'icona piccola se c'è lo scontrino;
  - il pulsante principale "Nuova spesa".
- **Scontrino (facoltativo):** nel modulo "Allega scontrino" con Da Foto e
  Da File (immagine o PDF). Si apre a tutto schermo toccando l'icona nella
  spesa o nel modulo. Si può sostituire o togliere.
- **Modificare ed eliminare** una spesa (cancellazione morbida, come il
  resto dell'app).

## Fuori dal progetto (rimandato)
- Membri, "chi ha pagato" e divisione tra persone (`ExpenseShare`): arrivano
  con Firebase e il gruppo. `payerId` resta nel modello, vuoto (null).
- Budget del viaggio e "quanto resta"; "speso oggi" nella schermata Oggi.
- Grafici più ricchi, esportazione, ricerca.
- Gli scontrini **non** compaiono nella scheda Documenti.
- Nessun pacchetto nuovo: `http` e `intl` ci sono già.

## Cosa non deve succedere
- **Mai `double` per i soldi:** importi interi in unità minori
  (`amountMinor`) più il codice ISO della valuta, come da CLAUDE.md. Le
  valute senza decimali (JPY, KRW…) hanno l'unità minore uguale all'unità.
- **Senza rete l'app non si blocca:** si salva con l'ultimo cambio noto, e
  la spesa mostra da quando è quel cambio. Se per quella coppia di valute
  non c'è nessun cambio salvato, il modulo chiede di scriverlo a mano e non
  salva senza.
- **L'interfaccia legge solo il database locale.** La rete scrive i cambi
  nel database, non li passa direttamente allo schermo.
- **Privacy:** la richiesta dei cambi contiene solo codici di valuta e una
  data. Nessun dato dell'utente.
- Su iPad il contenuto sta nella colonna da 840 e il FAB usa
  `AppLayout.fabLocation` (linee guida §FAB).

## Approcci considerati
- **Cambio:**
  - **A. Automatico da internet con riserva offline** (scelto da Davide).
  - B. Cambio fisso per valuta scelto una volta per viaggio.
  - C. Cambio scritto a ogni spesa.
- **Schermata:** A. elenco e totale; **B. più categorie** (scelta); C. più
  budget (rimandato: si aggiunge sopra la B).
- **Scontrino:**
  - A. scontrino come Documento (`Document.expenseId`): riusa tutto, ma
    mescola gli scontrini ai documenti di viaggio.
  - **B. scontrino come file della spesa** (scelto da Davide): colonna
    sulla spesa e file in una cartella sua, separato dai documenti.

## Decisioni (di Davide)
- Uso da solo; cambio automatico con riserva offline; schermata con elenco,
  totale e categorie; scontrino facoltativo, file della spesa, non in
  Documenti.

## Scelte di Claude (da controllare)
- **Fonte dei cambi:** Frankfurter (cambi di riferimento della Banca
  Centrale Europea, gratis, senza chiave), dietro un'interfaccia
  `FxRateSource` come `RadarSource`, per poterla sostituire. Copre circa 30
  valute: per le altre (per esempio VND, ARS) il cambio si scrive a mano.
  Chi costruisce verifica l'indirizzo attuale del servizio
  (`api.frankfurter.dev`, prima `api.frankfurter.app`).
- **Quale cambio:** quello della data della spesa (la BCE pubblica nei
  giorni lavorativi: per sabato e domenica vale l'ultimo pubblicato, come
  restituisce già il servizio). Per una spesa con data futura si usa
  l'ultimo disponibile.
- **Riserva offline:** tabella `fx_rates` (valuta da, valuta a, data,
  cambio, quando è stato scaricato). Ogni cambio scaricato si salva lì.
  Senza rete si usa il cambio salvato più vicino alla data, e il modulo lo
  dice ("ultimo salvato, 24 dic").
- **Cosa si salva nella spesa:** `fxRateToBase` (quanti `baseCurrency` per
  1 unità di `currency`, come numero decimale: è un rapporto, non un
  importo), la data del cambio, la fonte (`ecb` o `manual`) e l'importo
  convertito `baseAmountMinor`, arrotondato all'unità minore della valuta
  del viaggio (mezzo per eccesso, lontano dallo zero). I totali sommano
  `baseAmountMinor`: niente conversioni ripetute.
- **Stessa valuta del viaggio:** cambio 1, nessuna richiesta di rete.
- **Categorie fisse** (enum): Cibo, Trasporti, Alloggio, Attività, Acquisti,
  Altro. Ognuna con un'icona Material e un colore dai ruoli del
  `ColorScheme` (come i colori delle tappe, con il testo nella coppia M3).
- **Modulo "Nuova spesa":** si apre a tutto schermo come gli altri moduli
  (X, titolo, Salva). Importo per primo con la tastiera numerica aperta;
  valuta preselezionata (quella del viaggio la prima volta, poi l'ultima
  usata in quel viaggio); categoria come gruppo di scelte; data (oggi se il
  viaggio è in corso, altrimenti il primo giorno del viaggio); nota;
  scontrino. Sotto l'importo, se la valuta è diversa: importo convertito,
  cambio, data e stato ("aggiornato" o "ultimo salvato"), con un pulsante
  per correggerlo.
- **Scelta della valuta:** un elenco di codici ISO 4217 con il nome in
  italiano, ricercabile, con in cima la valuta del viaggio e quelle già
  usate nel viaggio.
- **Decimali della valuta:** da `intl`
  (`NumberFormat.currency(name: …).decimalDigits`); importi mostrati con
  `NumberFormat.currency` in italiano.
- **Scontrini:** file in `receipts/<id spesa>.<ext>` nella cartella dei
  documenti dell'app; nella spesa solo il nome del file (`receiptFileName`).
  Stessi formati e limite di dimensione dei documenti. Si riusano il
  selettore Da Foto / Da File e la copia sicura dei file del sistema
  documenti (parametrizzando la cartella), e il visualizzatore a tutto
  schermo dove possibile. Eliminare la spesa lascia il file (come per i
  documenti: la pulizia dei file è un punto aperto comune).
- **Nuova versione del database** (8): tabelle `expenses` e `fx_rates`, con
  migrazione.

## Risposte al controllo di chi costruisce (scelte di Claude)
- **Valuta del viaggio fissa:** oggi un viaggio non si può modificare dopo
  la creazione, quindi `baseCurrency` non cambia. Quando arriveranno le
  impostazioni del viaggio, la valuta si bloccherà se ci sono spese.
- **Modifica di una spesa:** se cambiano valuta o data il cambio si
  riprende (o si cerca tra quelli salvati); se cambiano solo importo,
  categoria, nota o scontrino si tiene quello salvato, anche se era
  manuale, e si ricalcola solo `baseAmountMinor`.
- **Tipo del cambio:** numero decimale (REAL in SQLite, `double` in Dart),
  anche in `fx_rates`: è un rapporto, non un importo. Il cambio scritto a
  mano accetta la virgola. L'importo convertito si arrotonda all'intero
  con la regola sopra.
- **Direzione dei cambi:** si chiede al servizio il cambio dalla valuta
  della spesa a quella del viaggio. Offline, se è salvata solo la coppia
  opposta, si usa l'inverso (1/cambio).
- **Cambi vecchi:** nessun limite di età; il modulo mostra sempre la data
  del cambio usato.
- **File degli scontrini:** sostituendo o togliendo lo scontrino, il file
  vecchio si cancella quando si salva; chiudendo il modulo senza salvare si
  cancella il file nuovo appena copiato.
- **Riuso del codice dei documenti:** la classe che copia i file si
  rende parametrica sulla cartella; i test dei documenti devono passare
  senza modifiche.
- **Elenco delle valute:** elenco fisso nel codice dei codici ISO 4217 in
  uso con il nome in italiano. Nel selettore, accanto alle valute non
  coperte dalla BCE, la scritta "cambio manuale".
- **Quando si scarica il cambio:** nel modulo, quando si apre e quando
  cambiano valuta o data; il risultato si scrive in `fx_rates` e il modulo
  lo legge da lì. Tempo massimo 5 secondi, poi si passa alla riserva
  offline. Il client HTTP si passa dall'esterno, per i test.

## Lasciato a chi costruisce
- La forma esatta della barra per categoria (una barra segmentata M3 o
  simile), purché leggibile con VoiceOver (percentuali anche come testo).
- Come mostrare lo stato di caricamento del cambio nel modulo.
- I nomi interni di classi e provider, seguendo le convenzioni del progetto.

## Test richiesti
- Conversione: EUR→JPY e JPY→EUR, valute a 0 e 2 decimali, arrotondamento
  di mezzo, importo zero, cambio 1.
- Riserva offline: con il servizio che fallisce si usa il cambio salvato più
  vicino; senza nessun cambio salvato il modulo chiede quello manuale.
- Totali: totale del viaggio, totale per giorno, percentuali per categoria
  che sommano a 100.
- Le spese cancellate non contano nei totali.
- Il modulo: salvataggio, modifica, scontrino aggiunto e tolto.
- iPad: la scheda nella colonna da 840, FAB dentro la colonna.
