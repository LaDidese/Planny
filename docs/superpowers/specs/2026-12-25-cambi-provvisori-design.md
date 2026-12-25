# Cambi provvisori: aggiornamento automatico quando torna internet

## Perché
Una spesa salvata offline usa il cambio "ultimo salvato" (il più vicino tra
quelli scaricati prima). Quando torna la rete resta così per sempre. Davide
vuole che si aggiorni da sola con il cambio BCE giusto.

## Cosa
- Una spesa ha un segno **cambio provvisorio** (`fxProvisional`, colonna nuova,
  schema 9, default `false`).
- È provvisoria se il cambio viene dalla BCE (`fxSource = ecb`) e:
  - non era appena scaricato (era un "ultimo salvato"), oppure
  - la data della spesa è dopo oggi (per un giorno futuro la BCE non ha
    ancora il cambio: si usa il più recente).
- Mai provvisorie: stessa valuta (`identity`) e cambi scritti a mano
  (`manual`): spesso sono quelli veri dell'ufficio cambi.
- **Aggiornamento**: per ogni spesa provvisoria non cancellata con data fino a
  oggi, si chiede il cambio BCE di quel giorno. Se arriva dalla rete
  (`fresh`), si aggiornano cambio, giorno del cambio e importo convertito
  (con la valuta del viaggio di oggi) e il segno si toglie. Altrimenti non
  cambia niente. Le spese future restano provvisorie fino al loro giorno.
- **Quando si riprova** (senza pacchetti nuovi, nessun controllo della rete):
  all'avvio dell'app, quando l'app torna in primo piano, quando si entra nella
  scheda Spese di un viaggio. Se non ci sono spese provvisorie non si fa
  nessuna richiesta.
- **Nell'elenco** la riga di una spesa provvisoria ha il sottotitolo
  "Cambio provvisorio" (`bodySmall`, `onSurfaceVariant`).
- Nel modulo, in modifica: se il cambio resta quello salvato, resta anche il
  segno; se si richiede (valuta o data cambiata) vale la regola sopra; il
  cambio scritto a mano toglie il segno.

## Non obiettivi
- Reagire nell'istante in cui torna la rete (servirebbe `connectivity_plus`:
  scartato da Davide).
- Aggiornare i cambi scritti a mano.

## Approcci
1. **Segno nel database + nuovo tentativo in momenti fissi** (scelto): nessun
   pacchetto, il segno sopravvive al riavvio, si vede nell'elenco.
2. Ricavare "provvisorio" confrontando giorno del cambio e giorno della spesa:
   niente migrazione, ma un sabato ha legittimamente il cambio di venerdì e
   un "ultimo salvato" dello stesso giorno sarebbe indistinguibile. Scartato.
3. `connectivity_plus` per accorgersi del ritorno della rete: più immediato,
   ma un pacchetto in più. Scartato da Davide.

## Scelte lasciate a chi costruisce
- Un errore di rete ferma il giro (le altre richieste fallirebbero uguali).
- Nello stesso giro una coppia valuta/giorno si chiede una volta sola.
- Due giri insieme non partono: il secondo aspetta il primo.
