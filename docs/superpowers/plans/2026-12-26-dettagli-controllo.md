# Regola dei dettagli — controllo delle schermate (26/12/2026)

Regola: *ciò che si muove si muove intero, e ciò che compare sotto o intorno ha
la stessa forma*. Soglia: **piccolo** = un file, la pagina non cambia → corretto;
**grande** = più file, o cambia disposizione o uso → a Davide.

Metodo: lettura del codice di tutte le schermate (righe che scorrono o si
trascinano, `InkWell` dentro forme tonde, card, immagini e mappe con angoli,
fogli, dialoghi, messaggi in basso, animazioni), più le prove di Davide sul
simulatore durante i passi 1–4.

## Difetti trovati

| Dove | File | Difetto | Peso | Stato |
|---|---|---|---|---|
| I miei viaggi: righe, Archiviati, card in evidenza | `trips_list_screen.dart` | lo scorrimento muoveva il testo ma non il riquadro bianco; lo sfondo mostrava gli angoli | piccolo (Davide) | corretto (passo 1, `Swipeable`) |
| Checklist: righe | `checklist_item_row.dart` | come sopra | piccolo | corretto (passo 1) |
| Checklist: voce trascinata (ordine a mano) | `checklist_drag.dart:89` | la copia che segue il dito aveva raggio 8, la riga 20/4 | piccolo | corretto (raggio dal `ListBlockItemScope`) |
| Tutti i fogli dal basso (aggiungi documento, scelte) | `theme.dart:212` | il foglio non ritagliava il contenuto: l'onda del tocco poteva uscire dagli angoli da 28 | piccolo | corretto (`clipBehavior: Clip.antiAlias`) |
| Linee guida: blocco di lista | `linee-guida.md` §6 | scritto "raggi 20/6", nel codice 20/4 | piccolo | corretto |
| Viaggio e moduli che nascono dal riquadro | `container_transform.dart` | il testo della card / l'etichetta del FAB sparisce di colpo al primo fotogramma (il riquadro lo copre con lo stesso colore) invece di sfumare | piccolo | mostrato a Davide al passo 3: va bene così |

## Controllato, a posto
- Card (tema: `clipBehavior: Clip.antiAlias`): card Adesso, card dei giorni,
  card della tappa nel giorno, radar e mappa del viaggio, card delle tappe.
- Mappa nell'anteprima della tappa (`ClipRRect` 12), scontrino nel modulo
  della spesa (`ClipRRect` 12).
- `InkWell` con forma: barra in basso (pillola), intestazione della tappa
  (pillola), intestazione delle sezioni della checklist (raggio 20), campi
  data dei moduli (raggio del campo).
- Dialoghi (raggio 28, contenuto con margini), messaggi in basso (fluttuanti,
  raggio 28), puntini dei giorni (`AnimatedContainer` a pillola).
- Archiviati e sezioni della checklist si aprono senza animazione: niente si
  muove a metà.

## Difetti grandi
Nessuno.
