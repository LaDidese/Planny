// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Italian (`it`).
class AppLocalizationsIt extends AppLocalizations {
  AppLocalizationsIt([String locale = 'it']) : super(locale);

  @override
  String get appTitle => 'Planny';

  @override
  String get tripsTitle => 'I miei viaggi';

  @override
  String get tripsEmpty =>
      'Nessun viaggio, per ora.\nCreane uno o entra con un codice.';

  @override
  String get tripsNew => 'Nuovo viaggio';

  @override
  String tripsLoadError(String error) {
    return 'Impossibile caricare i viaggi: $error';
  }

  @override
  String tripDates(String start, String end) {
    return '$start – $end';
  }

  @override
  String get tripNotFound => 'Viaggio non trovato';

  @override
  String get tripsUpcoming => 'In arrivo';

  @override
  String get tripsPast => 'Passati';

  @override
  String tripsArchived(int count) {
    return 'Archiviati ($count)';
  }

  @override
  String tripStatusOngoing(int day) {
    return 'In corso · giorno $day';
  }

  @override
  String get tripStatusTomorrow => 'Domani';

  @override
  String tripStatusInDays(int count) {
    return 'Fra $count giorni';
  }

  @override
  String tripLengthDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count giorni',
      one: '1 giorno',
    );
    return '$_temp0';
  }

  @override
  String nightsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count notti',
      one: '1 notte',
      zero: 'in giornata',
    );
    return '$_temp0';
  }

  @override
  String get tripFormTitle => 'Nuovo viaggio';

  @override
  String get tripFormName => 'Nome del viaggio';

  @override
  String get tripFormNameHint => 'es. Giappone 2027';

  @override
  String get tripFormDestination => 'Destinazione';

  @override
  String get tripFormDestinationHint => 'es. Tokyo, Kyoto, Osaka';

  @override
  String get tripFormDates => 'Date';

  @override
  String get tripFormDatesPick => 'Scegli le date';

  @override
  String get tripFormTimeZone => 'Fuso orario del viaggio';

  @override
  String get tripFormCurrency => 'Valuta di riferimento';

  @override
  String get tripFormSave => 'Salva';

  @override
  String get tripFormRequired => 'Campo obbligatorio';

  @override
  String get tripFormDatesRequired => 'Scegli le date del viaggio';

  @override
  String tripFormSaveError(String error) {
    return 'Salvataggio non riuscito: $error';
  }

  @override
  String get tabToday => 'Oggi';

  @override
  String get tabItinerary => 'Itinerario';

  @override
  String get tabChecklist => 'Checklist';

  @override
  String get tabExpenses => 'Spese';

  @override
  String get tabMore => 'Altro';

  @override
  String get moreDocuments => 'Documenti';

  @override
  String get moreProposals => 'Proposte';

  @override
  String get moreTripSettings => 'Impostazioni del viaggio';

  @override
  String get tripSettingsEdit => 'Modifica viaggio';

  @override
  String get tripSettingsArchive => 'Archivia viaggio';

  @override
  String get tripSettingsUnarchive => 'Ripristina viaggio';

  @override
  String get tripSettingsDelete => 'Elimina viaggio';

  @override
  String get tripFormEditTitle => 'Modifica viaggio';

  @override
  String get tripFormCurrencyLocked =>
      'Ci sono già delle spese: la valuta del viaggio non si può cambiare';

  @override
  String get tripOutsideTitle => 'Fuori dalle date';

  @override
  String tripOutsideMessage(int count, String list) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$list restano salvate ma fuori dalle date del viaggio.',
      one: '$list resta salvata ma fuori dalle date del viaggio.',
    );
    return '$_temp0';
  }

  @override
  String tripOutsideStops(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count tappe',
      one: '1 tappa',
    );
    return '$_temp0';
  }

  @override
  String tripOutsideItems(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count voci',
      one: '1 voce',
    );
    return '$_temp0';
  }

  @override
  String tripOutsideExpenses(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count spese',
      one: '1 spesa',
    );
    return '$_temp0';
  }

  @override
  String tripDocumentsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count documenti',
      one: '1 documento',
    );
    return '$_temp0';
  }

  @override
  String get tripArchived => 'Viaggio archiviato';

  @override
  String get tripUnarchived => 'Viaggio ripristinato';

  @override
  String get tripDeleted => 'Viaggio eliminato';

  @override
  String get tripDeleteTitle => 'Eliminare il viaggio?';

  @override
  String tripDeleteContents(int count, String list) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Si cancellano anche $list.',
      one: 'Si cancella anche $list.',
    );
    return '$_temp0';
  }

  @override
  String tripDeleteContentsReceipts(int count, String list) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Si cancellano anche $list, con gli scontrini.',
      one: 'Si cancella anche $list, con lo scontrino.',
    );
    return '$_temp0';
  }

  @override
  String get tripDeleteWarning =>
      'Non si può annullare. Se vuoi solo toglierlo dall\'elenco, archivialo.';

  @override
  String get listAnd => 'e';

  @override
  String get comingSoon => 'In arrivo nei prossimi passi';

  @override
  String get itineraryOpenTicket => 'Apri il biglietto';

  @override
  String get itineraryStops => 'Tappe';

  @override
  String get itineraryNewItem => 'Nuova voce';

  @override
  String get itineraryNoStop => 'Senza tappa';

  @override
  String get itineraryUntimed => 'Da fare in giornata';

  @override
  String get itineraryDayEmpty => 'Nessun programma';

  @override
  String get itineraryToday => 'Oggi';

  @override
  String get itineraryGoToToday => 'Vai a oggi';

  @override
  String get itineraryGoToDay => 'Vai al giorno';

  @override
  String get itineraryMap => 'Mappa del viaggio';

  @override
  String get tripMapTitle => 'Mappa del viaggio';

  @override
  String get tripMapCenter => 'Centra sulle tappe';

  @override
  String get tripMapDays => 'Giorni';

  @override
  String get tripMapEmpty =>
      'Aggiungi la posizione alle tappe per vederle sulla mappa';

  @override
  String tripMapMissing(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count tappe senza posizione',
      one: '1 tappa senza posizione',
    );
    return '$_temp0';
  }

  @override
  String get tripMapLoadError => 'Impossibile caricare le tappe';

  @override
  String itineraryDayTitle(int number) {
    return 'Giorno $number';
  }

  @override
  String itineraryDayOf(int number, int total) {
    return 'Giorno $number di $total';
  }

  @override
  String itineraryItemsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count voci',
      one: '1 voce',
    );
    return '$_temp0';
  }

  @override
  String itineraryMoreItems(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '+$count altre',
      one: '+1 altra',
    );
    return '$_temp0';
  }

  @override
  String get itineraryPrevDay => 'Giorno precedente';

  @override
  String get itineraryNextDay => 'Giorno successivo';

  @override
  String get itineraryDayEmptyHint =>
      'Aggiungi la prima voce di questo giorno con il pulsante qui sotto.';

  @override
  String get itineraryOutOfRange => 'Fuori dalle date del viaggio';

  @override
  String get formSave => 'Salva';

  @override
  String get formDelete => 'Elimina';

  @override
  String get formCancel => 'Annulla';

  @override
  String get formTextTooLong => 'Testo troppo lungo';

  @override
  String get itemFormNewTitle => 'Nuova voce';

  @override
  String get itemFormEditTitle => 'Modifica voce';

  @override
  String get itemFormTitle => 'Titolo';

  @override
  String get itemFormKind => 'Tipo';

  @override
  String get itemKindActivity => 'Attività';

  @override
  String get itemKindTransport => 'Trasporto';

  @override
  String get itemKindStay => 'Pernottamento';

  @override
  String get itemFormDate => 'Giorno';

  @override
  String get itemFormTime => 'Orario';

  @override
  String get itemFormNoTime => 'Nessun orario (da fare in giornata)';

  @override
  String get itemFormRemoveTime => 'Togli l\'orario';

  @override
  String get itemFormPlace => 'Luogo o indirizzo';

  @override
  String get itemFormNotes => 'Note';

  @override
  String get itemDeleteConfirm => 'Eliminare questa voce?';

  @override
  String get stopsTitle => 'Tappe';

  @override
  String get stopsEmpty =>
      'Nessuna tappa.\nAggiungi le città o le zone del viaggio.';

  @override
  String get stopsNew => 'Nuova tappa';

  @override
  String get stopsCoverageTitle => 'Copertura del viaggio';

  @override
  String get stopsCoverageAll => 'Tutti i giorni hanno una tappa.';

  @override
  String stopsCoverageMissing(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count giorni senza tappa.',
      one: '1 giorno senza tappa.',
    );
    return '$_temp0';
  }

  @override
  String get stopsCoverageNote =>
      'Nei giorni di trasferimento conta la tappa d\'arrivo.';

  @override
  String get stopFormNewTitle => 'Nuova tappa';

  @override
  String get stopFormEditTitle => 'Modifica tappa';

  @override
  String get stopFormName => 'Nome della tappa';

  @override
  String get stopFormNameHint => 'es. Firenze';

  @override
  String get stopFormDates => 'Arrivo e partenza';

  @override
  String get stopFormDatesPick => 'Scegli le date';

  @override
  String get stopFormDatesRequired => 'Scegli le date della tappa';

  @override
  String get stopFormNotes => 'Note';

  @override
  String stopFormOverlap(String name) {
    return 'Le date si sovrappongono alla tappa «$name»';
  }

  @override
  String get stopDeleteConfirm =>
      'Eliminare questa tappa? Le voci dell\'itinerario restano.';

  @override
  String get mapPickerTitle => 'Scegli sulla mappa';

  @override
  String get mapPickerHint => 'Tocca la mappa per mettere il segnaposto';

  @override
  String get mapPickerConfirm => 'Usa questo punto';

  @override
  String get mapUnavailableOffline => 'Mappa non disponibile offline';

  @override
  String get stopLocationMissing => 'Posizione da aggiungere';

  @override
  String get stopLocationPickOnMap => 'Scegli sulla mappa';

  @override
  String get stopLocationRemove => 'Rimuovi posizione';

  @override
  String get placeSearchUnavailable =>
      'Ricerca non disponibile: puoi salvare la tappa e aggiungere la posizione più tardi';

  @override
  String get placeSearchNoResults => 'Nessun luogo trovato';

  @override
  String placeSearchExplicit(String text) {
    return 'Cerca «$text»';
  }

  @override
  String get checklistCategoryPreparation => 'Preparazione viaggio';

  @override
  String get checklistCategoryDuring => 'Durante il viaggio';

  @override
  String get checklistItemNew => 'Nuova voce';

  @override
  String get checklistItemEdit => 'Modifica voce';

  @override
  String get checklistItemNotFound => 'Questa voce non esiste più';

  @override
  String get checklistItemTitle => 'Cosa';

  @override
  String get checklistItemCategory => 'Categoria';

  @override
  String get checklistItemDueDate => 'Scadenza';

  @override
  String get checklistItemNoDueDate => 'Nessuna scadenza';

  @override
  String get checklistItemDelete => 'Elimina';

  @override
  String get checklistDueToday => 'Oggi';

  @override
  String get checklistDueTomorrow => 'Domani';

  @override
  String get checklistDueNextWeek => 'Tra una settimana';

  @override
  String get checklistDuePick => 'Scegli…';

  @override
  String get checklistDueNone => 'Nessuna';

  @override
  String checklistProgress(int done, int total) {
    return '$done/$total';
  }

  @override
  String get checklistAddItemHere => 'Aggiungi voce qui';

  @override
  String get checklistQuickAdd => 'Aggiungi voce';

  @override
  String get checklistQuickAddHint => 'Nuova voce, poi Invio';

  @override
  String get checklistCategoryEmpty => 'Nessuna voce';

  @override
  String checklistDueDate(String date) {
    return 'entro $date';
  }

  @override
  String checklistCompletedGroup(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Completate ($count)',
      one: 'Completata (1)',
    );
    return '$_temp0';
  }

  @override
  String checklistItemCompletedSnack(String title) {
    return '«$title» completata';
  }

  @override
  String checklistItemDeletedSnack(String title) {
    return '«$title» eliminata';
  }

  @override
  String get checklistCollapse => 'Chiudi la categoria';

  @override
  String get checklistExpand => 'Apri la categoria';

  @override
  String get checklistSortByDue => 'Ordina per scadenza';

  @override
  String get checklistSortManual => 'Ordine manuale';

  @override
  String get checklistSortModeDue => 'per scadenza';

  @override
  String get checklistSortModeManual => 'manuale';

  @override
  String get documentsEmpty =>
      'Nessun documento. Aggiungi biglietti, prenotazioni e altri documenti: restano nel telefono e si aprono anche senza internet.';

  @override
  String get documentsAdd => 'Aggiungi documento';

  @override
  String get documentSourceFile => 'Da File';

  @override
  String get documentSourcePhoto => 'Da Foto';

  @override
  String get documentNew => 'Nuovo documento';

  @override
  String get documentEdit => 'Modifica documento';

  @override
  String get documentTitle => 'Titolo';

  @override
  String get documentPhotoTitle => 'Immagine';

  @override
  String get documentItem => 'Voce collegata';

  @override
  String get documentItemNone => 'Nessuna';

  @override
  String get documentChecklistItem => 'Voce della checklist';

  @override
  String documentItemDay(int number, String title) {
    return 'Giorno $number · $title';
  }

  @override
  String documentItemOtherDay(String date, String title) {
    return '$date · $title';
  }

  @override
  String documentDayHeader(int number, String date) {
    return 'Giorno $number · $date';
  }

  @override
  String get documentReplaceFile => 'Sostituisci file';

  @override
  String get documentFileReplaced => 'File sostituito';

  @override
  String get documentDelete => 'Elimina';

  @override
  String get documentDeleteConfirm =>
      'Eliminare questo documento? Il file viene tolto dal telefono.';

  @override
  String get documentNotFound => 'Questo documento non esiste più';

  @override
  String get documentNoFile => 'Nessun file scelto';

  @override
  String get documentUnsupported =>
      'Formato non accettato: scegli un PDF o un\'immagine (PNG, JPG, HEIC, WebP).';

  @override
  String get documentTooLarge => 'Il file è troppo grande: il massimo è 50 MB.';

  @override
  String get documentShowQr => 'Mostra QR';

  @override
  String get documentEditAction => 'Modifica';

  @override
  String get documentFileMissing => 'Impossibile aprire il file';

  @override
  String get documentKindPdf => 'PDF';

  @override
  String get documentKindImage => 'Immagine';

  @override
  String get documentSourceTrip => 'Già nel viaggio';

  @override
  String get itemDocuments => 'Documenti';

  @override
  String get itemDocumentsAttach => 'Allega documento';

  @override
  String get itemDocumentsUnlink => 'Scollega';

  @override
  String get itemDocumentsChoose => 'Quale documento?';

  @override
  String get itemDocumentsPickFromTrip => 'Documenti del viaggio';

  @override
  String get itemDocumentsNoneInTrip =>
      'Nessun altro documento nel viaggio. Aggiungilo da File o da Foto.';

  @override
  String get checklistAttach => 'Allega';

  @override
  String get checklistOpenDocuments => 'Documenti allegati';

  @override
  String documentChecklistPlace(String title) {
    return 'Checklist · $title';
  }

  @override
  String get radarTitle => 'Radar pioggia';

  @override
  String radarTitleAt(String time) {
    return 'Radar pioggia · $time';
  }

  @override
  String get radarAddPosition => 'Aggiungi la posizione della tappa';

  @override
  String get radarUnavailable => 'Radar non disponibile';

  @override
  String get radarUnavailableOffline => 'Radar non disponibile offline';

  @override
  String get radarPlay => 'Riproduci';

  @override
  String get radarPause => 'Pausa';

  @override
  String get radarPastLabel => '−2 h';

  @override
  String get radarNowLabel => 'adesso';

  @override
  String get radarOpenWindy => 'Apri in Windy';

  @override
  String get radarMapCredits => '© OpenFreeMap © OpenStreetMap';

  @override
  String todayHeaderLine(String date, String status) {
    return '$date · $status';
  }

  @override
  String todayDaysLeft(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Mancano $count giorni',
      one: 'Manca 1 giorno',
    );
    return '$_temp0';
  }

  @override
  String get todayTripOver => 'Viaggio concluso';

  @override
  String todayNowLabel(String time) {
    return 'ADESSO · $time';
  }

  @override
  String todayNextLabel(String time) {
    return 'PROSSIMO · $time';
  }

  @override
  String get todayDirections => 'Indicazioni';

  @override
  String get todayLater => 'Dopo';

  @override
  String get todayInTheDay => 'In giornata';

  @override
  String get todayTicket => 'Biglietto';

  @override
  String get todayNothingPlanned => 'Niente in programma oggi';

  @override
  String get todayAddItem => 'Aggiungi una voce';

  @override
  String get todayTodos => 'Da fare oggi';

  @override
  String get todayEmpty => 'Niente per oggi';

  @override
  String get todayEmptyHint =>
      'Qui compaiono le voci dell\'itinerario e della checklist di oggi.';

  @override
  String get receiptTitle => 'Scontrino';

  @override
  String get receiptUnavailable => 'Scontrino non disponibile';

  @override
  String get expensesNew => 'Nuova spesa';

  @override
  String get expensesEdit => 'Modifica spesa';

  @override
  String get expensesTotal => 'Totale';

  @override
  String get expensesToday => 'Oggi';

  @override
  String get expensesEmpty => 'Nessuna spesa';

  @override
  String get expensesEmptyHint => 'Tocca Nuova spesa per aggiungerne una';

  @override
  String get expenseCategoryFood => 'Cibo';

  @override
  String get expenseCategoryTransport => 'Trasporti';

  @override
  String get expenseCategoryLodging => 'Alloggio';

  @override
  String get expenseCategoryActivities => 'Attività';

  @override
  String get expenseCategoryShopping => 'Acquisti';

  @override
  String get expenseCategoryOther => 'Altro';

  @override
  String expensePercent(String category, int percent) {
    return '$category $percent%';
  }

  @override
  String get expenseAmount => 'Importo';

  @override
  String get expenseAmountInvalid => 'Scrivi un importo valido';

  @override
  String expenseCurrency(String code) {
    return 'Valuta $code';
  }

  @override
  String get expenseCategory => 'Categoria';

  @override
  String get expenseCategoryRequired => 'Scegli una categoria';

  @override
  String get expenseDate => 'Data';

  @override
  String get expenseNote => 'Nota';

  @override
  String get expenseReceiptAttach => 'Allega scontrino';

  @override
  String get expenseReceiptOpen => 'Apri';

  @override
  String get expenseReceiptReplace => 'Sostituisci';

  @override
  String get expenseReceiptRemove => 'Togli';

  @override
  String expenseConverted(String amount) {
    return '≈ $amount';
  }

  @override
  String get expenseRateLoading => 'Cerco il cambio…';

  @override
  String expenseRateLine(String from, String rate, String to) {
    return '1 $from = $rate $to';
  }

  @override
  String expenseRateEcb(String date) {
    return 'BCE $date';
  }

  @override
  String expenseRateMarket(String date) {
    return 'mercato $date';
  }

  @override
  String get expenseRateFresh => 'aggiornato';

  @override
  String get expenseRateSaved => 'ultimo salvato';

  @override
  String get expenseRateManual => 'manuale';

  @override
  String get expenseRateFix => 'Correggi';

  @override
  String get expenseRateMissing =>
      'Nessun cambio disponibile offline: scrivilo tu';

  @override
  String get expenseRateWrite => 'Scrivi cambio';

  @override
  String get expenseRateRequired => 'Serve un cambio';

  @override
  String get expenseRateDialogTitle => 'Cambio';

  @override
  String expenseRateDialogLabel(String from, String to) {
    return '1 $from in $to';
  }

  @override
  String get expenseRateInvalid => 'Scrivi un numero maggiore di zero';

  @override
  String get expenseRateUse => 'Usa';

  @override
  String get expenseRateSwap => 'Inverti';

  @override
  String get expenseRateRefresh => 'Aggiorna cambio';

  @override
  String get expenseRateOffline => 'Nessuna connessione: riprova più tardi';

  @override
  String get expenseRateProvisional => 'Cambio provvisorio';

  @override
  String expenseRatePreview(String amount, String converted) {
    return '$amount ≈ $converted';
  }

  @override
  String get expenseDelete => 'Elimina spesa';

  @override
  String get expenseDeleteConfirm => 'Eliminare questa spesa?';

  @override
  String get expenseNotFound => 'Questa spesa non esiste più';

  @override
  String get expensePayer => 'Pagato da';

  @override
  String get expenseSplit => 'Diviso tra';

  @override
  String get expensePayerNone => 'Nessuno';

  @override
  String expensePayerYou(String name) {
    return '$name (tu)';
  }

  @override
  String splitAllEqual(int count) {
    return 'Tutti ($count) · in parti uguali';
  }

  @override
  String splitAllShares(int count) {
    return 'Tutti ($count) · per quote';
  }

  @override
  String splitAllAmounts(int count) {
    return 'Tutti ($count) · importi diversi';
  }

  @override
  String splitSomeEqual(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count persone',
      one: '1 persona',
    );
    return '$_temp0 · in parti uguali';
  }

  @override
  String splitSomeShares(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count persone',
      one: '1 persona',
    );
    return '$_temp0 · per quote';
  }

  @override
  String splitSomeAmounts(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count persone',
      one: '1 persona',
    );
    return '$_temp0 · importi diversi';
  }

  @override
  String get splitNeedsFixing => 'Divisione da sistemare';

  @override
  String get splitModeEqual => 'Parti uguali';

  @override
  String get splitModeShares => 'Quote';

  @override
  String get splitModeAmounts => 'Importi diversi';

  @override
  String splitLeft(String amount) {
    return 'Restano $amount';
  }

  @override
  String splitOver(String amount) {
    return 'Troppo di $amount';
  }

  @override
  String splitSharesMore(String name) {
    return 'Una quota in più a $name';
  }

  @override
  String splitSharesLess(String name) {
    return 'Una quota in meno a $name';
  }

  @override
  String splitAmountOf(String name) {
    return 'Importo di $name';
  }

  @override
  String get splitDone => 'Fatto';

  @override
  String get exMember => 'Ex membro';

  @override
  String get balancesTitle => 'Saldi';

  @override
  String get balancesSeeTransfers => 'Vedi chi dà a chi';

  @override
  String balancesNeedsFixing(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count spese da sistemare: non contano',
      one: '1 spesa da sistemare: non conta',
    );
    return '$_temp0';
  }

  @override
  String balancesOwnShare(String amount) {
    return 'La tua parte del viaggio: $amount';
  }

  @override
  String balancesYouOwe(String amount) {
    return 'Devi $amount';
  }

  @override
  String balancesYouAreOwed(String amount) {
    return 'Ti devono $amount';
  }

  @override
  String get balancesYouEven => 'Sei pari';

  @override
  String balanceSemanticsGets(String name, String amount) {
    return '$name riceve $amount';
  }

  @override
  String balanceSemanticsGives(String name, String amount) {
    return '$name dà $amount';
  }

  @override
  String balanceSemanticsEven(String name) {
    return '$name è pari';
  }

  @override
  String transferSemantics(String from, String to, String amount) {
    return '$from dà a $to $amount';
  }

  @override
  String get balancesTransfers => 'Chi dà a chi';

  @override
  String get balancesMarkSettled => 'Segna come rimborsato';

  @override
  String get balancesEven => 'Siete pari';

  @override
  String balancesTransfer(String from, String to) {
    return '$from → $to';
  }

  @override
  String balancesSettleMax(String amount) {
    return 'Al massimo $amount';
  }

  @override
  String get expensesFilterNeedsFixing => 'Da sistemare';

  @override
  String expensePaidBy(String name) {
    return 'Pagato da $name';
  }

  @override
  String involvementLent(String amount) {
    return 'Hai prestato $amount';
  }

  @override
  String involvementOwes(String amount) {
    return 'Devi $amount';
  }

  @override
  String involvementGave(String amount) {
    return 'Hai dato $amount';
  }

  @override
  String involvementReceived(String amount) {
    return 'Hai ricevuto $amount';
  }

  @override
  String settlementTitle(String from, String to) {
    return '$from → $to · rimborso';
  }

  @override
  String get settlementEdit => 'Rimborso';

  @override
  String get settlementFrom => 'Chi dà';

  @override
  String get settlementTo => 'Chi riceve';

  @override
  String get settlementSamePerson =>
      'Chi dà e chi riceve devono essere diversi';

  @override
  String get settlementDelete => 'Elimina rimborso';

  @override
  String get settlementDeleteConfirm => 'Eliminare questo rimborso?';

  @override
  String get currencyPickerSearch => 'Cerca per nome o codice';

  @override
  String get currencyPickerSuggested => 'Suggerite';

  @override
  String get currencyPickerAll => 'Tutte le valute';

  @override
  String get currencyPickerMarket => 'cambio di mercato';

  @override
  String get accountTitle => 'Account';

  @override
  String get accountSignIn => 'Accedi';

  @override
  String get accountRegister => 'Registrati';

  @override
  String get accountCreate => 'Crea account';

  @override
  String get accountName => 'Nome';

  @override
  String get accountNameHelper => 'Come ti vedranno gli altri';

  @override
  String get accountNameRequired => 'Scrivi il tuo nome';

  @override
  String get accountEmail => 'Email';

  @override
  String get accountPassword => 'Password';

  @override
  String get accountPasswordHelper => 'Almeno 8 caratteri';

  @override
  String get accountPasswordRequired => 'Scrivi la password';

  @override
  String get accountForgot => 'Password dimenticata?';

  @override
  String get accountToRegister => 'Non hai un account? Registrati';

  @override
  String get accountToSignIn => 'Hai già un account? Accedi';

  @override
  String get accountSend => 'Invia';

  @override
  String get accountResetSent =>
      'Ti abbiamo mandato un\'email per reimpostare la password';

  @override
  String get accountIntro =>
      'Con un account potrai condividere i viaggi con altre persone. I viaggi restano su questo telefono anche senza.';

  @override
  String get accountErrorWrongCredentials => 'Email o password non corretti';

  @override
  String get accountErrorEmailInUse => 'Questa email è già registrata';

  @override
  String get accountErrorInvalidEmail => 'Email non valida';

  @override
  String get accountErrorWeakPassword =>
      'La password deve avere almeno 8 caratteri';

  @override
  String get accountErrorNetwork => 'Nessuna connessione: riprova più tardi';

  @override
  String get accountErrorTooMany => 'Troppi tentativi: riprova più tardi';

  @override
  String get accountErrorUnavailable =>
      'Account non disponibile su questa versione dell\'app';

  @override
  String get accountErrorUnknown => 'Qualcosa è andato storto: riprova';

  @override
  String get accountEditName => 'Modifica nome';

  @override
  String get accountSignOut => 'Esci';

  @override
  String get accountSignOutTitle => 'Uscire dall\'account?';

  @override
  String get accountTripsStay => 'I viaggi restano su questo telefono.';

  @override
  String get accountDelete => 'Elimina account';

  @override
  String get accountDeleteTitle => 'Eliminare l\'account?';

  @override
  String get accountDeleteMessage =>
      'L\'account sparisce e non si può recuperare.';

  @override
  String get accountDeletePassword => 'Scrivi la password per confermare';

  @override
  String get accountDeleted => 'Account eliminato';

  @override
  String get welcomeText =>
      'Itinerario, checklist, documenti e spese del viaggio, anche senza internet.';

  @override
  String get welcomeAccount =>
      'Con un account potrai condividere i viaggi con chi viaggia con te.';

  @override
  String get welcomeGuest => 'Continua come ospite';

  @override
  String get welcomeGuestHint => 'Potrai accedere più tardi da I miei viaggi.';

  @override
  String get accountAddName => 'Aggiungi il tuo nome';

  @override
  String get shareTrip => 'Condividi viaggio';

  @override
  String shareConfirmTitle(String title) {
    return 'Condividi «$title»?';
  }

  @override
  String get shareConfirmBody =>
      'Il viaggio andrà online e chi ha il codice potrà vederlo e modificarlo. I documenti personali restano solo su questo telefono.';

  @override
  String get shareConfirm => 'Condividi';

  @override
  String get shareNeedsAccount => 'Per condividere serve un account';

  @override
  String get shareNameTitle => 'Come ti chiami?';

  @override
  String get membersTitle => 'Membri';

  @override
  String get memberOrganizer => 'Organizzatore';

  @override
  String get memberRemove => 'Togli';

  @override
  String memberRemoveTooltip(String name) {
    return 'Togli $name';
  }

  @override
  String memberRemoveTitle(String name) {
    return 'Togliere $name?';
  }

  @override
  String get memberRemoveBody =>
      'Non potrà più vedere né modificare il viaggio. Potrà rientrare con un codice valido.';

  @override
  String memberRemovedNewCode(String name) {
    return 'Hai tolto $name. Con un nuovo codice non potrà rientrare';
  }

  @override
  String get inviteCodeTitle => 'Codice di invito';

  @override
  String get inviteCopy => 'Copia';

  @override
  String get inviteCopied => 'Codice copiato';

  @override
  String inviteValidUntil(String date) {
    return 'Vale fino al $date';
  }

  @override
  String get inviteNew => 'Nuovo codice';

  @override
  String get inviteNone => 'Nessun codice attivo';

  @override
  String get inviteExpired => 'Il codice è scaduto';

  @override
  String get joinTitle => 'Entra con un codice';

  @override
  String get joinIntro =>
      'Scrivi il codice di invito che ti ha mandato chi ha condiviso il viaggio.';

  @override
  String get joinCodeHelper => '8 caratteri';

  @override
  String get joinSubmit => 'Entra';

  @override
  String get joinInProgress => 'Ingresso in corso';

  @override
  String get joinInvalid => 'Codice non valido o scaduto';

  @override
  String get joinAlreadyMember => 'Sei già in questo viaggio';

  @override
  String get joinOtherAccount =>
      'Questo viaggio è già sul telefono con un altro account';

  @override
  String get joinNeedsNetwork => 'Serve la rete per entrare';

  @override
  String get joinNeedsAccount => 'Per entrare in un viaggio serve un account';

  @override
  String get accountOtherTripsWarning =>
      'Su questo telefono ci sono viaggi condivisi di un altro account: accedendo spariranno da qui.';

  @override
  String removedFromTrip(String title) {
    return 'Non fai più parte di «$title»';
  }

  @override
  String get syncShared => 'Condiviso';

  @override
  String get syncWaitingNetwork => 'In attesa di rete';

  @override
  String get syncPaused => 'In pausa: accedi per sincronizzare';

  @override
  String get syncError => 'Alcune modifiche non sono state inviate';

  @override
  String get syncErrorHint => 'Controlla data e ora del telefono';

  @override
  String get leaveTrip => 'Esci dal viaggio';

  @override
  String leaveTripTitle(String title) {
    return 'Uscire da «$title»?';
  }

  @override
  String get leaveTripBody =>
      'Il viaggio sparisce da questo telefono, con i tuoi documenti personali. Le modifiche già inviate restano agli altri. Potrai rientrare con un codice di invito.';

  @override
  String get leaveTripConfirm => 'Esci';

  @override
  String leaveOwesGroup(String amount) {
    return 'Devi ancora $amount al gruppo';
  }

  @override
  String leaveGroupOwesYou(String amount) {
    return 'Il gruppo ti deve ancora $amount';
  }

  @override
  String memberOwesGroup(String name, String amount) {
    return '$name deve ancora $amount al gruppo';
  }

  @override
  String groupOwesMember(String name, String amount) {
    return 'Il gruppo deve ancora $amount a $name';
  }

  @override
  String get leaveTripDone => 'Sei uscito dal viaggio';

  @override
  String get leaveTripNeedsNetwork => 'Serve la rete per uscire dal viaggio';

  @override
  String get leaveTripNeedsAccount =>
      'Per uscire dal viaggio accedi con il tuo account';

  @override
  String get tripDeleteShared =>
      'Il viaggio sparisce anche per gli altri membri.';

  @override
  String get documentShared => 'Visibile a tutti';

  @override
  String get documentSharedHint =>
      'Gli altri membri vedranno titolo e dettagli; il file resta sul tuo telefono';

  @override
  String fileElsewhere(String name) {
    return 'File sul telefono di $name';
  }

  @override
  String get fileElsewhereUnknown => 'File sul telefono di un altro membro';
}
