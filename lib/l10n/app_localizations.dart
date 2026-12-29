import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:intl/intl.dart' as intl;

import 'app_localizations_it.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        ...GlobalMaterialLocalizations.delegates,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[Locale('it')];

  /// No description provided for @appTitle.
  ///
  /// In it, this message translates to:
  /// **'Planny'**
  String get appTitle;

  /// No description provided for @tripsTitle.
  ///
  /// In it, this message translates to:
  /// **'I miei viaggi'**
  String get tripsTitle;

  /// No description provided for @tripsEmpty.
  ///
  /// In it, this message translates to:
  /// **'Nessun viaggio, per ora.\nCreane uno o entra con un codice.'**
  String get tripsEmpty;

  /// No description provided for @tripsNew.
  ///
  /// In it, this message translates to:
  /// **'Nuovo viaggio'**
  String get tripsNew;

  /// No description provided for @tripsLoadError.
  ///
  /// In it, this message translates to:
  /// **'Impossibile caricare i viaggi: {error}'**
  String tripsLoadError(String error);

  /// Intervallo di date di un viaggio, es. 1 apr 2027 – 15 apr 2027
  ///
  /// In it, this message translates to:
  /// **'{start} – {end}'**
  String tripDates(String start, String end);

  /// No description provided for @tripNotFound.
  ///
  /// In it, this message translates to:
  /// **'Viaggio non trovato'**
  String get tripNotFound;

  /// No description provided for @tripsUpcoming.
  ///
  /// In it, this message translates to:
  /// **'In arrivo'**
  String get tripsUpcoming;

  /// No description provided for @tripsPast.
  ///
  /// In it, this message translates to:
  /// **'Passati'**
  String get tripsPast;

  /// No description provided for @tripsArchived.
  ///
  /// In it, this message translates to:
  /// **'Archiviati ({count})'**
  String tripsArchived(int count);

  /// No description provided for @tripStatusOngoing.
  ///
  /// In it, this message translates to:
  /// **'In corso · giorno {day}'**
  String tripStatusOngoing(int day);

  /// No description provided for @tripStatusTomorrow.
  ///
  /// In it, this message translates to:
  /// **'Domani'**
  String get tripStatusTomorrow;

  /// No description provided for @tripStatusInDays.
  ///
  /// In it, this message translates to:
  /// **'Fra {count} giorni'**
  String tripStatusInDays(int count);

  /// No description provided for @tripLengthDays.
  ///
  /// In it, this message translates to:
  /// **'{count, plural, =1{1 giorno} other{{count} giorni}}'**
  String tripLengthDays(int count);

  /// No description provided for @nightsCount.
  ///
  /// In it, this message translates to:
  /// **'{count, plural, =0{in giornata} =1{1 notte} other{{count} notti}}'**
  String nightsCount(int count);

  /// No description provided for @tripFormTitle.
  ///
  /// In it, this message translates to:
  /// **'Nuovo viaggio'**
  String get tripFormTitle;

  /// No description provided for @tripFormName.
  ///
  /// In it, this message translates to:
  /// **'Nome del viaggio'**
  String get tripFormName;

  /// No description provided for @tripFormNameHint.
  ///
  /// In it, this message translates to:
  /// **'es. Giappone 2027'**
  String get tripFormNameHint;

  /// No description provided for @tripFormDestination.
  ///
  /// In it, this message translates to:
  /// **'Destinazione'**
  String get tripFormDestination;

  /// No description provided for @tripFormDestinationHint.
  ///
  /// In it, this message translates to:
  /// **'es. Tokyo, Kyoto, Osaka'**
  String get tripFormDestinationHint;

  /// No description provided for @tripFormDates.
  ///
  /// In it, this message translates to:
  /// **'Date'**
  String get tripFormDates;

  /// No description provided for @tripFormDatesPick.
  ///
  /// In it, this message translates to:
  /// **'Scegli le date'**
  String get tripFormDatesPick;

  /// No description provided for @tripFormTimeZone.
  ///
  /// In it, this message translates to:
  /// **'Fuso orario del viaggio'**
  String get tripFormTimeZone;

  /// No description provided for @tripFormCurrency.
  ///
  /// In it, this message translates to:
  /// **'Valuta di riferimento'**
  String get tripFormCurrency;

  /// No description provided for @tripFormSave.
  ///
  /// In it, this message translates to:
  /// **'Salva'**
  String get tripFormSave;

  /// No description provided for @tripFormRequired.
  ///
  /// In it, this message translates to:
  /// **'Campo obbligatorio'**
  String get tripFormRequired;

  /// No description provided for @tripFormDatesRequired.
  ///
  /// In it, this message translates to:
  /// **'Scegli le date del viaggio'**
  String get tripFormDatesRequired;

  /// No description provided for @tripFormSaveError.
  ///
  /// In it, this message translates to:
  /// **'Salvataggio non riuscito: {error}'**
  String tripFormSaveError(String error);

  /// No description provided for @tabToday.
  ///
  /// In it, this message translates to:
  /// **'Oggi'**
  String get tabToday;

  /// No description provided for @tabItinerary.
  ///
  /// In it, this message translates to:
  /// **'Itinerario'**
  String get tabItinerary;

  /// No description provided for @tabChecklist.
  ///
  /// In it, this message translates to:
  /// **'Checklist'**
  String get tabChecklist;

  /// No description provided for @tabExpenses.
  ///
  /// In it, this message translates to:
  /// **'Spese'**
  String get tabExpenses;

  /// No description provided for @tabMore.
  ///
  /// In it, this message translates to:
  /// **'Altro'**
  String get tabMore;

  /// No description provided for @moreDocuments.
  ///
  /// In it, this message translates to:
  /// **'Documenti'**
  String get moreDocuments;

  /// No description provided for @moreProposals.
  ///
  /// In it, this message translates to:
  /// **'Proposte'**
  String get moreProposals;

  /// No description provided for @moreTripSettings.
  ///
  /// In it, this message translates to:
  /// **'Impostazioni del viaggio'**
  String get moreTripSettings;

  /// No description provided for @tripSettingsEdit.
  ///
  /// In it, this message translates to:
  /// **'Modifica viaggio'**
  String get tripSettingsEdit;

  /// No description provided for @tripSettingsArchive.
  ///
  /// In it, this message translates to:
  /// **'Archivia viaggio'**
  String get tripSettingsArchive;

  /// No description provided for @tripSettingsUnarchive.
  ///
  /// In it, this message translates to:
  /// **'Ripristina viaggio'**
  String get tripSettingsUnarchive;

  /// No description provided for @tripSettingsDelete.
  ///
  /// In it, this message translates to:
  /// **'Elimina viaggio'**
  String get tripSettingsDelete;

  /// No description provided for @tripFormEditTitle.
  ///
  /// In it, this message translates to:
  /// **'Modifica viaggio'**
  String get tripFormEditTitle;

  /// No description provided for @tripFormCurrencyLocked.
  ///
  /// In it, this message translates to:
  /// **'Ci sono già delle spese: la valuta del viaggio non si può cambiare'**
  String get tripFormCurrencyLocked;

  /// No description provided for @tripOutsideTitle.
  ///
  /// In it, this message translates to:
  /// **'Fuori dalle date'**
  String get tripOutsideTitle;

  /// No description provided for @tripOutsideMessage.
  ///
  /// In it, this message translates to:
  /// **'{count, plural, =1{{list} resta salvata ma fuori dalle date del viaggio.} other{{list} restano salvate ma fuori dalle date del viaggio.}}'**
  String tripOutsideMessage(int count, String list);

  /// No description provided for @tripOutsideStops.
  ///
  /// In it, this message translates to:
  /// **'{count, plural, =1{1 tappa} other{{count} tappe}}'**
  String tripOutsideStops(int count);

  /// No description provided for @tripOutsideItems.
  ///
  /// In it, this message translates to:
  /// **'{count, plural, =1{1 voce} other{{count} voci}}'**
  String tripOutsideItems(int count);

  /// No description provided for @tripOutsideExpenses.
  ///
  /// In it, this message translates to:
  /// **'{count, plural, =1{1 spesa} other{{count} spese}}'**
  String tripOutsideExpenses(int count);

  /// No description provided for @tripDocumentsCount.
  ///
  /// In it, this message translates to:
  /// **'{count, plural, =1{1 documento} other{{count} documenti}}'**
  String tripDocumentsCount(int count);

  /// No description provided for @tripArchived.
  ///
  /// In it, this message translates to:
  /// **'Viaggio archiviato'**
  String get tripArchived;

  /// No description provided for @tripUnarchived.
  ///
  /// In it, this message translates to:
  /// **'Viaggio ripristinato'**
  String get tripUnarchived;

  /// No description provided for @tripDeleted.
  ///
  /// In it, this message translates to:
  /// **'Viaggio eliminato'**
  String get tripDeleted;

  /// No description provided for @tripDeleteTitle.
  ///
  /// In it, this message translates to:
  /// **'Eliminare il viaggio?'**
  String get tripDeleteTitle;

  /// No description provided for @tripDeleteContents.
  ///
  /// In it, this message translates to:
  /// **'{count, plural, =1{Si cancella anche {list}.} other{Si cancellano anche {list}.}}'**
  String tripDeleteContents(int count, String list);

  /// No description provided for @tripDeleteContentsReceipts.
  ///
  /// In it, this message translates to:
  /// **'{count, plural, =1{Si cancella anche {list}, con lo scontrino.} other{Si cancellano anche {list}, con gli scontrini.}}'**
  String tripDeleteContentsReceipts(int count, String list);

  /// No description provided for @tripDeleteWarning.
  ///
  /// In it, this message translates to:
  /// **'Non si può annullare. Se vuoi solo toglierlo dall\'elenco, archivialo.'**
  String get tripDeleteWarning;

  /// No description provided for @listAnd.
  ///
  /// In it, this message translates to:
  /// **'e'**
  String get listAnd;

  /// No description provided for @comingSoon.
  ///
  /// In it, this message translates to:
  /// **'In arrivo nei prossimi passi'**
  String get comingSoon;

  /// No description provided for @itineraryOpenTicket.
  ///
  /// In it, this message translates to:
  /// **'Apri il biglietto'**
  String get itineraryOpenTicket;

  /// No description provided for @itineraryStops.
  ///
  /// In it, this message translates to:
  /// **'Tappe'**
  String get itineraryStops;

  /// No description provided for @itineraryNewItem.
  ///
  /// In it, this message translates to:
  /// **'Nuova voce'**
  String get itineraryNewItem;

  /// No description provided for @itineraryNoStop.
  ///
  /// In it, this message translates to:
  /// **'Senza tappa'**
  String get itineraryNoStop;

  /// No description provided for @itineraryUntimed.
  ///
  /// In it, this message translates to:
  /// **'Da fare in giornata'**
  String get itineraryUntimed;

  /// No description provided for @itineraryDayEmpty.
  ///
  /// In it, this message translates to:
  /// **'Nessun programma'**
  String get itineraryDayEmpty;

  /// No description provided for @itineraryToday.
  ///
  /// In it, this message translates to:
  /// **'Oggi'**
  String get itineraryToday;

  /// No description provided for @itineraryGoToToday.
  ///
  /// In it, this message translates to:
  /// **'Vai a oggi'**
  String get itineraryGoToToday;

  /// No description provided for @itineraryGoToDay.
  ///
  /// In it, this message translates to:
  /// **'Vai al giorno'**
  String get itineraryGoToDay;

  /// No description provided for @itineraryMap.
  ///
  /// In it, this message translates to:
  /// **'Mappa del viaggio'**
  String get itineraryMap;

  /// No description provided for @tripMapTitle.
  ///
  /// In it, this message translates to:
  /// **'Mappa del viaggio'**
  String get tripMapTitle;

  /// No description provided for @tripMapCenter.
  ///
  /// In it, this message translates to:
  /// **'Centra sulle tappe'**
  String get tripMapCenter;

  /// No description provided for @tripMapDays.
  ///
  /// In it, this message translates to:
  /// **'Giorni'**
  String get tripMapDays;

  /// No description provided for @tripMapEmpty.
  ///
  /// In it, this message translates to:
  /// **'Aggiungi la posizione alle tappe per vederle sulla mappa'**
  String get tripMapEmpty;

  /// No description provided for @tripMapMissing.
  ///
  /// In it, this message translates to:
  /// **'{count, plural, =1{1 tappa senza posizione} other{{count} tappe senza posizione}}'**
  String tripMapMissing(int count);

  /// No description provided for @tripMapLoadError.
  ///
  /// In it, this message translates to:
  /// **'Impossibile caricare le tappe'**
  String get tripMapLoadError;

  /// No description provided for @itineraryDayTitle.
  ///
  /// In it, this message translates to:
  /// **'Giorno {number}'**
  String itineraryDayTitle(int number);

  /// No description provided for @itineraryDayOf.
  ///
  /// In it, this message translates to:
  /// **'Giorno {number} di {total}'**
  String itineraryDayOf(int number, int total);

  /// No description provided for @itineraryItemsCount.
  ///
  /// In it, this message translates to:
  /// **'{count, plural, =1{1 voce} other{{count} voci}}'**
  String itineraryItemsCount(int count);

  /// No description provided for @itineraryMoreItems.
  ///
  /// In it, this message translates to:
  /// **'{count, plural, =1{+1 altra} other{+{count} altre}}'**
  String itineraryMoreItems(int count);

  /// No description provided for @itineraryPrevDay.
  ///
  /// In it, this message translates to:
  /// **'Giorno precedente'**
  String get itineraryPrevDay;

  /// No description provided for @itineraryNextDay.
  ///
  /// In it, this message translates to:
  /// **'Giorno successivo'**
  String get itineraryNextDay;

  /// No description provided for @itineraryDayEmptyHint.
  ///
  /// In it, this message translates to:
  /// **'Aggiungi la prima voce di questo giorno con il pulsante qui sotto.'**
  String get itineraryDayEmptyHint;

  /// No description provided for @itineraryOutOfRange.
  ///
  /// In it, this message translates to:
  /// **'Fuori dalle date del viaggio'**
  String get itineraryOutOfRange;

  /// No description provided for @formSave.
  ///
  /// In it, this message translates to:
  /// **'Salva'**
  String get formSave;

  /// No description provided for @formDelete.
  ///
  /// In it, this message translates to:
  /// **'Elimina'**
  String get formDelete;

  /// No description provided for @formCancel.
  ///
  /// In it, this message translates to:
  /// **'Annulla'**
  String get formCancel;

  /// No description provided for @formTextTooLong.
  ///
  /// In it, this message translates to:
  /// **'Testo troppo lungo'**
  String get formTextTooLong;

  /// No description provided for @itemFormNewTitle.
  ///
  /// In it, this message translates to:
  /// **'Nuova voce'**
  String get itemFormNewTitle;

  /// No description provided for @itemFormEditTitle.
  ///
  /// In it, this message translates to:
  /// **'Modifica voce'**
  String get itemFormEditTitle;

  /// No description provided for @itemFormTitle.
  ///
  /// In it, this message translates to:
  /// **'Titolo'**
  String get itemFormTitle;

  /// No description provided for @itemFormKind.
  ///
  /// In it, this message translates to:
  /// **'Tipo'**
  String get itemFormKind;

  /// No description provided for @itemKindActivity.
  ///
  /// In it, this message translates to:
  /// **'Attività'**
  String get itemKindActivity;

  /// No description provided for @itemKindTransport.
  ///
  /// In it, this message translates to:
  /// **'Trasporto'**
  String get itemKindTransport;

  /// No description provided for @itemKindStay.
  ///
  /// In it, this message translates to:
  /// **'Pernottamento'**
  String get itemKindStay;

  /// No description provided for @itemFormDate.
  ///
  /// In it, this message translates to:
  /// **'Giorno'**
  String get itemFormDate;

  /// No description provided for @itemFormTime.
  ///
  /// In it, this message translates to:
  /// **'Orario'**
  String get itemFormTime;

  /// No description provided for @itemFormNoTime.
  ///
  /// In it, this message translates to:
  /// **'Nessun orario (da fare in giornata)'**
  String get itemFormNoTime;

  /// No description provided for @itemFormRemoveTime.
  ///
  /// In it, this message translates to:
  /// **'Togli l\'orario'**
  String get itemFormRemoveTime;

  /// No description provided for @itemFormPlace.
  ///
  /// In it, this message translates to:
  /// **'Luogo o indirizzo'**
  String get itemFormPlace;

  /// No description provided for @itemFormNotes.
  ///
  /// In it, this message translates to:
  /// **'Note'**
  String get itemFormNotes;

  /// No description provided for @itemDeleteConfirm.
  ///
  /// In it, this message translates to:
  /// **'Eliminare questa voce?'**
  String get itemDeleteConfirm;

  /// No description provided for @stopsTitle.
  ///
  /// In it, this message translates to:
  /// **'Tappe'**
  String get stopsTitle;

  /// No description provided for @stopsEmpty.
  ///
  /// In it, this message translates to:
  /// **'Nessuna tappa.\nAggiungi le città o le zone del viaggio.'**
  String get stopsEmpty;

  /// No description provided for @stopsNew.
  ///
  /// In it, this message translates to:
  /// **'Nuova tappa'**
  String get stopsNew;

  /// No description provided for @stopsCoverageTitle.
  ///
  /// In it, this message translates to:
  /// **'Copertura del viaggio'**
  String get stopsCoverageTitle;

  /// No description provided for @stopsCoverageAll.
  ///
  /// In it, this message translates to:
  /// **'Tutti i giorni hanno una tappa.'**
  String get stopsCoverageAll;

  /// No description provided for @stopsCoverageMissing.
  ///
  /// In it, this message translates to:
  /// **'{count, plural, =1{1 giorno senza tappa.} other{{count} giorni senza tappa.}}'**
  String stopsCoverageMissing(int count);

  /// No description provided for @stopsCoverageNote.
  ///
  /// In it, this message translates to:
  /// **'Nei giorni di trasferimento conta la tappa d\'arrivo.'**
  String get stopsCoverageNote;

  /// No description provided for @stopFormNewTitle.
  ///
  /// In it, this message translates to:
  /// **'Nuova tappa'**
  String get stopFormNewTitle;

  /// No description provided for @stopFormEditTitle.
  ///
  /// In it, this message translates to:
  /// **'Modifica tappa'**
  String get stopFormEditTitle;

  /// No description provided for @stopFormName.
  ///
  /// In it, this message translates to:
  /// **'Nome della tappa'**
  String get stopFormName;

  /// No description provided for @stopFormNameHint.
  ///
  /// In it, this message translates to:
  /// **'es. Firenze'**
  String get stopFormNameHint;

  /// No description provided for @stopFormDates.
  ///
  /// In it, this message translates to:
  /// **'Arrivo e partenza'**
  String get stopFormDates;

  /// No description provided for @stopFormDatesPick.
  ///
  /// In it, this message translates to:
  /// **'Scegli le date'**
  String get stopFormDatesPick;

  /// No description provided for @stopFormDatesRequired.
  ///
  /// In it, this message translates to:
  /// **'Scegli le date della tappa'**
  String get stopFormDatesRequired;

  /// No description provided for @stopFormNotes.
  ///
  /// In it, this message translates to:
  /// **'Note'**
  String get stopFormNotes;

  /// No description provided for @stopFormOverlap.
  ///
  /// In it, this message translates to:
  /// **'Le date si sovrappongono alla tappa «{name}»'**
  String stopFormOverlap(String name);

  /// No description provided for @stopDeleteConfirm.
  ///
  /// In it, this message translates to:
  /// **'Eliminare questa tappa? Le voci dell\'itinerario restano.'**
  String get stopDeleteConfirm;

  /// No description provided for @mapPickerTitle.
  ///
  /// In it, this message translates to:
  /// **'Scegli sulla mappa'**
  String get mapPickerTitle;

  /// No description provided for @mapPickerHint.
  ///
  /// In it, this message translates to:
  /// **'Tocca la mappa per mettere il segnaposto'**
  String get mapPickerHint;

  /// No description provided for @mapPickerConfirm.
  ///
  /// In it, this message translates to:
  /// **'Usa questo punto'**
  String get mapPickerConfirm;

  /// No description provided for @mapUnavailableOffline.
  ///
  /// In it, this message translates to:
  /// **'Mappa non disponibile offline'**
  String get mapUnavailableOffline;

  /// No description provided for @stopLocationMissing.
  ///
  /// In it, this message translates to:
  /// **'Posizione da aggiungere'**
  String get stopLocationMissing;

  /// No description provided for @stopLocationPickOnMap.
  ///
  /// In it, this message translates to:
  /// **'Scegli sulla mappa'**
  String get stopLocationPickOnMap;

  /// No description provided for @stopLocationRemove.
  ///
  /// In it, this message translates to:
  /// **'Rimuovi posizione'**
  String get stopLocationRemove;

  /// No description provided for @placeSearchUnavailable.
  ///
  /// In it, this message translates to:
  /// **'Ricerca non disponibile: puoi salvare la tappa e aggiungere la posizione più tardi'**
  String get placeSearchUnavailable;

  /// No description provided for @placeSearchNoResults.
  ///
  /// In it, this message translates to:
  /// **'Nessun luogo trovato'**
  String get placeSearchNoResults;

  /// No description provided for @placeSearchExplicit.
  ///
  /// In it, this message translates to:
  /// **'Cerca «{text}»'**
  String placeSearchExplicit(String text);

  /// No description provided for @checklistCategoryPreparation.
  ///
  /// In it, this message translates to:
  /// **'Preparazione viaggio'**
  String get checklistCategoryPreparation;

  /// No description provided for @checklistCategoryDuring.
  ///
  /// In it, this message translates to:
  /// **'Durante il viaggio'**
  String get checklistCategoryDuring;

  /// No description provided for @checklistItemNew.
  ///
  /// In it, this message translates to:
  /// **'Nuova voce'**
  String get checklistItemNew;

  /// No description provided for @checklistItemEdit.
  ///
  /// In it, this message translates to:
  /// **'Modifica voce'**
  String get checklistItemEdit;

  /// No description provided for @checklistItemNotFound.
  ///
  /// In it, this message translates to:
  /// **'Questa voce non esiste più'**
  String get checklistItemNotFound;

  /// No description provided for @checklistItemTitle.
  ///
  /// In it, this message translates to:
  /// **'Cosa'**
  String get checklistItemTitle;

  /// No description provided for @checklistItemCategory.
  ///
  /// In it, this message translates to:
  /// **'Categoria'**
  String get checklistItemCategory;

  /// No description provided for @checklistItemDueDate.
  ///
  /// In it, this message translates to:
  /// **'Scadenza'**
  String get checklistItemDueDate;

  /// No description provided for @checklistItemNoDueDate.
  ///
  /// In it, this message translates to:
  /// **'Nessuna scadenza'**
  String get checklistItemNoDueDate;

  /// No description provided for @checklistItemDelete.
  ///
  /// In it, this message translates to:
  /// **'Elimina'**
  String get checklistItemDelete;

  /// No description provided for @checklistDueToday.
  ///
  /// In it, this message translates to:
  /// **'Oggi'**
  String get checklistDueToday;

  /// No description provided for @checklistDueTomorrow.
  ///
  /// In it, this message translates to:
  /// **'Domani'**
  String get checklistDueTomorrow;

  /// No description provided for @checklistDueNextWeek.
  ///
  /// In it, this message translates to:
  /// **'Tra una settimana'**
  String get checklistDueNextWeek;

  /// No description provided for @checklistDuePick.
  ///
  /// In it, this message translates to:
  /// **'Scegli…'**
  String get checklistDuePick;

  /// No description provided for @checklistDueNone.
  ///
  /// In it, this message translates to:
  /// **'Nessuna'**
  String get checklistDueNone;

  /// No description provided for @checklistProgress.
  ///
  /// In it, this message translates to:
  /// **'{done}/{total}'**
  String checklistProgress(int done, int total);

  /// No description provided for @checklistAddItemHere.
  ///
  /// In it, this message translates to:
  /// **'Aggiungi voce qui'**
  String get checklistAddItemHere;

  /// No description provided for @checklistQuickAdd.
  ///
  /// In it, this message translates to:
  /// **'Aggiungi voce'**
  String get checklistQuickAdd;

  /// No description provided for @checklistQuickAddHint.
  ///
  /// In it, this message translates to:
  /// **'Nuova voce, poi Invio'**
  String get checklistQuickAddHint;

  /// No description provided for @checklistCategoryEmpty.
  ///
  /// In it, this message translates to:
  /// **'Nessuna voce'**
  String get checklistCategoryEmpty;

  /// No description provided for @checklistDueDate.
  ///
  /// In it, this message translates to:
  /// **'entro {date}'**
  String checklistDueDate(String date);

  /// No description provided for @checklistCompletedGroup.
  ///
  /// In it, this message translates to:
  /// **'{count, plural, =1{Completata (1)} other{Completate ({count})}}'**
  String checklistCompletedGroup(int count);

  /// No description provided for @checklistItemCompletedSnack.
  ///
  /// In it, this message translates to:
  /// **'«{title}» completata'**
  String checklistItemCompletedSnack(String title);

  /// No description provided for @checklistItemDeletedSnack.
  ///
  /// In it, this message translates to:
  /// **'«{title}» eliminata'**
  String checklistItemDeletedSnack(String title);

  /// No description provided for @checklistCollapse.
  ///
  /// In it, this message translates to:
  /// **'Chiudi la categoria'**
  String get checklistCollapse;

  /// No description provided for @checklistExpand.
  ///
  /// In it, this message translates to:
  /// **'Apri la categoria'**
  String get checklistExpand;

  /// No description provided for @checklistSortByDue.
  ///
  /// In it, this message translates to:
  /// **'Ordina per scadenza'**
  String get checklistSortByDue;

  /// No description provided for @checklistSortManual.
  ///
  /// In it, this message translates to:
  /// **'Ordine manuale'**
  String get checklistSortManual;

  /// No description provided for @checklistSortModeDue.
  ///
  /// In it, this message translates to:
  /// **'per scadenza'**
  String get checklistSortModeDue;

  /// No description provided for @checklistSortModeManual.
  ///
  /// In it, this message translates to:
  /// **'manuale'**
  String get checklistSortModeManual;

  /// No description provided for @documentsEmpty.
  ///
  /// In it, this message translates to:
  /// **'Nessun documento. Aggiungi biglietti, prenotazioni e altri documenti: restano nel telefono e si aprono anche senza internet.'**
  String get documentsEmpty;

  /// No description provided for @documentsAdd.
  ///
  /// In it, this message translates to:
  /// **'Aggiungi documento'**
  String get documentsAdd;

  /// No description provided for @documentSourceFile.
  ///
  /// In it, this message translates to:
  /// **'Da File'**
  String get documentSourceFile;

  /// No description provided for @documentSourcePhoto.
  ///
  /// In it, this message translates to:
  /// **'Da Foto'**
  String get documentSourcePhoto;

  /// No description provided for @documentNew.
  ///
  /// In it, this message translates to:
  /// **'Nuovo documento'**
  String get documentNew;

  /// No description provided for @documentEdit.
  ///
  /// In it, this message translates to:
  /// **'Modifica documento'**
  String get documentEdit;

  /// No description provided for @documentTitle.
  ///
  /// In it, this message translates to:
  /// **'Titolo'**
  String get documentTitle;

  /// No description provided for @documentPhotoTitle.
  ///
  /// In it, this message translates to:
  /// **'Immagine'**
  String get documentPhotoTitle;

  /// No description provided for @documentItem.
  ///
  /// In it, this message translates to:
  /// **'Voce collegata'**
  String get documentItem;

  /// No description provided for @documentItemNone.
  ///
  /// In it, this message translates to:
  /// **'Nessuna'**
  String get documentItemNone;

  /// No description provided for @documentChecklistItem.
  ///
  /// In it, this message translates to:
  /// **'Voce della checklist'**
  String get documentChecklistItem;

  /// No description provided for @documentItemDay.
  ///
  /// In it, this message translates to:
  /// **'Giorno {number} · {title}'**
  String documentItemDay(int number, String title);

  /// No description provided for @documentItemOtherDay.
  ///
  /// In it, this message translates to:
  /// **'{date} · {title}'**
  String documentItemOtherDay(String date, String title);

  /// No description provided for @documentDayHeader.
  ///
  /// In it, this message translates to:
  /// **'Giorno {number} · {date}'**
  String documentDayHeader(int number, String date);

  /// No description provided for @documentReplaceFile.
  ///
  /// In it, this message translates to:
  /// **'Sostituisci file'**
  String get documentReplaceFile;

  /// No description provided for @documentFileReplaced.
  ///
  /// In it, this message translates to:
  /// **'File sostituito'**
  String get documentFileReplaced;

  /// No description provided for @documentDelete.
  ///
  /// In it, this message translates to:
  /// **'Elimina'**
  String get documentDelete;

  /// No description provided for @documentDeleteConfirm.
  ///
  /// In it, this message translates to:
  /// **'Eliminare questo documento? Il file viene tolto dal telefono.'**
  String get documentDeleteConfirm;

  /// No description provided for @documentNotFound.
  ///
  /// In it, this message translates to:
  /// **'Questo documento non esiste più'**
  String get documentNotFound;

  /// No description provided for @documentNoFile.
  ///
  /// In it, this message translates to:
  /// **'Nessun file scelto'**
  String get documentNoFile;

  /// No description provided for @documentUnsupported.
  ///
  /// In it, this message translates to:
  /// **'Formato non accettato: scegli un PDF o un\'immagine (PNG, JPG, HEIC, WebP).'**
  String get documentUnsupported;

  /// No description provided for @documentTooLarge.
  ///
  /// In it, this message translates to:
  /// **'Il file è troppo grande: il massimo è 50 MB.'**
  String get documentTooLarge;

  /// No description provided for @documentShowQr.
  ///
  /// In it, this message translates to:
  /// **'Mostra QR'**
  String get documentShowQr;

  /// No description provided for @documentEditAction.
  ///
  /// In it, this message translates to:
  /// **'Modifica'**
  String get documentEditAction;

  /// No description provided for @documentFileMissing.
  ///
  /// In it, this message translates to:
  /// **'Impossibile aprire il file'**
  String get documentFileMissing;

  /// No description provided for @documentKindPdf.
  ///
  /// In it, this message translates to:
  /// **'PDF'**
  String get documentKindPdf;

  /// No description provided for @documentKindImage.
  ///
  /// In it, this message translates to:
  /// **'Immagine'**
  String get documentKindImage;

  /// No description provided for @documentSourceTrip.
  ///
  /// In it, this message translates to:
  /// **'Già nel viaggio'**
  String get documentSourceTrip;

  /// No description provided for @itemDocuments.
  ///
  /// In it, this message translates to:
  /// **'Documenti'**
  String get itemDocuments;

  /// No description provided for @itemDocumentsAttach.
  ///
  /// In it, this message translates to:
  /// **'Allega documento'**
  String get itemDocumentsAttach;

  /// No description provided for @itemDocumentsUnlink.
  ///
  /// In it, this message translates to:
  /// **'Scollega'**
  String get itemDocumentsUnlink;

  /// No description provided for @itemDocumentsChoose.
  ///
  /// In it, this message translates to:
  /// **'Quale documento?'**
  String get itemDocumentsChoose;

  /// No description provided for @itemDocumentsPickFromTrip.
  ///
  /// In it, this message translates to:
  /// **'Documenti del viaggio'**
  String get itemDocumentsPickFromTrip;

  /// No description provided for @itemDocumentsNoneInTrip.
  ///
  /// In it, this message translates to:
  /// **'Nessun altro documento nel viaggio. Aggiungilo da File o da Foto.'**
  String get itemDocumentsNoneInTrip;

  /// No description provided for @checklistAttach.
  ///
  /// In it, this message translates to:
  /// **'Allega'**
  String get checklistAttach;

  /// No description provided for @checklistOpenDocuments.
  ///
  /// In it, this message translates to:
  /// **'Documenti allegati'**
  String get checklistOpenDocuments;

  /// No description provided for @documentChecklistPlace.
  ///
  /// In it, this message translates to:
  /// **'Checklist · {title}'**
  String documentChecklistPlace(String title);

  /// No description provided for @radarTitle.
  ///
  /// In it, this message translates to:
  /// **'Radar pioggia'**
  String get radarTitle;

  /// No description provided for @radarTitleAt.
  ///
  /// In it, this message translates to:
  /// **'Radar pioggia · {time}'**
  String radarTitleAt(String time);

  /// No description provided for @radarAddPosition.
  ///
  /// In it, this message translates to:
  /// **'Aggiungi la posizione della tappa'**
  String get radarAddPosition;

  /// No description provided for @radarUnavailable.
  ///
  /// In it, this message translates to:
  /// **'Radar non disponibile'**
  String get radarUnavailable;

  /// No description provided for @radarUnavailableOffline.
  ///
  /// In it, this message translates to:
  /// **'Radar non disponibile offline'**
  String get radarUnavailableOffline;

  /// No description provided for @radarPlay.
  ///
  /// In it, this message translates to:
  /// **'Riproduci'**
  String get radarPlay;

  /// No description provided for @radarPause.
  ///
  /// In it, this message translates to:
  /// **'Pausa'**
  String get radarPause;

  /// No description provided for @radarPastLabel.
  ///
  /// In it, this message translates to:
  /// **'−2 h'**
  String get radarPastLabel;

  /// No description provided for @radarNowLabel.
  ///
  /// In it, this message translates to:
  /// **'adesso'**
  String get radarNowLabel;

  /// No description provided for @radarOpenWindy.
  ///
  /// In it, this message translates to:
  /// **'Apri in Windy'**
  String get radarOpenWindy;

  /// No description provided for @radarMapCredits.
  ///
  /// In it, this message translates to:
  /// **'© OpenFreeMap © OpenStreetMap'**
  String get radarMapCredits;

  /// No description provided for @todayHeaderLine.
  ///
  /// In it, this message translates to:
  /// **'{date} · {status}'**
  String todayHeaderLine(String date, String status);

  /// No description provided for @todayDaysLeft.
  ///
  /// In it, this message translates to:
  /// **'{count, plural, =1{Manca 1 giorno} other{Mancano {count} giorni}}'**
  String todayDaysLeft(int count);

  /// No description provided for @todayTripOver.
  ///
  /// In it, this message translates to:
  /// **'Viaggio concluso'**
  String get todayTripOver;

  /// No description provided for @todayNowLabel.
  ///
  /// In it, this message translates to:
  /// **'ADESSO · {time}'**
  String todayNowLabel(String time);

  /// No description provided for @todayNextLabel.
  ///
  /// In it, this message translates to:
  /// **'PROSSIMO · {time}'**
  String todayNextLabel(String time);

  /// No description provided for @todayDirections.
  ///
  /// In it, this message translates to:
  /// **'Indicazioni'**
  String get todayDirections;

  /// No description provided for @todayLater.
  ///
  /// In it, this message translates to:
  /// **'Dopo'**
  String get todayLater;

  /// No description provided for @todayInTheDay.
  ///
  /// In it, this message translates to:
  /// **'In giornata'**
  String get todayInTheDay;

  /// No description provided for @todayTicket.
  ///
  /// In it, this message translates to:
  /// **'Biglietto'**
  String get todayTicket;

  /// No description provided for @todayNothingPlanned.
  ///
  /// In it, this message translates to:
  /// **'Niente in programma oggi'**
  String get todayNothingPlanned;

  /// No description provided for @todayAddItem.
  ///
  /// In it, this message translates to:
  /// **'Aggiungi una voce'**
  String get todayAddItem;

  /// No description provided for @todayTodos.
  ///
  /// In it, this message translates to:
  /// **'Da fare oggi'**
  String get todayTodos;

  /// No description provided for @todayEmpty.
  ///
  /// In it, this message translates to:
  /// **'Niente per oggi'**
  String get todayEmpty;

  /// No description provided for @todayEmptyHint.
  ///
  /// In it, this message translates to:
  /// **'Qui compaiono le voci dell\'itinerario e della checklist di oggi.'**
  String get todayEmptyHint;

  /// No description provided for @receiptTitle.
  ///
  /// In it, this message translates to:
  /// **'Scontrino'**
  String get receiptTitle;

  /// No description provided for @receiptUnavailable.
  ///
  /// In it, this message translates to:
  /// **'Scontrino non disponibile'**
  String get receiptUnavailable;

  /// No description provided for @expensesNew.
  ///
  /// In it, this message translates to:
  /// **'Nuova spesa'**
  String get expensesNew;

  /// No description provided for @expensesEdit.
  ///
  /// In it, this message translates to:
  /// **'Modifica spesa'**
  String get expensesEdit;

  /// No description provided for @expensesTotal.
  ///
  /// In it, this message translates to:
  /// **'Totale'**
  String get expensesTotal;

  /// No description provided for @expensesToday.
  ///
  /// In it, this message translates to:
  /// **'Oggi'**
  String get expensesToday;

  /// No description provided for @expensesEmpty.
  ///
  /// In it, this message translates to:
  /// **'Nessuna spesa'**
  String get expensesEmpty;

  /// No description provided for @expensesEmptyHint.
  ///
  /// In it, this message translates to:
  /// **'Tocca Nuova spesa per aggiungerne una'**
  String get expensesEmptyHint;

  /// No description provided for @expenseCategoryFood.
  ///
  /// In it, this message translates to:
  /// **'Cibo'**
  String get expenseCategoryFood;

  /// No description provided for @expenseCategoryTransport.
  ///
  /// In it, this message translates to:
  /// **'Trasporti'**
  String get expenseCategoryTransport;

  /// No description provided for @expenseCategoryLodging.
  ///
  /// In it, this message translates to:
  /// **'Alloggio'**
  String get expenseCategoryLodging;

  /// No description provided for @expenseCategoryActivities.
  ///
  /// In it, this message translates to:
  /// **'Attività'**
  String get expenseCategoryActivities;

  /// No description provided for @expenseCategoryShopping.
  ///
  /// In it, this message translates to:
  /// **'Acquisti'**
  String get expenseCategoryShopping;

  /// No description provided for @expenseCategoryOther.
  ///
  /// In it, this message translates to:
  /// **'Altro'**
  String get expenseCategoryOther;

  /// No description provided for @expensePercent.
  ///
  /// In it, this message translates to:
  /// **'{category} {percent}%'**
  String expensePercent(String category, int percent);

  /// No description provided for @expenseAmount.
  ///
  /// In it, this message translates to:
  /// **'Importo'**
  String get expenseAmount;

  /// No description provided for @expenseAmountInvalid.
  ///
  /// In it, this message translates to:
  /// **'Scrivi un importo valido'**
  String get expenseAmountInvalid;

  /// No description provided for @expenseCurrency.
  ///
  /// In it, this message translates to:
  /// **'Valuta {code}'**
  String expenseCurrency(String code);

  /// No description provided for @expenseCategory.
  ///
  /// In it, this message translates to:
  /// **'Categoria'**
  String get expenseCategory;

  /// No description provided for @expenseCategoryRequired.
  ///
  /// In it, this message translates to:
  /// **'Scegli una categoria'**
  String get expenseCategoryRequired;

  /// No description provided for @expenseDate.
  ///
  /// In it, this message translates to:
  /// **'Data'**
  String get expenseDate;

  /// No description provided for @expenseNote.
  ///
  /// In it, this message translates to:
  /// **'Nota'**
  String get expenseNote;

  /// No description provided for @expenseReceiptAttach.
  ///
  /// In it, this message translates to:
  /// **'Allega scontrino'**
  String get expenseReceiptAttach;

  /// No description provided for @expenseReceiptOpen.
  ///
  /// In it, this message translates to:
  /// **'Apri'**
  String get expenseReceiptOpen;

  /// No description provided for @expenseReceiptReplace.
  ///
  /// In it, this message translates to:
  /// **'Sostituisci'**
  String get expenseReceiptReplace;

  /// No description provided for @expenseReceiptRemove.
  ///
  /// In it, this message translates to:
  /// **'Togli'**
  String get expenseReceiptRemove;

  /// No description provided for @expenseConverted.
  ///
  /// In it, this message translates to:
  /// **'≈ {amount}'**
  String expenseConverted(String amount);

  /// No description provided for @expenseRateLoading.
  ///
  /// In it, this message translates to:
  /// **'Cerco il cambio…'**
  String get expenseRateLoading;

  /// No description provided for @expenseRateLine.
  ///
  /// In it, this message translates to:
  /// **'1 {from} = {rate} {to}'**
  String expenseRateLine(String from, String rate, String to);

  /// No description provided for @expenseRateEcb.
  ///
  /// In it, this message translates to:
  /// **'BCE {date}'**
  String expenseRateEcb(String date);

  /// No description provided for @expenseRateMarket.
  ///
  /// In it, this message translates to:
  /// **'mercato {date}'**
  String expenseRateMarket(String date);

  /// No description provided for @expenseRateFresh.
  ///
  /// In it, this message translates to:
  /// **'aggiornato'**
  String get expenseRateFresh;

  /// No description provided for @expenseRateSaved.
  ///
  /// In it, this message translates to:
  /// **'ultimo salvato'**
  String get expenseRateSaved;

  /// No description provided for @expenseRateManual.
  ///
  /// In it, this message translates to:
  /// **'manuale'**
  String get expenseRateManual;

  /// No description provided for @expenseRateFix.
  ///
  /// In it, this message translates to:
  /// **'Correggi'**
  String get expenseRateFix;

  /// No description provided for @expenseRateMissing.
  ///
  /// In it, this message translates to:
  /// **'Nessun cambio disponibile offline: scrivilo tu'**
  String get expenseRateMissing;

  /// No description provided for @expenseRateWrite.
  ///
  /// In it, this message translates to:
  /// **'Scrivi cambio'**
  String get expenseRateWrite;

  /// No description provided for @expenseRateRequired.
  ///
  /// In it, this message translates to:
  /// **'Serve un cambio'**
  String get expenseRateRequired;

  /// No description provided for @expenseRateDialogTitle.
  ///
  /// In it, this message translates to:
  /// **'Cambio'**
  String get expenseRateDialogTitle;

  /// No description provided for @expenseRateDialogLabel.
  ///
  /// In it, this message translates to:
  /// **'1 {from} in {to}'**
  String expenseRateDialogLabel(String from, String to);

  /// No description provided for @expenseRateInvalid.
  ///
  /// In it, this message translates to:
  /// **'Scrivi un numero maggiore di zero'**
  String get expenseRateInvalid;

  /// No description provided for @expenseRateUse.
  ///
  /// In it, this message translates to:
  /// **'Usa'**
  String get expenseRateUse;

  /// No description provided for @expenseRateSwap.
  ///
  /// In it, this message translates to:
  /// **'Inverti'**
  String get expenseRateSwap;

  /// No description provided for @expenseRateRefresh.
  ///
  /// In it, this message translates to:
  /// **'Aggiorna cambio'**
  String get expenseRateRefresh;

  /// No description provided for @expenseRateOffline.
  ///
  /// In it, this message translates to:
  /// **'Nessuna connessione: riprova più tardi'**
  String get expenseRateOffline;

  /// No description provided for @expenseRateProvisional.
  ///
  /// In it, this message translates to:
  /// **'Cambio provvisorio'**
  String get expenseRateProvisional;

  /// No description provided for @expenseRatePreview.
  ///
  /// In it, this message translates to:
  /// **'{amount} ≈ {converted}'**
  String expenseRatePreview(String amount, String converted);

  /// No description provided for @expenseDelete.
  ///
  /// In it, this message translates to:
  /// **'Elimina spesa'**
  String get expenseDelete;

  /// No description provided for @expenseDeleteConfirm.
  ///
  /// In it, this message translates to:
  /// **'Eliminare questa spesa?'**
  String get expenseDeleteConfirm;

  /// No description provided for @expenseNotFound.
  ///
  /// In it, this message translates to:
  /// **'Questa spesa non esiste più'**
  String get expenseNotFound;

  /// No description provided for @expensePayer.
  ///
  /// In it, this message translates to:
  /// **'Pagato da'**
  String get expensePayer;

  /// No description provided for @expenseSplit.
  ///
  /// In it, this message translates to:
  /// **'Diviso tra'**
  String get expenseSplit;

  /// No description provided for @expensePayerNone.
  ///
  /// In it, this message translates to:
  /// **'Nessuno'**
  String get expensePayerNone;

  /// No description provided for @expensePayerYou.
  ///
  /// In it, this message translates to:
  /// **'{name} (tu)'**
  String expensePayerYou(String name);

  /// No description provided for @splitAllEqual.
  ///
  /// In it, this message translates to:
  /// **'Tutti ({count}) · in parti uguali'**
  String splitAllEqual(int count);

  /// No description provided for @splitAllShares.
  ///
  /// In it, this message translates to:
  /// **'Tutti ({count}) · per quote'**
  String splitAllShares(int count);

  /// No description provided for @splitAllAmounts.
  ///
  /// In it, this message translates to:
  /// **'Tutti ({count}) · importi diversi'**
  String splitAllAmounts(int count);

  /// No description provided for @splitSomeEqual.
  ///
  /// In it, this message translates to:
  /// **'{count, plural, =1{1 persona} other{{count} persone}} · in parti uguali'**
  String splitSomeEqual(int count);

  /// No description provided for @splitSomeShares.
  ///
  /// In it, this message translates to:
  /// **'{count, plural, =1{1 persona} other{{count} persone}} · per quote'**
  String splitSomeShares(int count);

  /// No description provided for @splitSomeAmounts.
  ///
  /// In it, this message translates to:
  /// **'{count, plural, =1{1 persona} other{{count} persone}} · importi diversi'**
  String splitSomeAmounts(int count);

  /// No description provided for @splitNeedsFixing.
  ///
  /// In it, this message translates to:
  /// **'Divisione da sistemare'**
  String get splitNeedsFixing;

  /// No description provided for @splitModeEqual.
  ///
  /// In it, this message translates to:
  /// **'Parti uguali'**
  String get splitModeEqual;

  /// No description provided for @splitModeShares.
  ///
  /// In it, this message translates to:
  /// **'Quote'**
  String get splitModeShares;

  /// No description provided for @splitModeAmounts.
  ///
  /// In it, this message translates to:
  /// **'Importi diversi'**
  String get splitModeAmounts;

  /// No description provided for @splitLeft.
  ///
  /// In it, this message translates to:
  /// **'Restano {amount}'**
  String splitLeft(String amount);

  /// No description provided for @splitOver.
  ///
  /// In it, this message translates to:
  /// **'Troppo di {amount}'**
  String splitOver(String amount);

  /// No description provided for @splitSharesMore.
  ///
  /// In it, this message translates to:
  /// **'Una quota in più a {name}'**
  String splitSharesMore(String name);

  /// No description provided for @splitSharesLess.
  ///
  /// In it, this message translates to:
  /// **'Una quota in meno a {name}'**
  String splitSharesLess(String name);

  /// No description provided for @splitAmountOf.
  ///
  /// In it, this message translates to:
  /// **'Importo di {name}'**
  String splitAmountOf(String name);

  /// No description provided for @splitDone.
  ///
  /// In it, this message translates to:
  /// **'Fatto'**
  String get splitDone;

  /// No description provided for @exMember.
  ///
  /// In it, this message translates to:
  /// **'Ex membro'**
  String get exMember;

  /// No description provided for @balancesTitle.
  ///
  /// In it, this message translates to:
  /// **'Saldi'**
  String get balancesTitle;

  /// No description provided for @balancesSeeTransfers.
  ///
  /// In it, this message translates to:
  /// **'Vedi chi dà a chi'**
  String get balancesSeeTransfers;

  /// No description provided for @balancesNeedsFixing.
  ///
  /// In it, this message translates to:
  /// **'{count, plural, =1{1 spesa da sistemare: non conta} other{{count} spese da sistemare: non contano}}'**
  String balancesNeedsFixing(int count);

  /// No description provided for @balancesOwnShare.
  ///
  /// In it, this message translates to:
  /// **'La tua parte del viaggio: {amount}'**
  String balancesOwnShare(String amount);

  /// No description provided for @balancesYouOwe.
  ///
  /// In it, this message translates to:
  /// **'Devi {amount}'**
  String balancesYouOwe(String amount);

  /// No description provided for @balancesYouAreOwed.
  ///
  /// In it, this message translates to:
  /// **'Ti devono {amount}'**
  String balancesYouAreOwed(String amount);

  /// No description provided for @balancesYouEven.
  ///
  /// In it, this message translates to:
  /// **'Sei pari'**
  String get balancesYouEven;

  /// No description provided for @balanceSemanticsGets.
  ///
  /// In it, this message translates to:
  /// **'{name} riceve {amount}'**
  String balanceSemanticsGets(String name, String amount);

  /// No description provided for @balanceSemanticsGives.
  ///
  /// In it, this message translates to:
  /// **'{name} dà {amount}'**
  String balanceSemanticsGives(String name, String amount);

  /// No description provided for @balanceSemanticsEven.
  ///
  /// In it, this message translates to:
  /// **'{name} è pari'**
  String balanceSemanticsEven(String name);

  /// No description provided for @transferSemantics.
  ///
  /// In it, this message translates to:
  /// **'{from} dà a {to} {amount}'**
  String transferSemantics(String from, String to, String amount);

  /// No description provided for @balancesTransfers.
  ///
  /// In it, this message translates to:
  /// **'Chi dà a chi'**
  String get balancesTransfers;

  /// No description provided for @balancesMarkSettled.
  ///
  /// In it, this message translates to:
  /// **'Segna come rimborsato'**
  String get balancesMarkSettled;

  /// No description provided for @balancesEven.
  ///
  /// In it, this message translates to:
  /// **'Siete pari'**
  String get balancesEven;

  /// No description provided for @balancesTransfer.
  ///
  /// In it, this message translates to:
  /// **'{from} → {to}'**
  String balancesTransfer(String from, String to);

  /// No description provided for @balancesSettleMax.
  ///
  /// In it, this message translates to:
  /// **'Al massimo {amount}'**
  String balancesSettleMax(String amount);

  /// No description provided for @expensesFilterNeedsFixing.
  ///
  /// In it, this message translates to:
  /// **'Da sistemare'**
  String get expensesFilterNeedsFixing;

  /// No description provided for @expensePaidBy.
  ///
  /// In it, this message translates to:
  /// **'Pagato da {name}'**
  String expensePaidBy(String name);

  /// No description provided for @involvementLent.
  ///
  /// In it, this message translates to:
  /// **'Hai prestato {amount}'**
  String involvementLent(String amount);

  /// No description provided for @involvementOwes.
  ///
  /// In it, this message translates to:
  /// **'Devi {amount}'**
  String involvementOwes(String amount);

  /// No description provided for @involvementGave.
  ///
  /// In it, this message translates to:
  /// **'Hai dato {amount}'**
  String involvementGave(String amount);

  /// No description provided for @involvementReceived.
  ///
  /// In it, this message translates to:
  /// **'Hai ricevuto {amount}'**
  String involvementReceived(String amount);

  /// No description provided for @settlementTitle.
  ///
  /// In it, this message translates to:
  /// **'{from} → {to} · rimborso'**
  String settlementTitle(String from, String to);

  /// No description provided for @settlementEdit.
  ///
  /// In it, this message translates to:
  /// **'Rimborso'**
  String get settlementEdit;

  /// No description provided for @settlementFrom.
  ///
  /// In it, this message translates to:
  /// **'Chi dà'**
  String get settlementFrom;

  /// No description provided for @settlementTo.
  ///
  /// In it, this message translates to:
  /// **'Chi riceve'**
  String get settlementTo;

  /// No description provided for @settlementSamePerson.
  ///
  /// In it, this message translates to:
  /// **'Chi dà e chi riceve devono essere diversi'**
  String get settlementSamePerson;

  /// No description provided for @settlementDelete.
  ///
  /// In it, this message translates to:
  /// **'Elimina rimborso'**
  String get settlementDelete;

  /// No description provided for @settlementDeleteConfirm.
  ///
  /// In it, this message translates to:
  /// **'Eliminare questo rimborso?'**
  String get settlementDeleteConfirm;

  /// No description provided for @currencyPickerSearch.
  ///
  /// In it, this message translates to:
  /// **'Cerca per nome o codice'**
  String get currencyPickerSearch;

  /// No description provided for @currencyPickerSuggested.
  ///
  /// In it, this message translates to:
  /// **'Suggerite'**
  String get currencyPickerSuggested;

  /// No description provided for @currencyPickerAll.
  ///
  /// In it, this message translates to:
  /// **'Tutte le valute'**
  String get currencyPickerAll;

  /// No description provided for @currencyPickerMarket.
  ///
  /// In it, this message translates to:
  /// **'cambio di mercato'**
  String get currencyPickerMarket;

  /// No description provided for @accountTitle.
  ///
  /// In it, this message translates to:
  /// **'Account'**
  String get accountTitle;

  /// No description provided for @accountSignIn.
  ///
  /// In it, this message translates to:
  /// **'Accedi'**
  String get accountSignIn;

  /// No description provided for @accountRegister.
  ///
  /// In it, this message translates to:
  /// **'Registrati'**
  String get accountRegister;

  /// No description provided for @accountCreate.
  ///
  /// In it, this message translates to:
  /// **'Crea account'**
  String get accountCreate;

  /// No description provided for @accountName.
  ///
  /// In it, this message translates to:
  /// **'Nome'**
  String get accountName;

  /// No description provided for @accountNameHelper.
  ///
  /// In it, this message translates to:
  /// **'Come ti vedranno gli altri'**
  String get accountNameHelper;

  /// No description provided for @accountNameRequired.
  ///
  /// In it, this message translates to:
  /// **'Scrivi il tuo nome'**
  String get accountNameRequired;

  /// No description provided for @accountEmail.
  ///
  /// In it, this message translates to:
  /// **'Email'**
  String get accountEmail;

  /// No description provided for @accountPassword.
  ///
  /// In it, this message translates to:
  /// **'Password'**
  String get accountPassword;

  /// No description provided for @accountPasswordHelper.
  ///
  /// In it, this message translates to:
  /// **'Almeno 8 caratteri'**
  String get accountPasswordHelper;

  /// No description provided for @accountPasswordRequired.
  ///
  /// In it, this message translates to:
  /// **'Scrivi la password'**
  String get accountPasswordRequired;

  /// No description provided for @accountForgot.
  ///
  /// In it, this message translates to:
  /// **'Password dimenticata?'**
  String get accountForgot;

  /// No description provided for @accountToRegister.
  ///
  /// In it, this message translates to:
  /// **'Non hai un account? Registrati'**
  String get accountToRegister;

  /// No description provided for @accountToSignIn.
  ///
  /// In it, this message translates to:
  /// **'Hai già un account? Accedi'**
  String get accountToSignIn;

  /// No description provided for @accountSend.
  ///
  /// In it, this message translates to:
  /// **'Invia'**
  String get accountSend;

  /// No description provided for @accountResetSent.
  ///
  /// In it, this message translates to:
  /// **'Ti abbiamo mandato un\'email per reimpostare la password'**
  String get accountResetSent;

  /// No description provided for @accountIntro.
  ///
  /// In it, this message translates to:
  /// **'Con un account potrai condividere i viaggi con altre persone. I viaggi restano su questo telefono anche senza.'**
  String get accountIntro;

  /// No description provided for @accountErrorWrongCredentials.
  ///
  /// In it, this message translates to:
  /// **'Email o password non corretti'**
  String get accountErrorWrongCredentials;

  /// No description provided for @accountErrorEmailInUse.
  ///
  /// In it, this message translates to:
  /// **'Questa email è già registrata'**
  String get accountErrorEmailInUse;

  /// No description provided for @accountErrorInvalidEmail.
  ///
  /// In it, this message translates to:
  /// **'Email non valida'**
  String get accountErrorInvalidEmail;

  /// No description provided for @accountErrorWeakPassword.
  ///
  /// In it, this message translates to:
  /// **'La password deve avere almeno 8 caratteri'**
  String get accountErrorWeakPassword;

  /// No description provided for @accountErrorNetwork.
  ///
  /// In it, this message translates to:
  /// **'Nessuna connessione: riprova più tardi'**
  String get accountErrorNetwork;

  /// No description provided for @accountErrorTooMany.
  ///
  /// In it, this message translates to:
  /// **'Troppi tentativi: riprova più tardi'**
  String get accountErrorTooMany;

  /// No description provided for @accountErrorUnavailable.
  ///
  /// In it, this message translates to:
  /// **'Account non disponibile su questa versione dell\'app'**
  String get accountErrorUnavailable;

  /// No description provided for @accountErrorUnknown.
  ///
  /// In it, this message translates to:
  /// **'Qualcosa è andato storto: riprova'**
  String get accountErrorUnknown;

  /// No description provided for @accountEditName.
  ///
  /// In it, this message translates to:
  /// **'Modifica nome'**
  String get accountEditName;

  /// No description provided for @accountSignOut.
  ///
  /// In it, this message translates to:
  /// **'Esci'**
  String get accountSignOut;

  /// No description provided for @accountSignOutTitle.
  ///
  /// In it, this message translates to:
  /// **'Uscire dall\'account?'**
  String get accountSignOutTitle;

  /// No description provided for @accountTripsStay.
  ///
  /// In it, this message translates to:
  /// **'I viaggi restano su questo telefono.'**
  String get accountTripsStay;

  /// No description provided for @accountDelete.
  ///
  /// In it, this message translates to:
  /// **'Elimina account'**
  String get accountDelete;

  /// No description provided for @accountDeleteTitle.
  ///
  /// In it, this message translates to:
  /// **'Eliminare l\'account?'**
  String get accountDeleteTitle;

  /// No description provided for @accountDeleteMessage.
  ///
  /// In it, this message translates to:
  /// **'L\'account sparisce e non si può recuperare.'**
  String get accountDeleteMessage;

  /// No description provided for @accountDeletePassword.
  ///
  /// In it, this message translates to:
  /// **'Scrivi la password per confermare'**
  String get accountDeletePassword;

  /// No description provided for @accountDeleted.
  ///
  /// In it, this message translates to:
  /// **'Account eliminato'**
  String get accountDeleted;

  /// No description provided for @welcomeText.
  ///
  /// In it, this message translates to:
  /// **'Itinerario, checklist, documenti e spese del viaggio, anche senza internet.'**
  String get welcomeText;

  /// No description provided for @welcomeAccount.
  ///
  /// In it, this message translates to:
  /// **'Con un account potrai condividere i viaggi con chi viaggia con te.'**
  String get welcomeAccount;

  /// No description provided for @welcomeGuest.
  ///
  /// In it, this message translates to:
  /// **'Continua come ospite'**
  String get welcomeGuest;

  /// No description provided for @welcomeGuestHint.
  ///
  /// In it, this message translates to:
  /// **'Potrai accedere più tardi da I miei viaggi.'**
  String get welcomeGuestHint;

  /// No description provided for @accountAddName.
  ///
  /// In it, this message translates to:
  /// **'Aggiungi il tuo nome'**
  String get accountAddName;

  /// No description provided for @shareTrip.
  ///
  /// In it, this message translates to:
  /// **'Condividi viaggio'**
  String get shareTrip;

  /// No description provided for @shareConfirmTitle.
  ///
  /// In it, this message translates to:
  /// **'Condividi «{title}»?'**
  String shareConfirmTitle(String title);

  /// No description provided for @shareConfirmBody.
  ///
  /// In it, this message translates to:
  /// **'Il viaggio andrà online e chi ha il codice potrà vederlo e modificarlo. I documenti personali restano solo su questo telefono.'**
  String get shareConfirmBody;

  /// No description provided for @shareConfirm.
  ///
  /// In it, this message translates to:
  /// **'Condividi'**
  String get shareConfirm;

  /// No description provided for @shareNeedsAccount.
  ///
  /// In it, this message translates to:
  /// **'Per condividere serve un account'**
  String get shareNeedsAccount;

  /// No description provided for @shareNameTitle.
  ///
  /// In it, this message translates to:
  /// **'Come ti chiami?'**
  String get shareNameTitle;

  /// No description provided for @membersTitle.
  ///
  /// In it, this message translates to:
  /// **'Membri'**
  String get membersTitle;

  /// No description provided for @memberOrganizer.
  ///
  /// In it, this message translates to:
  /// **'Organizzatore'**
  String get memberOrganizer;

  /// No description provided for @memberRemove.
  ///
  /// In it, this message translates to:
  /// **'Togli'**
  String get memberRemove;

  /// No description provided for @memberRemoveTooltip.
  ///
  /// In it, this message translates to:
  /// **'Togli {name}'**
  String memberRemoveTooltip(String name);

  /// No description provided for @memberRemoveTitle.
  ///
  /// In it, this message translates to:
  /// **'Togliere {name}?'**
  String memberRemoveTitle(String name);

  /// No description provided for @memberRemoveBody.
  ///
  /// In it, this message translates to:
  /// **'Non potrà più vedere né modificare il viaggio. Potrà rientrare con un codice valido.'**
  String get memberRemoveBody;

  /// No description provided for @memberRemovedNewCode.
  ///
  /// In it, this message translates to:
  /// **'Hai tolto {name}. Con un nuovo codice non potrà rientrare'**
  String memberRemovedNewCode(String name);

  /// No description provided for @inviteCodeTitle.
  ///
  /// In it, this message translates to:
  /// **'Codice di invito'**
  String get inviteCodeTitle;

  /// No description provided for @inviteCopy.
  ///
  /// In it, this message translates to:
  /// **'Copia'**
  String get inviteCopy;

  /// No description provided for @inviteCopied.
  ///
  /// In it, this message translates to:
  /// **'Codice copiato'**
  String get inviteCopied;

  /// No description provided for @inviteValidUntil.
  ///
  /// In it, this message translates to:
  /// **'Vale fino al {date}'**
  String inviteValidUntil(String date);

  /// No description provided for @inviteNew.
  ///
  /// In it, this message translates to:
  /// **'Nuovo codice'**
  String get inviteNew;

  /// No description provided for @inviteNone.
  ///
  /// In it, this message translates to:
  /// **'Nessun codice attivo'**
  String get inviteNone;

  /// No description provided for @inviteExpired.
  ///
  /// In it, this message translates to:
  /// **'Il codice è scaduto'**
  String get inviteExpired;

  /// No description provided for @joinTitle.
  ///
  /// In it, this message translates to:
  /// **'Entra con un codice'**
  String get joinTitle;

  /// No description provided for @joinIntro.
  ///
  /// In it, this message translates to:
  /// **'Scrivi il codice di invito che ti ha mandato chi ha condiviso il viaggio.'**
  String get joinIntro;

  /// No description provided for @joinCodeHelper.
  ///
  /// In it, this message translates to:
  /// **'8 caratteri'**
  String get joinCodeHelper;

  /// No description provided for @joinSubmit.
  ///
  /// In it, this message translates to:
  /// **'Entra'**
  String get joinSubmit;

  /// No description provided for @joinInProgress.
  ///
  /// In it, this message translates to:
  /// **'Ingresso in corso'**
  String get joinInProgress;

  /// No description provided for @joinInvalid.
  ///
  /// In it, this message translates to:
  /// **'Codice non valido o scaduto'**
  String get joinInvalid;

  /// No description provided for @joinAlreadyMember.
  ///
  /// In it, this message translates to:
  /// **'Sei già in questo viaggio'**
  String get joinAlreadyMember;

  /// No description provided for @joinOtherAccount.
  ///
  /// In it, this message translates to:
  /// **'Questo viaggio è già sul telefono con un altro account'**
  String get joinOtherAccount;

  /// No description provided for @joinNeedsNetwork.
  ///
  /// In it, this message translates to:
  /// **'Serve la rete per entrare'**
  String get joinNeedsNetwork;

  /// No description provided for @joinNeedsAccount.
  ///
  /// In it, this message translates to:
  /// **'Per entrare in un viaggio serve un account'**
  String get joinNeedsAccount;

  /// No description provided for @accountOtherTripsWarning.
  ///
  /// In it, this message translates to:
  /// **'Su questo telefono ci sono viaggi condivisi di un altro account: accedendo spariranno da qui.'**
  String get accountOtherTripsWarning;

  /// No description provided for @removedFromTrip.
  ///
  /// In it, this message translates to:
  /// **'Non fai più parte di «{title}»'**
  String removedFromTrip(String title);

  /// No description provided for @syncShared.
  ///
  /// In it, this message translates to:
  /// **'Condiviso'**
  String get syncShared;

  /// No description provided for @syncWaitingNetwork.
  ///
  /// In it, this message translates to:
  /// **'In attesa di rete'**
  String get syncWaitingNetwork;

  /// No description provided for @syncPaused.
  ///
  /// In it, this message translates to:
  /// **'In pausa: accedi per sincronizzare'**
  String get syncPaused;

  /// No description provided for @syncError.
  ///
  /// In it, this message translates to:
  /// **'Alcune modifiche non sono state inviate'**
  String get syncError;

  /// No description provided for @syncErrorHint.
  ///
  /// In it, this message translates to:
  /// **'Controlla data e ora del telefono'**
  String get syncErrorHint;

  /// No description provided for @leaveTrip.
  ///
  /// In it, this message translates to:
  /// **'Esci dal viaggio'**
  String get leaveTrip;

  /// No description provided for @leaveTripTitle.
  ///
  /// In it, this message translates to:
  /// **'Uscire da «{title}»?'**
  String leaveTripTitle(String title);

  /// No description provided for @leaveTripBody.
  ///
  /// In it, this message translates to:
  /// **'Il viaggio sparisce da questo telefono, con i tuoi documenti personali. Le modifiche già inviate restano agli altri. Potrai rientrare con un codice di invito.'**
  String get leaveTripBody;

  /// No description provided for @leaveTripConfirm.
  ///
  /// In it, this message translates to:
  /// **'Esci'**
  String get leaveTripConfirm;

  /// No description provided for @leaveOwesGroup.
  ///
  /// In it, this message translates to:
  /// **'Devi ancora {amount} al gruppo'**
  String leaveOwesGroup(String amount);

  /// No description provided for @leaveGroupOwesYou.
  ///
  /// In it, this message translates to:
  /// **'Il gruppo ti deve ancora {amount}'**
  String leaveGroupOwesYou(String amount);

  /// No description provided for @memberOwesGroup.
  ///
  /// In it, this message translates to:
  /// **'{name} deve ancora {amount} al gruppo'**
  String memberOwesGroup(String name, String amount);

  /// No description provided for @groupOwesMember.
  ///
  /// In it, this message translates to:
  /// **'Il gruppo deve ancora {amount} a {name}'**
  String groupOwesMember(String name, String amount);

  /// No description provided for @leaveTripDone.
  ///
  /// In it, this message translates to:
  /// **'Sei uscito dal viaggio'**
  String get leaveTripDone;

  /// No description provided for @leaveTripNeedsNetwork.
  ///
  /// In it, this message translates to:
  /// **'Serve la rete per uscire dal viaggio'**
  String get leaveTripNeedsNetwork;

  /// No description provided for @leaveTripNeedsAccount.
  ///
  /// In it, this message translates to:
  /// **'Per uscire dal viaggio accedi con il tuo account'**
  String get leaveTripNeedsAccount;

  /// No description provided for @tripDeleteShared.
  ///
  /// In it, this message translates to:
  /// **'Il viaggio sparisce anche per gli altri membri.'**
  String get tripDeleteShared;

  /// No description provided for @documentShared.
  ///
  /// In it, this message translates to:
  /// **'Visibile a tutti'**
  String get documentShared;

  /// No description provided for @documentSharedHint.
  ///
  /// In it, this message translates to:
  /// **'Gli altri membri vedranno titolo e dettagli; il file resta sul tuo telefono'**
  String get documentSharedHint;

  /// No description provided for @fileElsewhere.
  ///
  /// In it, this message translates to:
  /// **'File sul telefono di {name}'**
  String fileElsewhere(String name);

  /// No description provided for @fileElsewhereUnknown.
  ///
  /// In it, this message translates to:
  /// **'File sul telefono di un altro membro'**
  String get fileElsewhereUnknown;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['it'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'it':
      return AppLocalizationsIt();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
