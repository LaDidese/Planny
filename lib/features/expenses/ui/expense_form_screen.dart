import 'dart:io';

import 'package:drift/drift.dart' show BooleanExpressionOperators;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../../core/database/app_database.dart';
import '../../../core/money/amount_input_formatter.dart';
import '../../../core/money/money.dart';
import '../../../core/utils/clock.dart';
import '../../../core/utils/date_input.dart';
import '../../../core/utils/dates.dart';
import '../../../core/widgets/content_width.dart';
import '../../../core/widgets/round_back_button.dart';
import '../../../core/widgets/text_validation.dart';
import '../../../l10n/app_localizations.dart';
import '../../documents/data/document_file_store.dart';
import '../../documents/data/documents_table.dart';
import '../../documents/ui/add_document_sheet.dart';
import '../../members/data/files_elsewhere.dart';
import '../../members/data/member_providers.dart';
import '../../trips/data/trip_providers.dart';
import '../../trips/data/trip_timing.dart';
import '../data/balances.dart';
import '../data/expense_providers.dart';
import '../data/expense_repository.dart';
import '../data/expense_split.dart';
import '../data/expenses_table.dart';
import '../data/fx_rate_repository.dart';
import '../data/receipt_files.dart';
import 'currency_picker_sheet.dart';
import 'expense_category_style.dart';
import 'expense_split_rows.dart';
import 'fx_rate_row.dart';
import 'payer_sheet.dart';
import 'receipt_viewer_screen.dart';
import 'split_sheet.dart';

/// Modulo di una spesa: nuova se [expenseId] è null, altrimenti modifica
/// (con il pulsante Elimina).
///
/// Il cambio si chiede all'apertura e quando cambiano valuta o data; in
/// modifica, finché valuta e data restano quelle, si tiene il cambio
/// salvato nella spesa (anche se scritto a mano). Gli scontrini scelti qui
/// si copiano subito con un nome nuovo: se si chiude senza salvare si
/// cancellano, se si salva si cancella quello vecchio.
class ExpenseFormScreen extends ConsumerStatefulWidget {
  const ExpenseFormScreen({super.key, required this.tripId, this.expenseId});

  final String tripId;
  final String? expenseId;

  @override
  ConsumerState<ExpenseFormScreen> createState() => _ExpenseFormScreenState();
}

