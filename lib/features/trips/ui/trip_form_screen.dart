import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tplanner/core/widgets/content_width.dart';
import 'package:tplanner/app/theme.dart';
import 'package:tplanner/core/widgets/round_back_button.dart';
import 'package:tplanner/core/widgets/text_validation.dart';
import 'package:tplanner/core/utils/date_input.dart';

import 'package:tplanner/core/utils/reference_data.dart';
import 'package:tplanner/features/trips/data/trip_providers.dart';
import 'package:tplanner/features/trips/data/trip_repository.dart';
import 'package:tplanner/features/trips/ui/trip_dates_text.dart';
import 'package:tplanner/l10n/app_localizations.dart';

/// Modulo per creare un nuovo viaggio o, con [tripId], modificarne uno.
///
/// È uno "Stateful" widget perché deve ricordare cosa ha scritto l'utente
/// (testi, date scelte, menu) mentre compila il modulo.
class TripFormScreen extends ConsumerStatefulWidget {
  const TripFormScreen({super.key, this.tripId});

  /// Viaggio da modificare; null per crearne uno nuovo.
  final String? tripId;

  @override
  ConsumerState<TripFormScreen> createState() => _TripFormScreenState();
}

class _TripFormScreenState extends ConsumerState<TripFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _destinationController = TextEditingController();

  DateTimeRange? _dates;
  String _timeZone = defaultTimeZone;
  String _currency = defaultCurrency;
  bool _datesMissing = false;
  bool _saving = false;

  /// In modifica: falso finché i dati del viaggio non sono caricati.
  late bool _loaded = widget.tripId == null;

  /// In modifica, con spese già scritte la valuta non si cambia.
  bool _currencyLocked = false;

  @override
  void initState() {
    super.initState();
    if (widget.tripId case final id?) _load(id);
  }

  /// Riempie il modulo con i dati del viaggio da modificare.
  Future<void> _load(String id) async {
    final repo = ref.read(tripRepositoryProvider);
    final trip = await repo.watchTrip(id).first;
    final locked = await repo.hasExpenses(id);
    if (!mounted || trip == null) return;
    // Nel database le date sono mezzanotte UTC; il calendario lavora con
    // giorni locali: si tiene solo anno, mese e giorno.
    DateTime day(DateTime d) => DateTime(d.year, d.month, d.day);
    setState(() {
      _titleController.text = trip.title;
      _destinationController.text = trip.destination;
      _dates = DateTimeRange(
        start: day(trip.startDate),
        end: day(trip.endDate),
      );
      _timeZone = trip.timeZone;
      _currency = trip.baseCurrency;
      _currencyLocked = locked;
      _loaded = true;
    });
  }

  @override
  void dispose() {
    // I controller occupano risorse: vanno liberati, come una free() in C.
    _titleController.dispose();
    _destinationController.dispose();
    super.dispose();
  }

  Future<void> _pickDates() async {
    final today = DateUtils.dateOnly(DateTime.now());
    final picked = await showDateRangePicker(
      context: context,
      calendarDelegate: const AppCalendarDelegate(),
      builder: AppTheme.datePickerBuilder,
      firstDate: DateTime(today.year - 5),
      lastDate: DateTime(today.year + 10),
      initialDateRange: _dates,
    );
    if (picked != null) {
      setState(() {
        _dates = picked;
        _datesMissing = false;
      });
    }
  }

  Future<void> _save() async {
    final formOk = _formKey.currentState!.validate();
    setState(() => _datesMissing = _dates == null);
    if (!formOk || _dates == null) return;

    final repo = ref.read(tripRepositoryProvider);
    final id = widget.tripId;
    setState(() => _saving = true);
    try {
      if (id == null) {
        await repo.createTrip(
          title: _titleController.text,
          destination: _destinationController.text,
          startDate: _dates!.start,
          endDate: _dates!.end,
          timeZone: _timeZone,
          baseCurrency: _currency,
        );
      } else {
        // Date più corte: prima si avvisa di cosa resta fuori.
        final outside = await repo.countOutsideDates(
          id,
          _dates!.start,
          _dates!.end,
        );
        if (outside.total > 0 && !await _confirmOutside(outside)) {
          if (mounted) setState(() => _saving = false);
          return;
        }
        await repo.updateTrip(
          id,
          title: _titleController.text,
          destination: _destinationController.text,
          startDate: _dates!.start,
          endDate: _dates!.end,
          timeZone: _timeZone,
          baseCurrency: _currency,
        );
      }
      // Dopo un'attesa (await) la schermata potrebbe essere già stata chiusa:
      // `mounted` dice se esiste ancora.
      if (mounted) context.pop();
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showSaveError(context, e);
    }
  }

  /// Dialogo "Fuori dalle date": vero se si salva lo stesso.
  Future<bool> _confirmOutside(OutsideDates outside) async {
    if (!mounted) return false;
    final l10n = AppLocalizations.of(context);
    final parts = [
      if (outside.stops > 0) l10n.tripOutsideStops(outside.stops),
      if (outside.items > 0) l10n.tripOutsideItems(outside.items),
      if (outside.expenses > 0) l10n.tripOutsideExpenses(outside.expenses),
    ];
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.tripOutsideTitle),
        content: Text(l10n.tripOutsideMessage(outside.total, parts.join(', '))),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.formCancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.tripFormSave),
          ),
        ],
      ),
    );
    return ok ?? false;
  }

  /// Le voci di un menu, con [current] in più se non è tra le solite
  /// (il menu vuole che il valore scelto sia tra le voci).
  static List<String> _withCurrent(List<String> common, String current) =>
      common.contains(current) ? common : [current, ...common];

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final editing = widget.tripId != null;
    if (!_loaded) {
      return Scaffold(
        appBar: AppBar(
          leading: const RoundBackButton.close(),
          title: Text(l10n.tripFormEditTitle),
        ),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      appBar: AppBar(
        // Una X invece della freccia: si chiude senza salvare.
        leading: const RoundBackButton.close(),
        title: Text(editing ? l10n.tripFormEditTitle : l10n.tripFormTitle),
        actions: [
          TextButton(
            onPressed: _saving ? null : _save,
            child: Text(l10n.tripFormSave),
          ),
        ],
      ),
      body: Form(
        key: _formKey,
        // Su iPad il modulo sta in una colonna da 840 ([side] ai lati).
        child: ContentInsets(
          builder: (context, side) => ListView(
            padding: EdgeInsets.fromLTRB(16 + side, 16, 16 + side, 16),
            children: [
              TextFormField(
                controller: _titleController,
                decoration: InputDecoration(
                  labelText: l10n.tripFormName,
                  hintText: l10n.tripFormNameHint,
                ),
                textCapitalization: TextCapitalization.sentences,
                maxLength: 100,
                validator: textValidator(context, max: 100),
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _destinationController,
                decoration: InputDecoration(
                  labelText: l10n.tripFormDestination,
                  hintText: l10n.tripFormDestinationHint,
                ),
                textCapitalization: TextCapitalization.words,
                maxLength: 200,
                validator: textValidator(context, max: 200, required: false),
              ),
              const SizedBox(height: 8),
              InkWell(
                onTap: _pickDates,
                borderRadius: BorderRadius.circular(AppShapes.field),
                child: InputDecorator(
                  decoration: InputDecoration(
                    labelText: l10n.tripFormDates,
                    errorText: _datesMissing
                        ? l10n.tripFormDatesRequired
                        : null,
                    suffixIcon: const Icon(Icons.date_range),
                  ),
                  child: Text(
                    _dates == null
                        ? l10n.tripFormDatesPick
                        : formatTripDates(context, _dates!.start, _dates!.end),
                    style: _dates == null
                        ? theme.textTheme.bodyLarge?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          )
                        : theme.textTheme.bodyLarge,
                  ),
                ),
              ),
              const SizedBox(height: 24),
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: _timeZone,
                decoration: InputDecoration(labelText: l10n.tripFormTimeZone),
                items: [
                  for (final tz in _withCurrent(commonTimeZones, _timeZone))
                    DropdownMenuItem(value: tz, child: Text(tz)),
                ],
                onChanged: (value) => setState(() => _timeZone = value!),
              ),
              const SizedBox(height: 24),
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: _currency,
                decoration: InputDecoration(
                  labelText: l10n.tripFormCurrency,
                  helperText: _currencyLocked
                      ? l10n.tripFormCurrencyLocked
                      : null,
                  helperMaxLines: 3,
                ),
                items: [
                  for (final code in _withCurrent(commonCurrencies, _currency))
                    DropdownMenuItem(value: code, child: Text(code)),
                ],
                // null: menu disattivato (vedi [_currencyLocked]).
                onChanged: _currencyLocked
                    ? null
                    : (value) => setState(() => _currency = value!),
              ),
              const SizedBox(height: 32),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                ),
                onPressed: _saving ? null : _save,
                icon: const Icon(Icons.check),
                label: Text(l10n.tripFormSave),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
