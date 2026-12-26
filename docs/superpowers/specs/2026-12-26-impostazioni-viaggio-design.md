# Impostazioni del viaggio: modifica, archivia, elimina

## Perché
Oggi un viaggio si può solo creare: date o titolo sbagliati non si
correggono, e un viaggio finito o sbagliato resta per sempre nell'elenco.
"Impostazioni del viaggio" in Altro è una voce disattivata ("In arrivo").
Davide vuole un viaggio **modificabile, archiviabile ed eliminabile**.

## Cosa (approvato da Davide il 26/12/2026)
In Altro la voce "Impostazioni del viaggio" diventa attiva e apre una pagina
con tre voci:

1. **Modifica viaggio**: lo stesso modulo della creazione, già compilato
   (titolo, destinazione, date, fuso orario, valuta).
   - Se il viaggio ha spese (non cancellate) la valuta è bloccata, con la
     spiegazione sotto il campo: le spese salvano l'importo già convertito
     nella valuta del viaggio.
   - Se le nuove date lasciano fuori tappe, voci dell'itinerario o spese, prima
     di salvare un avviso dice quante sono ("restano salvate ma fuori dalle
     date"); si può salvare lo stesso o tornare al modulo.
2. **Archivia viaggio** (o **Ripristina** se è già archiviato): il viaggio
   esce da "In arrivo" / "Passati" / card in evidenza e va in una sezione
   "Archiviati", chiusa, in fondo a "I miei viaggi". Un viaggio archiviato si
   apre e si usa normalmente. Dopo "Archivia" si torna all'elenco con uno
   snackbar "Viaggio archiviato" e "Annulla".
3. **Elimina viaggio** (in `error`): dialogo di conferma con quello che
   sparisce (numero di voci dell'itinerario, spese, documenti; gli scontrini)
   e il suggerimento di archiviare. Confermato: il viaggio e tutto ciò che
   contiene sono cancellati (cancellazione morbida nel database, in una
   transazione), poi i file di documenti e scontrini vengono tolti dal
   telefono. Si torna all'elenco con lo snackbar "Viaggio eliminato". Non si
   annulla.

## Vincoli
- Material 3 (linee guida del progetto); testi in italiano negli ARB.
- Nessun pacchetto nuovo.
- Archivio: colonna nuova `archivedAt` (UTC, nullable) su `Trip`, schema 10,
  migrazione con test.
- Regole sui dati: cancellazione morbida (`deletedAt`, `updatedAt`) anche per
  le righe figlie (tappe, voci, partecipazioni se presenti, categorie e voci
  della checklist, documenti, spese).

## Approcci considerati
- **Pagina Impostazioni in Altro con le tre azioni** (scelto): un solo posto,
  quello già previsto dal piano; l'elenco resta pulito.
- Azioni sull'elenco "I miei viaggi" (scorrimento o pressione lunga): più
  veloci ma nascoste, e senza posto per la modifica.
- Archivio come semplice filtro dei "Passati" senza campo nel database: non
  permette di archiviare un viaggio futuro (es. annullato).

## Lasciato a chi costruisce
- Ordine e aspetto delle voci della pagina (ListBlock come in Altro).
- Se un file non si cancella, l'eliminazione del viaggio non fallisce (i file
  rimasti non sono più collegati a nulla).
- Le date si confrontano come giorni del calendario (`calendarDateUtc`).