class _ExpenseFormScreenState extends ConsumerState<ExpenseFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _amountController = TextEditingController();
  final _noteController = TextEditingController();

  /// Letti all'apertura: in dispose non si possono più leggere i provider.
  late final ExpenseRepository _repo;
  late final FxRateRepository _rates;
  late final ReceiptFiles _receipts;

  Trip? _trip;
  Expense? _original;
  bool _filling = false;
  bool _filled = false;

  String? _currency;
  ExpenseCategory? _category;
  DateTime? _date;
  List<String> _used = const [];

  FxQuote? _quote;
  FxRateTag _tag = FxRateTag.kept;
  bool _quoteLoading = false;

  /// Cresce a ogni richiesta del cambio: una risposta vecchia (valuta o
  /// data cambiate nel frattempo) si scarta.
  int _quoteRequest = 0;

  /// Lo scontrino attuale (nome del file in `receipts/`), o null.
  String? _receipt;

  /// All'apertura: lo scontrino della spesa se è sul telefono di un altro
  /// membro, e il suo nome.
  String? _receiptElsewhere;
  String? _receiptOwner;

  /// Scontrini copiati in questa apertura del modulo.
  final _sessionReceipts = <String>{};

  bool _categoryError = false;
  bool _rateError = false;
  bool _saving = false;

  /// Il salvataggio è riuscito: gli scontrini copiati restano.
  bool _saved = false;

  /// Spese di gruppo (solo nei viaggi condivisi): i membri attivi e usciti,
  /// il proprio id, chi ha pagato e la divisione in corso.
  bool _shared = false;
  List<Member> _active = const [];
  List<Member> _removed = const [];
  String? _myId;
  String? _payerId;
  bool _payerTouched = false;

  /// Il foglio "Diviso tra" è stato aperto almeno una volta.
  bool _splitOpened = false;
  SplitDraft? _draft;

  /// La spesa aveva una divisione che questa versione non sa leggere.
  bool _storedUnreadable = false;

  bool get _isEdit => widget.expenseId != null;

  String get _baseCurrency => _trip!.baseCurrency;

  @override
  void initState() {
    super.initState();
    _repo = ref.read(expenseRepositoryProvider);
    _rates = ref.read(fxRateRepositoryProvider);
    _receipts = ref.read(receiptFilesProvider);
    // L'importo convertito si aggiorna mentre si scrive.
    _amountController.addListener(() => setState(() {}));
    ref.listenManual(
      tripProvider(widget.tripId),
      (_, _) => _fillOnce(),
      fireImmediately: true,
    );
    if (_isEdit) {
      ref.listenManual(
        expenseProvider(widget.expenseId!),
        (_, _) => _fillOnce(),
        fireImmediately: true,
      );
    }
  }

  @override
  void dispose() {
    // Chiuso senza salvare: via gli scontrini copiati adesso.
    if (!_saved) {
      for (final name in _sessionReceipts) {
        _receipts.delete(name);
      }
    }
    _amountController.dispose();
    _noteController.dispose();
    _draft?.dispose();
    super.dispose();
  }

  /// Riempie i campi la prima volta che i dati ci sono; dopo non tocca
  /// niente, per non cancellare ciò che si sta scrivendo.
  Future<void> _fillOnce() async {
    if (_filled || _filling) return;
    final trip = ref.read(tripProvider(widget.tripId)).value;
    if (trip == null) return;
    Expense? expense;
    if (_isEdit) {
      expense = ref.read(expenseProvider(widget.expenseId!)).value;
      // Un rimborso arrivato dopo l'apertura ha il suo modulo: ci pensa
      // ExpenseEditScreen.
      if (expense == null || expense.kind == ExpenseKind.settlement) return;
    }
    _filling = true;
    final used = await _repo.usedCurrencies(widget.tripId);
    final last = expense == null
        ? await _repo.lastCurrency(widget.tripId)
        : null;
    // Prima di mostrare il modulo, così lo scontrino non cambia dopo.
    final elsewhere = expense?.receiptFileName == null
        ? const <String, String?>{}
        : await findFilesElsewhere(
            trip: trip,
            files: ref.read(receiptFileStoreProvider),
            members: await _members(),
            rows: [
              (
                id: expense!.id,
                fileName: expense.receiptFileName,
                addedBy: expense.addedBy,
              ),
            ],
          );
    final shared = trip.sharedAt != null;
    final active = shared ? sortMembers(await _members()) : const <Member>[];
    final removed = shared ? await _members(removed: true) : const <Member>[];
    if (!mounted) return;

    final now = ref.read(clockProvider)();
    setState(() {
      if (shared) _fillGroup(trip, expense, active, removed);
      _trip = trip;
      _original = expense;
      _used = used;
      _filled = true;
      if (expense != null) {
        _currency = expense.currency;
        _category = expense.category;
        _date = expense.date;
        _amountController.text = amountFieldText(
          expense.amountMinor,
          expense.currency,
        );
        _noteController.text = expense.note ?? '';
        _receipt = expense.receiptFileName;
        if (elsewhere.containsKey(expense.id)) {
          _receiptElsewhere = expense.receiptFileName;
          _receiptOwner = elsewhere[expense.id];
        }
        if (expense.currency != trip.baseCurrency) {
          _quote = FxQuote(
            rate: expense.fxRateToBase,
            rateDate: expense.fxRateDate,
            source: expense.fxSource,
            fresh: false,
          );
          _tag = FxRateTag.kept;
        }
      } else {
        _currency = last ?? trip.baseCurrency;
        // Viaggio in corso: oggi; altrimenti il primo giorno.
        _date = tripTiming(trip, now).phase == TripPhase.ongoing
            ? calendarDateUtc(now)
            : calendarDateUtc(trip.startDate);
      }
    });
    if (expense == null) _requestQuote();
  }

  /// I membri del viaggio, letti una volta; con [removed] quelli usciti.
  ///
  /// Una lettura sola da Drift e non `membersProvider`: il modulo si riempie
  /// una volta e non deve cambiare sotto le dita. Chi entra o esce mentre il
  /// modulo è aperto si vede riaprendolo.
  Future<List<Member>> _members({bool removed = false}) {
    final db = ref.read(appDatabaseProvider);
    return (db.select(db.members)..where(
          (m) =>
              m.tripId.equals(widget.tripId) &
              (removed ? m.deletedAt.isNotNull() : m.deletedAt.isNull()),
        ))
        .get();
  }

  /// Chi ha pagato e la divisione all'apertura. Spesa nuova: io, tra
  /// tutti in parti uguali. Spesa salvata: quelli salvati; se la divisione
  /// manca o non si legge, si propone tutti in parti uguali.
  void _fillGroup(
    Trip trip,
    Expense? expense,
    List<Member> active,
    List<Member> removed,
  ) {
    _shared = true;
    _active = active;
    _removed = removed;
    _myId = trip.accountUid;
    final activeIds = [for (final m in active) m.id];
    if (expense == null) {
      _payerId = activeIds.contains(_myId) ? _myId : null;
    } else {
      _payerId = expense.payerId;
    }
    final stored = ExpenseSplit.tryDecode(expense?.split);
    _storedUnreadable = expense?.split != null && stored == null;
    if (activeIds.isEmpty && stored == null) return;
    _draft = stored == null
        ? SplitDraft.everyone(activeIds)
        : SplitDraft.fromSplit(
            stored,
            activeIds: activeIds,
            currency: expense!.currency,
          );
    _draft!.addListener(() => setState(() {}));
  }

  /// Il nome di [id] per lo schermo e per il salvataggio.
  String _nameOf(String id) => personName(
    id,
    active: _active,
    removed: _removed,
    expenses: [?_original],
    exMember: AppLocalizations.of(context).exMember,
  );

  /// Chi ha pagato e la divisione restano quelli salvati: viaggio non
  /// condiviso, membri non ancora sul telefono (nessuna divisione da
  /// proporre), pagatore mai scelto, o divisione illeggibile non toccata.
  bool get _keepPayerAndSplit {
    if (!_shared || _draft == null) return true;
    if (!_isEdit) return false;
    if (_payerId == null) return true;
    return _storedUnreadable && _untouchedGroup;
  }

  /// Né "Pagato da" né "Diviso tra" sono stati toccati.
  bool get _untouchedGroup =>
      !_payerTouched && !_splitOpened && !(_draft?.touched ?? false);

  /// Con "Importi diversi" che non fanno il totale non si salva.
  bool get _splitBlocksSave {
    final draft = _draft;
    if (draft == null || _keepPayerAndSplit) return false;
    final currency = _currency!;
    return !draft.isComplete(
      parseAmount(_amountController.text, currency),
      currency,
    );
  }

  Future<void> _pickPayer() async {
    final picked = await showPayerSheet(
      context,
      active: _active,
      selected: _payerId,
      myId: _myId,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _payerTouched = _payerTouched || picked != _payerId;
      _payerId = picked;
    });
  }

  Future<void> _pickSplit() async {
    final currency = _currency!;
    final amount = parseAmount(_amountController.text, currency);
    final int? base;
    if (currency == _baseCurrency) {
      base = amount;
    } else {
      final quote = _quote;
      base = amount == null || quote == null
          ? null
          : convertMinor(
              amountMinor: amount,
              from: currency,
              to: _baseCurrency,
              rate: quote.rate,
            );
    }
    FocusScope.of(context).unfocus();
    // Aperto il foglio, la divisione proposta diventa quella da salvare.
    setState(() => _splitOpened = true);
    await showSplitSheet(
      context,
      draft: _draft!,
      nameOf: _nameOf,
      amountMinor: amount,
      currency: currency,
      baseAmountMinor: base,
      baseCurrency: _baseCurrency,
      payerId: _payerId,
    );
  }

  /// Il riassunto della divisione nella riga "Diviso tra".
  String _splitSummary(AppLocalizations l10n) {
    final draft = _draft!;
    final count = draft.checked.length;
    final all = draft.everyone;
    return switch (draft.mode) {
      SplitMode.equal =>
        all ? l10n.splitAllEqual(count) : l10n.splitSomeEqual(count),
      SplitMode.shares =>
        all ? l10n.splitAllShares(count) : l10n.splitSomeShares(count),
      SplitMode.amounts =>
        all ? l10n.splitAllAmounts(count) : l10n.splitSomeAmounts(count),
    };
  }

  Widget _groupRows(AppLocalizations l10n) {
    final payerId = _payerId;
    final draft = _draft;
    final currency = _currency!;
    final String payer;
    if (payerId == null) {
      payer = l10n.expensePayerNone;
    } else if (payerId == _myId) {
      payer = l10n.expensePayerYou(_nameOf(payerId));
    } else {
      payer = _nameOf(payerId);
    }
    final amount = parseAmount(_amountController.text, currency);
    String? error;
    if (draft != null && !_keepPayerAndSplit) {
      error = splitGapText(l10n, draft.amountsGap(amount, currency), currency);
    }
    return ExpenseSplitRows(
      payer: payer,
      payerGrey: !_active.any((m) => m.id == payerId),
      // Una divisione illeggibile non si spaccia per "Tutti": finché non si
      // tocca, resta da sistemare.
      split: draft == null || (_storedUnreadable && _untouchedGroup)
          ? l10n.splitNeedsFixing
          : _splitSummary(l10n),
      splitError: error,
      onPayer: _saving || _active.isEmpty ? null : _pickPayer,
      onSplit: _saving || draft == null || payerId == null ? null : _pickSplit,
    );
  }

  /// Chiede il cambio per la valuta e la data attuali.
  Future<void> _requestQuote() async {
    final currency = _currency!;
    if (currency == _baseCurrency) {
      setState(() {
        _quote = null;
        _quoteLoading = false;
        _rateError = false;
      });
      return;
    }
    final request = ++_quoteRequest;
    setState(() {
      _quote = null;
      _quoteLoading = true;
    });
    final quote = await _rates.quote(
      from: currency,
      to: _baseCurrency,
      date: _date!,
    );
    if (!mounted || request != _quoteRequest) return;
    setState(() {
      _quote = quote;
      _tag = quote?.fresh ?? false ? FxRateTag.fresh : FxRateTag.saved;
      _quoteLoading = false;
      if (quote != null) _rateError = false;
    });
  }

  Future<void> _pickCurrency() async {
    final picked = await showCurrencyPicker(
      context,
      tripCurrency: _baseCurrency,
      used: _used,
      selected: _currency!,
    );
    if (picked == null || picked == _currency || !mounted) return;
    setState(() => _currency = picked);
    await _requestQuote();
  }

  /// Il calendario lavora con date locali: converto da e verso la
  /// mezzanotte UTC che salviamo nel database.
  static DateTime _local(DateTime utcDay) =>
      DateTime(utcDay.year, utcDay.month, utcDay.day);

  Future<void> _pickDate() async {
    final initial = _date!;
    // Anche fuori dal viaggio: il calendario include sempre la data attuale.
    final first = initial.isBefore(DateTime.utc(2000))
        ? initial
        : DateTime.utc(2000);
    final last = initial.isAfter(DateTime.utc(2100))
        ? initial
        : DateTime.utc(2100);
    final picked = await showDatePicker(
      context: context,
      calendarDelegate: const AppCalendarDelegate(),
      builder: AppTheme.datePickerBuilder,
      initialDate: _local(initial),
      firstDate: _local(first),
      lastDate: _local(last),
    );
    if (picked == null || !mounted) return;
    final day = calendarDateUtc(picked);
    if (day == _date) return;
    setState(() => _date = day);
    if (_currency != _baseCurrency) await _requestQuote();
  }

  Future<void> _writeRate() async {
    final currency = _currency!;
    final base = _baseCurrency;
    final date = _date!;
    final initial =
        _quote?.rate ?? await _repo.lastManualRate(widget.tripId, currency);
    if (!mounted) return;
    final result = await showManualRateDialog(
      context,
      currency: currency,
      baseCurrency: base,
      initial: initial,
      amountMinor: parseAmount(_amountController.text, currency),
      // BCE o mercato: il repository sceglie la fonte giusta.
      onRefresh: () => _rates.quote(from: currency, to: base, date: date),
    );
    if (result == null || !mounted) return;
    // Una richiesta ancora in corso non deve sovrascrivere questo cambio.
    _quoteRequest++;
    setState(() {
      switch (result) {
        case ManualRateResult(:final rate):
          _quote = FxQuote(
            rate: rate,
            rateDate: date,
            source: FxSource.manual,
            fresh: false,
          );
        case FetchedRateResult(:final quote):
          _quote = quote;
          _tag = FxRateTag.fresh;
      }
      _quoteLoading = false;
      _rateError = false;
    });
  }

  Future<void> _attachReceipt() async {
    final picked = await showAddDocumentSheet(context);
    if (picked == null || !mounted) return;
    try {
      final name = await _receipts.import(picked.path);
      _sessionReceipts.add(name);
      if (mounted) setState(() => _receipt = name);
    } catch (e) {
      if (!mounted) return;
      final l10n = AppLocalizations.of(context);
      final message = switch (e) {
        UnsupportedDocumentException() => l10n.documentUnsupported,
        DocumentTooLargeException() => l10n.documentTooLarge,
        _ => null,
      };
      if (message == null) {
        showSaveError(context, e);
      } else {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(message)));
      }
    }
  }

  void _openReceipt() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => ReceiptViewerScreen.file(
          tripId: widget.tripId,
          fileName: _receipt!,
        ),
      ),
    );
  }

  Future<void> _save() async {
    final currency = _currency!;
    final amountOk = _formKey.currentState!.validate();
    final needsRate = currency != _baseCurrency;
    final quote = _quote;
    setState(() {
      _categoryError = _category == null;
      _rateError = needsRate && quote == null;
    });
    if (!amountOk || _categoryError || _rateError || _splitBlocksSave) return;

    final amount = parseAmount(_amountController.text, currency)!;
    final rate = needsRate ? quote!.rate : 1.0;
    final source = needsRate ? quote!.source : FxSource.identity;
    final rateDate = needsRate ? quote!.rateDate : _date!;
    final bool provisional;
    if (!needsRate || quote!.source == FxSource.manual) {
      provisional = false;
    } else if (_tag == FxRateTag.kept) {
      // Cambio salvato con la spesa e non richiesto di nuovo: resta com'era.
      provisional = _original?.fxProvisional ?? false;
    } else {
      provisional = isProvisionalRate(
        source: quote.source,
        fresh: quote.fresh,
        date: _date!,
        today: ref.read(clockProvider)(),
      );
    }
    final baseAmount = convertMinor(
      amountMinor: amount,
      from: currency,
      to: _baseCurrency,
      rate: rate,
    );

    final keep = _keepPayerAndSplit;
    final payerId = keep ? null : _payerId;
    final split = payerId == null
        ? null
        : _draft?.toSplit(
            payerName: _nameOf(payerId),
            nameOf: _nameOf,
            currency: currency,
          );

    setState(() => _saving = true);
    try {
      if (_isEdit) {
        await _repo.updateExpense(
          widget.expenseId!,
          amountMinor: amount,
          currency: currency,
          baseAmountMinor: baseAmount,
          fxRateToBase: rate,
          fxRateDate: rateDate,
          fxSource: source,
          fxProvisional: provisional,
          category: _category!,
          date: _date!,
          note: _noteController.text,
          receiptFileName: _receipt,
          payerId: split == null ? null : payerId,
          split: split,
          keepPayerAndSplit: keep,
        );
      } else {
        await _repo.createExpense(
          tripId: widget.tripId,
          amountMinor: amount,
          currency: currency,
          baseAmountMinor: baseAmount,
          fxRateToBase: rate,
          fxRateDate: rateDate,
          fxSource: source,
          fxProvisional: provisional,
          category: _category!,
          date: _date!,
          note: _noteController.text,
          receiptFileName: _receipt,
          payerId: split == null ? null : payerId,
          split: split,
          addedBy: addedByFor(
            ref.read(tripProvider(widget.tripId)).value ?? _trip,
          ),
        );
      }
      _saved = true;
      // Salvato: via lo scontrino vecchio e quelli scelti e poi scartati.
      final old = _original?.receiptFileName;
      if (old != null && old != _receipt) await _receipts.delete(old);
      for (final name in _sessionReceipts) {
        if (name != _receipt) await _receipts.delete(name);
      }
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showSaveError(context, e);
    }
  }

  Future<void> _delete() async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        content: Text(l10n.expenseDeleteConfirm),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.formCancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.formDelete),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _saving = true);
    try {
      await _repo.deleteExpense(widget.expenseId!);
      // Come i documenti: la riga resta segnata, il file si toglie subito.
      // Quelli copiati adesso li toglie dispose.
      final old = _original?.receiptFileName;
      if (old != null) await _receipts.delete(old);
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showSaveError(context, e);
    }
  }

  String? _converted() {
    final quote = _quote;
    final currency = _currency!;
    final amount = parseAmount(_amountController.text, currency);
    if (quote == null || amount == null) return null;
    return formatMoney(
      convertMinor(
        amountMinor: amount,
        from: currency,
        to: _baseCurrency,
        rate: quote.rate,
      ),
      _baseCurrency,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final missing =
        _isEdit &&
        !_filled &&
        ref.watch(expenseProvider(widget.expenseId!)) is AsyncData<Expense?> &&
        ref.watch(expenseProvider(widget.expenseId!)).value == null;

    final Widget body;
    if (missing) {
      body = Center(child: Text(l10n.expenseNotFound));
    } else if (!_filled) {
      body = const Center(child: CircularProgressIndicator());
    } else {
      final currency = _currency!;
      body = Form(
        key: _formKey,
        // Su iPad il modulo sta in una colonna da 840 ([side] ai lati).
        child: ContentInsets(
          builder: (context, side) => ListView(
            // Il tastierino decimale di iOS non ha "Fine": si chiude scorrendo.
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: EdgeInsets.fromLTRB(16 + side, 16, 16 + side, 16),
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: TextFormField(
                      key: const ValueKey('expense-amount'),
                      controller: _amountController,
                      autofocus: !_isEdit,
                      // …o toccando fuori dal campo.
                      onTapOutside: (_) => FocusScope.of(context).unfocus(),
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      inputFormatters: [
                        AmountInputFormatter(
                          decimals: currencyDecimals(currency),
                        ),
                      ],
                      decoration: InputDecoration(
                        labelText: l10n.expenseAmount,
                      ),
                      validator: (value) {
                        final amount = parseAmount(value ?? '', currency);
                        return amount == null || amount <= 0
                            ? l10n.expenseAmountInvalid
                            : null;
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Semantics(
                    button: true,
                    label: l10n.expenseCurrency(currency),
                    excludeSemantics: true,
                    child: FilledButton.tonalIcon(
                      key: const ValueKey('expense-currency'),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 56),
                      ),
                      onPressed: _pickCurrency,
                      iconAlignment: IconAlignment.end,
                      icon: const Icon(Icons.arrow_drop_down),
                      label: Text(currency),
                    ),
                  ),
                ],
              ),
              if (currency != _baseCurrency) ...[
                const SizedBox(height: 12),
                FxRateRow(
                  currency: currency,
                  baseCurrency: _baseCurrency,
                  loading: _quoteLoading,
                  quote: _quote,
                  tag: _tag,
                  converted: _converted(),
                  showError: _rateError,
                  onEditRate: _writeRate,
                ),
              ],
              if (_shared) ...[
                const SizedBox(height: AppSpacing.field),
                _groupRows(l10n),
              ],
              const SizedBox(height: AppSpacing.field),
              Text(
                l10n.expenseCategory,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final c in ExpenseCategory.values)
                    ChoiceChip(
                      avatar: Icon(categoryStyle(context, c).icon),
                      label: Text(categoryStyle(context, c).label),
                      selected: _category == c,
                      onSelected: (_) => setState(() {
                        _category = c;
                        _categoryError = false;
                      }),
                    ),
                ],
              ),
              if (_categoryError) ...[
                const SizedBox(height: 8),
                Text(
                  l10n.expenseCategoryRequired,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.field),
              InkWell(
                onTap: _pickDate,
                borderRadius: BorderRadius.circular(AppShapes.field),
                child: InputDecorator(
                  decoration: InputDecoration(
                    labelText: l10n.expenseDate,
                    suffixIcon: const Icon(Icons.event),
                  ),
                  child: Text(
                    MaterialLocalizations.of(context)
                        .formatFullDate(_local(_date!)),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.field),
              TextFormField(
                controller: _noteController,
                decoration: InputDecoration(labelText: l10n.expenseNote),
                textCapitalization: TextCapitalization.sentences,
                maxLength: 200,
                validator: textValidator(context, max: 200, required: false),
              ),
              const SizedBox(height: 8),
              _ReceiptSection(
                fileName: _receipt,
                files: _receipts,
                elsewhere: _receipt != null && _receipt == _receiptElsewhere
                    ? fileElsewhereLabel(l10n, _receiptOwner)
                    : null,
                onAttach: _saving ? null : _attachReceipt,
                onOpen: _openReceipt,
                onRemove: _saving
                    ? null
                    : () => setState(() => _receipt = null),
              ),
              const SizedBox(height: 32),
              // "Salva" pieno a tutta larghezza, alto 48.
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                ),
                onPressed: _saving || _splitBlocksSave ? null : _save,
                icon: const Icon(Icons.check),
                label: Text(l10n.formSave),
              ),
              if (_isEdit) ...[
                const SizedBox(height: 12),
                // Azione distruttiva: testo rosso (colore "error").
                TextButton.icon(
                  onPressed: _saving ? null : _delete,
                  style: TextButton.styleFrom(
                    foregroundColor: theme.colorScheme.error,
                  ),
                  icon: const Icon(Icons.delete_outline),
                  label: Text(l10n.expenseDelete),
                ),
              ],
            ],
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        // Una X tonda invece della freccia: si chiude senza salvare.
        leading: const RoundBackButton.close(),
        title: Text(_isEdit ? l10n.expensesEdit : l10n.expensesNew),
        actions: [
          TextButton(
            onPressed: _saving || !_filled || _splitBlocksSave ? null : _save,
            child: Text(l10n.formSave),
          ),
        ],
      ),
      body: body,
    );
  }
}

