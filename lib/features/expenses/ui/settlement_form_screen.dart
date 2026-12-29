import 'package:drift/drift.dart' show BooleanExpressionOperators;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../../core/database/app_database.dart';
import '../../../core/money/amount_input_formatter.dart';
import '../../../core/money/money.dart';
import '../../../core/utils/date_input.dart';
import '../../../core/utils/dates.dart';
import '../../../core/widgets/content_width.dart';
import '../../../core/widgets/round_back_button.dart';
import '../../../core/widgets/text_validation.dart';
import '../../../l10n/app_localizations.dart';
import '../../members/data/member_providers.dart';
import '../../trips/data/trip_providers.dart';
import '../data/balances.dart';
import '../data/expense_providers.dart';
import '../data/expense_repository.dart';
import '../data/expense_split.dart';
import '../data/expenses_table.dart';
import 'expense_form_screen.dart';
import 'expense_split_rows.dart';
import 'payer_sheet.dart';

/// La pagina di una riga salvata (`/trips/:tripId/expenses/:expenseId`): il
/// modulo del rimborso se la riga è un rimborso, altrimenti quello della
/// spesa. Deciso una volta, alla prima lettura che trova la riga:
/// eliminandola il modulo non cambia mentre si chiude. Finché la riga non
/// c'è, il modulo della spesa dice che non esiste, e se poi arriva con la
/// sincronizzazione si decide allora.
class ExpenseEditScreen extends ConsumerStatefulWidget {
  const ExpenseEditScreen({
    super.key,
    required this.tripId,
    required this.expenseId,
  });

  final String tripId;
  final String expenseId;

  @override
  ConsumerState<ExpenseEditScreen> createState() => _ExpenseEditScreenState();
}

class _ExpenseEditScreenState extends ConsumerState<ExpenseEditScreen> {
  ExpenseKind? _kind;

  /// La riga per ora non c'è: il tipo resta da decidere.
  bool _missing = false;
  bool _built = false;
  ProviderSubscription<AsyncValue<Expense?>>? _subscription;

  @override
  void initState() {
    super.initState();
    _listen();
  }

  /// Se la stessa pagina passa a un'altra riga (il router riusa lo stato),
  /// si decide di nuovo.
  @override
  void didUpdateWidget(ExpenseEditScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.expenseId != widget.expenseId) {
      _subscription?.close();
      _kind = null;
      _missing = false;
      _listen();
    }
  }

  @override
  void dispose() {
    _subscription?.close();
    super.dispose();
  }

  void _listen() {
    _subscription = ref.listenManual(expenseProvider(widget.expenseId), (
      _,
      expense,
    ) {
      if (_kind != null) return;
      // Un errore va al modulo della spesa. Una riga che non c'è ci va senza
      // decidere il tipo: potrebbe essere un rimborso non ancora arrivato.
      final kind = switch (expense) {
        AsyncData(:final value) => value?.kind,
        AsyncError() => ExpenseKind.expense,
        _ => null,
      };
      final missing = expense is AsyncData<Expense?> && expense.value == null;
      if (kind == null && !missing) return;
      void apply() {
        _kind = kind;
        _missing = missing;
      }

      // Dentro initState o didUpdateWidget (fireImmediately) il build arriva
      // comunque; chiamare setState in didUpdateWidget è innocuo. Dopo il
      // primo build, per le notifiche successive, setState serve.
      if (_built && mounted) {
        setState(apply);
      } else {
        apply();
      }
    }, fireImmediately: true);
  }

  @override
  Widget build(BuildContext context) {
    _built = true;
    return switch (_kind ?? (_missing ? ExpenseKind.expense : null)) {
      // La chiave: un'altra riga vuol dire un modulo nuovo, mai riusato.
      ExpenseKind.settlement => SettlementFormScreen(
        key: ValueKey(widget.expenseId),
        tripId: widget.tripId,
        expenseId: widget.expenseId,
      ),
      ExpenseKind.expense => ExpenseFormScreen(
        key: ValueKey(widget.expenseId),
        tripId: widget.tripId,
        expenseId: widget.expenseId,
      ),
      // Un attimo, il tempo di leggere la riga da Drift.
      null => Scaffold(
        appBar: AppBar(leading: const RoundBackButton.close()),
        body: const Center(child: CircularProgressIndicator()),
      ),
    };
  }
}

