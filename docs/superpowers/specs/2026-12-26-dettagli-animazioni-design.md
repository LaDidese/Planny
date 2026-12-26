# Dettagli di forma e animazioni tra le pagine

## Perché
Davide vuole che Planny sia curata nei dettagli, sempre su Material Design 3.
Lo spunto: facendo scorrere un viaggio in "I miei viaggi" il riquadro bianco
resta fermo, si muovono solo le scritte, e lo sfondo colorato lascia vedere
gli angoli del riquadro: "graficamente non è gradevole". Vuole anche delle
animazioni nel passaggio da una pagina all'altra. Le regole valgono **per il
futuro e per il passato**: le schermate già fatte vanno controllate e
corrette.

## Decisioni (con Davide, 26/12/2026, dopo gli esempi animati nel browser)
1. **Regola dei dettagli** (nuova sezione delle linee guida): *ciò che si
   muove si muove intero, e ciò che compare sotto o intorno ha la stessa
   forma*: stessi angoli, nessun residuo di un altro colore, niente spigoli
   dove l'elemento è arrotondato.
2. **Scorrimento di una riga** (I miei viaggi, card in evidenza, checklist e
   ogni `Dismissible`): scorre tutto il riquadro, sfondo compreso; sotto
   compare il colore dell'azione con la **stessa forma** del riquadro
   (angoli del `ListBlock` per la sua posizione: 20 esterni, 4 interni; 28
   per la card in evidenza), tagliato con la stessa `borderRadiusFor`, così
   nessuna striscia compare fra due righe vicine. Approvata la "Proposta"
   degli esempi.
3. **Animazioni** (tipi di Material 3):
   - **Aprire un viaggio** (card in evidenza o riga di I miei viaggi, anche
     negli Archiviati) → **A, container transform**: il riquadro toccato si
     allarga fino a diventare la pagina del viaggio (angoli da quelli del
     riquadro a 0, colore dal suo a `surface`); tornando si richiude nel
     riquadro. Durata 500 ms, curva "emphasized" di M3
     (`Easing.emphasizedDecelerate`/`emphasizedAccelerate` o
     `Curves.easeInOutCubicEmphasized`).
   - **Aprire un modulo dal FAB** → **D, container transform dal pulsante**:
     ogni `FloatingActionButton.extended` che apre una pagina a tutto
     schermo ("Nuovo viaggio", "Nuova spesa", "Nuova voce" in Itinerario,
     Giorno e Oggi, "Nuova tappa", "Nuovo documento", nuova voce della
     checklist); un FAB che apre un foglio o un selettore resta com'è. Si
     parte dal rettangolo reale del FAB e dal suo raggio nel tema; etichetta
     e icona sfumano nei primi fotogrammi; chiudendo torna pulsante. Lo
     stesso modulo aperto da altro che il FAB usa lo scorrimento di iOS.
   - **Cambiare scheda** nella barra in basso (o nella barra laterale su
     iPad) → **C, fade through**: la pagina uscente sfuma (`Durations.short1`),
     l'entrante compare (`Durations.short3` circa) passando da scala 0,92 a 1;
     durante il passaggio i due rami restano visibili, ognuno con il suo
     stato e la sua pila. Solo cambiando scheda, non aprendo una sottopagina.
   - **Ogni altra pagina** (Altro → Impostazioni, dettaglio di una voce,
     moduli aperti da altro che il FAB, ecc.) → **resta lo scorrimento di
     iOS** di oggi, con il gesto "trascina dal bordo per tornare".
4. **Nessun pacchetto nuovo.** Il pacchetto `animations` di Google ha
   `OpenContainer`, ma apre le pagine con il suo `Navigator` e non con
   `go_router`: scartato. Le transizioni si fanno con `CustomTransitionPage`
   di go_router (o una `PageRoute` propria) che parte dal rettangolo del
   riquadro toccato.

## Controllo del passato
Un giro su **tutte** le schermate esistenti cercando i difetti della regola
1 (cose che si muovono a metà, sfondi con angoli diversi, residui di colore,
clip mancanti). Ogni difetto trovato si elenca con la schermata e il file; si
correggono quelli dello scorrimento (punto 2) e quelli piccoli e simili;
quelli grandi si portano a Davide prima di toccarli. **Soglia (decisa con
Davide):** *piccolo* = angoli, sfondi, ritagli, cose che si muovono a metà,
in un solo file e senza cambiare la pagina → si corregge; *grande* = più
file, oppure cambia la disposizione di una schermata o come si usa
qualcosa → prima a Davide. L'elenco del giro sta in
un file accanto al piano, in `docs/superpowers/plans/`.

## Vincoli
- Material 3 secondo `docs/design/linee-guida.md`; colori dai ruoli del
  `ColorScheme`, raggi da `AppShapes`.
- **Accessibilità:** con "Riduci movimento" attivo
  (`MediaQuery.disableAnimations`) niente container transform né fade
  through: dissolvenza breve (`Durations.short2`, `Easing.standard`).
- Nuove durate e curve dai token di §7b (mai `Duration(milliseconds:)` a
  mano); §7b si aggiorna con A, C e D.
- Test: test dei widget per le forme dello scorrimento, per il rettangolo di
  partenza e per "Riduci movimento"; le animazioni vere le prova Davide sul
  simulatore.
- Il gesto "trascina dal bordo per tornare" resta ovunque tranne nel
  passaggio "I miei viaggi → viaggio" (A) e nei moduli aperti dal FAB (D),
  dove si torna con il pulsante indietro / chiudi (lì oggi i moduli sono
  già pagine a tutto schermo con la X).
- iPad: il viaggio ha la barra laterale; A si allarga fino a tutta la
  finestra. Il fade through vale anche per la barra laterale.
- Un link diretto (es. un invito, più avanti) apre il viaggio senza A: non
  c'è un riquadro da cui partire.
- Prestazioni: niente scatti sul simulatore; le animazioni non ricostruiscono
  le pagine a ogni fotogramma più del necessario.

## Approcci considerati
- **Transizioni proprie in go_router, senza pacchetti** (scelto): pieno
  controllo, funziona con le rotte che ci sono, il rettangolo di partenza si
  passa alla rotta.
- Pacchetto `animations` (`OpenContainer`, `SharedAxisTransition`,
  `FadeThroughTransition`): pronto, ma `OpenContainer` vuole il suo
  Navigator e non si sposa con `go_router`; in più è un pacchetto nuovo.
- Animazione B (shared axis) per tutte le pagine: scartata da Davide; si
  perderebbe il gesto di iOS.

## Non fa parte di questo progetto
- Rifare la grafica delle schermate oltre ai difetti di forma e movimento.
- Animazioni dentro le pagine (elenchi che compaiono, contatori, ecc.).
- Android (il fade through e i container transform andranno bene anche lì).

## Lasciato a chi costruisce
- Come portare il rettangolo del riquadro toccato alla rotta (es. `extra` di
  go_router o un registro per id del viaggio) e cosa fare se manca.
- La struttura del fade through con `StatefulShellRoute.indexedStack`
  (es. `navigatorContainerBuilder` / un `AnimatedSwitcher` sopra il ramo
  attivo) purché ogni scheda tenga il suo stato e la sua pila.
- Come far scorrere il riquadro intero dentro `ListBlock` (es. spostare il
  colore del blocco dentro il `Dismissible` e dare allo sfondo la stessa
  `BorderRadius` di `ListBlock.borderRadiusFor`).