/// Lo scontrino nel modulo: "Allega scontrino" se non c'è; altrimenti
/// un'anteprima piccola con Apri, Sostituisci e Togli.
class _ReceiptSection extends StatelessWidget {
  const _ReceiptSection({
    required this.fileName,
    required this.files,
    required this.elsewhere,
    required this.onAttach,
    required this.onOpen,
    required this.onRemove,
  });

  final String? fileName;
  final ReceiptFiles files;

  /// "File sul telefono di …": lo scontrino non si apre.
  final String? elsewhere;
  final VoidCallback? onAttach;
  final VoidCallback onOpen;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final name = fileName;
    if (name == null) {
      return Align(
        alignment: AlignmentDirectional.centerStart,
        child: OutlinedButton.icon(
          onPressed: onAttach,
          icon: const Icon(Icons.receipt_long_outlined),
          label: Text(l10n.expenseReceiptAttach),
        ),
      );
    }
    final isPdf = documentKindForPath(name) == DocumentKind.pdf;
    return Row(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(AppShapes.medium),
          child: SizedBox.square(
            dimension: 56,
            child: ColoredBox(
              color: theme.colorScheme.surfaceContainerHighest,
              child: isPdf
                  ? Icon(
                      Icons.picture_as_pdf_outlined,
                      color: theme.colorScheme.onSurfaceVariant,
                    )
                  : FutureBuilder<File>(
                      future: files.fileFor(name),
                      builder: (context, snapshot) => snapshot.hasData
                          ? Image.file(
                              snapshot.data!,
                              key: ValueKey(name),
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => Icon(
                                Icons.receipt_long_outlined,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            )
                          : const SizedBox.shrink(),
                    ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (elsewhere case final label?)
                Padding(
                  padding: const EdgeInsetsDirectional.only(start: 12),
                  child: Text(
                    label,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              Wrap(
                spacing: 4,
                children: [
                  TextButton(
                    onPressed: elsewhere == null ? onOpen : null,
                    child: Text(l10n.expenseReceiptOpen),
                  ),
                  TextButton(
                    onPressed: onAttach,
                    child: Text(l10n.expenseReceiptReplace),
                  ),
                  TextButton(
                    onPressed: onRemove,
                    child: Text(l10n.expenseReceiptRemove),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}