/// Modulo ridotto di un rimborso: chi dà, chi riceve (membri attivi,
/// diversi tra loro), importo nella valuta del viaggio e data; con Elimina.
///
/// Un ex membro già nel rimborso resta, in grigio, finché non si sceglie un
/// membro attivo al suo posto; poi non si rimette.
class SettlementFormScreen extends ConsumerStatefulWidget {
  const SettlementFormScreen({
    super.key,
    required this.tripId,
    required this.expenseId,
  });

  final String tripId;
  final String expenseId;

  @override
  ConsumerState<SettlementFormScreen> createState() =>
      _SettlementFormScreenState();
}

class _SettlementFormScreenState extends ConsumerState<SettlementFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _amountController = TextEditingController();
  late final ExpenseRepository _repo;

  Trip? _trip;
  Expense? _original;
  bool _filling = false;
  bool _filled = false;
  bool _saving = false;

  List<Member> _active = const [];
  List<Member> _removed = const [];
  String? _myId;
  String? _fromId;
  String? _toId;
  DateTime? _date;

  String get _currency => _trip!.baseCurrency;

  @override
  void initState() {
    super.initState();
    _repo = ref.read(expenseRepositoryProvider);
    _amountController.addListener(() => setState(() {}));
    ref.listenManual(
      tripProvider(widget.tripId),
      (_, _) => _fillOnce(),
      fireImmediately: true,
    );
    ref.listenManual(
      expenseProvider(widget.expenseId),
      (_, _) => _fillOnce(),
      fireImmediately: true,
    );
  }

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  /// Riempie i campi la prima volta che i dati ci sono, come il modulo
  /// della spesa: dopo non tocca niente.
  Future<void> _fillOnce() async {
    if (_filled || _filling) return;
    final trip = ref.read(tripProvider(widget.tripId)).value;
    final expense = ref.read(expenseProvider(widget.expenseId)).value;
    if (trip == null || expense == null) return;
    _filling = true;
    final active = sortMembers(await _members());
    final removed = await _members(removed: true);
    if (!mounted) return;
    setState(() {
      _trip = trip;
      _original = expense;
      _active = active;
      _removed = removed;
      _myId = trip.accountUid;
      _fromId = expense.payerId;
      _toId = ExpenseSplit.tryDecode(expense.split)?.members.firstOrNull?.id;
      _date = expense.date;
      _amountController.text = amountFieldText(
        expense.baseAmountMinor,
        trip.baseCurrency,
      );
      _filled = true;
    });
  }

  /// I membri del viaggio, letti una volta (come nel modulo della spesa);
  /// con [removed] quelli usciti.
  Future<List<Member>> _members({bool removed = false}) {
    final db = ref.read(appDatabaseProvider);
    return (db.select(db.members)..where(
          (m) =>
              m.tripId.equals(widget.tripId) &
              (removed ? m.deletedAt.isNotNull() : m.deletedAt.isNull()),
        ))
        .get();
  }

  String _nameOf(String id) => personName(
    id,
    active: _active,
    removed: _removed,
    expenses: [?_original],
    exMember: AppLocalizations.of(context).exMember,
  );

  /// Il nome per lo schermo: "Davide (tu)" per chi usa il telefono.
  String _label(AppLocalizations l10n, String? id) {
    if (id == null) return l10n.expensePayerNone;
    final name = _nameOf(id);
    return id == _myId ? l10n.expensePayerYou(name) : name;
  }

  bool get _samePerson => _fromId != null && _fromId == _toId;

  int? get _amount {
    final amount = parseAmount(_amountController.text, _currency);
    return amount == null || amount <= 0 ? null : amount;
  }

  bool get _canSave =>
      _filled &&
      !_saving &&
      _fromId != null &&
      _toId != null &&
      !_samePerson &&
      _amount != null;

  Future<void> _pick({required bool from}) async {
    final l10n = AppLocalizations.of(context);
    FocusScope.of(context).unfocus();
    final picked = await showPayerSheet(
      context,
      active: _active,
      selected: from ? _fromId : _toId,
      myId: _myId,
      title: from ? l10n.settlementFrom : l10n.settlementTo,
    );
    if (picked == null || !mounted) return;
    setState(() => from ? _fromId = picked : _toId = picked);
  }

  /// Il calendario lavora con date locali: converto da e verso la
  /// mezzanotte UTC che salviamo nel database.
  static DateTime _local(DateTime utcDay) =>
      DateTime(utcDay.year, utcDay.month, utcDay.day);

  Future<void> _pickDate() async {
    final initial = _date!;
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
    setState(() => _date = calendarDateUtc(picked));
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate() || !_canSave) return;
    final fromId = _fromId!;
    final toId = _toId!;
    setState(() => _saving = true);
    try {
      await _repo.updateSettlement(
        widget.expenseId,
        fromId: fromId,
        fromName: _nameOf(fromId),
        toId: toId,
        toName: _nameOf(toId),
        amountMinor: _amount!,
        date: _date!,
      );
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
        content: Text(l10n.settlementDeleteConfirm),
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
      await _repo.deleteExpense(widget.expenseId);
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showSaveError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final row = ref.watch(expenseProvider(widget.expenseId));
    final missing = !_filled && row is AsyncData<Expense?> && row.value == null;

    final Widget body;
    if (missing) {
      body = Center(child: Text(l10n.expenseNotFound));
    } else if (!_filled) {
      body = const Center(child: CircularProgressIndicator());
    } else {
      final grey = TextStyle(color: theme.colorScheme.onSurfaceVariant);
      final active = {for (final m in _active) m.id};
      body = Form(
        key: _formKey,
        child: ContentInsets(
          builder: (context, side) => ListView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: EdgeInsets.fromLTRB(16 + side, 16, 16 + side, 16),
            children: [
              PickerFieldRow(
                key: const ValueKey('settlement-from'),
                label: l10n.settlementFrom,
                value: _label(l10n, _fromId),
                style: active.contains(_fromId) ? null : grey,
                onTap: _saving || _active.isEmpty
                    ? null
                    : () => _pick(from: true),
              ),
              const SizedBox(height: AppSpacing.field),
              PickerFieldRow(
                key: const ValueKey('settlement-to'),
                label: l10n.settlementTo,
                value: _label(l10n, _toId),
                style: active.contains(_toId) ? null : grey,
                errorText: _samePerson ? l10n.settlementSamePerson : null,
                onTap: _saving || _active.isEmpty
                    ? null
                    : () => _pick(from: false),
              ),
              const SizedBox(height: AppSpacing.field),
              TextFormField(
                key: const ValueKey('settlement-amount'),
                controller: _amountController,
                onTapOutside: (_) => FocusScope.of(context).unfocus(),
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: [
                  AmountInputFormatter(decimals: currencyDecimals(_currency)),
                ],
                decoration: InputDecoration(
                  labelText: l10n.expenseAmount,
                  suffixText: _currency,
                ),
                validator: (value) {
                  final amount = parseAmount(value ?? '', _currency);
                  return amount == null || amount <= 0
                      ? l10n.expenseAmountInvalid
                      : null;
                },
              ),
              const SizedBox(height: AppSpacing.field),
              InkWell(
                onTap: _saving ? null : _pickDate,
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
              const SizedBox(height: 32),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                ),
                onPressed: _canSave ? _save : null,
                icon: const Icon(Icons.check),
                label: Text(l10n.formSave),
              ),
              const SizedBox(height: 12),
              TextButton.icon(
                onPressed: _saving ? null : _delete,
                style: TextButton.styleFrom(
                  foregroundColor: theme.colorScheme.error,
                ),
                icon: const Icon(Icons.delete_outline),
                label: Text(l10n.settlementDelete),
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        leading: const RoundBackButton.close(),
        title: Text(l10n.settlementEdit),
        actions: [
          TextButton(
            onPressed: _canSave ? _save : null,
            child: Text(l10n.formSave),
          ),
        ],
      ),
      body: body,
    );
  }
}
