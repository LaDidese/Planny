import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../../core/money/amount_input_formatter.dart';
import '../../../core/money/money.dart';
import '../../../core/widgets/button_group.dart';
import '../../../l10n/app_localizations.dart';
import '../data/balances.dart';
import '../data/expense_split.dart';

/// Una persona nel foglio "Diviso tra".
class SplitPerson {
  SplitPerson({
    required this.id,
    this.ex = false,
    this.checked = true,
    this.shares = 1,
    String amountText = '',
  }) : amount = TextEditingController(text: amountText);

  /// `Members.id` (l'uid).
  final String id;

  /// Non è più membro: si può solo togliere, e tolto non si rimette.
  final bool ex;
  bool checked;

  /// Le quote con [SplitMode.shares], da 1 in su.
  int shares;

  /// L'importo con [SplitMode.amounts], nella valuta pagata.
  final TextEditingController amount;
}

/// La divisione mentre si modifica la spesa: chi c'è, come si divide e, per
/// ognuno, quote e importo. Avvisa chi ascolta a ogni cambiamento (come una
/// callback in C), così modulo e foglio restano allineati.
class SplitDraft extends ChangeNotifier {
  SplitDraft._(this._mode, this._people) {
    for (final person in _people) {
      person.amount.addListener(_amountChanged);
    }
  }

  /// Tutti i membri attivi ([activeIds]), in parti uguali.
  factory SplitDraft.everyone(List<String> activeIds) => SplitDraft._(
    SplitMode.equal,
    [for (final id in activeIds) SplitPerson(id: id)],
  );

  /// La divisione salvata [split]: i membri attivi (spuntati se sono nella
  /// divisione), poi gli ex membri che ci sono, spuntati. Gli importi si
  /// scrivono nella valuta pagata [currency].
  factory SplitDraft.fromSplit(
    ExpenseSplit split, {
    required List<String> activeIds,
    required String currency,
  }) {
    final saved = {for (final m in split.members) m.id: m};
    SplitPerson person(String id, {required bool ex}) {
      final member = saved[id];
      return SplitPerson(
        id: id,
        ex: ex,
        checked: member != null,
        shares: member?.shares ?? 1,
        amountText: member?.amountMinor == null
            ? ''
            : amountFieldText(member!.amountMinor!, currency),
      );
    }

    return SplitDraft._(split.mode, [
      for (final id in activeIds) person(id, ex: false),
      for (final m in split.members)
        if (!activeIds.contains(m.id)) person(m.id, ex: true),
    ]);
  }

  SplitMode _mode;
  final List<SplitPerson> _people;
  final _removed = <SplitPerson>[];
  bool _touched = false;

  SplitMode get mode => _mode;

  /// Le persone nel foglio, nell'ordine in cui si mostrano.
  List<SplitPerson> get people => List.unmodifiable(_people);

  List<SplitPerson> get checked => [
    for (final person in _people)
      if (person.checked) person,
  ];

  /// L'utente ha cambiato qualcosa.
  bool get touched => _touched;

  /// Tutti i membri attivi spuntati, e nessun ex membro.
  bool get everyone => _people.every((p) => p.checked && !p.ex);

  void _changed() {
    _touched = true;
    notifyListeners();
  }

  void _amountChanged() {
    if (_mode == SplitMode.amounts) _changed();
  }

  set mode(SplitMode value) {
    if (value == _mode) return;
    _mode = value;
    _changed();
  }

  /// Spunta o toglie [person]; l'ultima spuntata resta. Un ex membro tolto
  /// esce dal foglio.
  void toggle(SplitPerson person) {
    if (person.checked && checked.length == 1) return;
    if (person.ex) {
      _people.remove(person);
      // Il campo può essere ancora sullo schermo: si chiude in dispose.
      _removed.add(person);
    } else {
      person.checked = !person.checked;
    }
    _changed();
  }

  void setShares(SplitPerson person, int shares) {
    if (shares < 1 || shares == person.shares) return;
    person.shares = shares;
    _changed();
  }

  /// La somma degli importi delle persone spuntate in [currency] (un campo
  /// vuoto vale zero), o null se un campo non si legge.
  int? amountsTotal(String currency) {
    var total = 0;
    for (final person in checked) {
      final text = person.amount.text.trim();
      if (text.isEmpty) continue;
      final amount = parseAmount(text, currency);
      if (amount == null) return null;
      total += amount;
    }
    return total;
  }

  /// Quanto manca (positivo) o avanza (negativo) perché gli importi facciano
  /// [amountMinor]; null se non si può dire o se il modo non è
  /// [SplitMode.amounts].
  int? amountsGap(int? amountMinor, String currency) {
    if (_mode != SplitMode.amounts || amountMinor == null) return null;
    final total = amountsTotal(currency);
    return total == null ? null : amountMinor - total;
  }

  /// true se si può salvare con l'importo [amountMinor] in [currency]: con
  /// [SplitMode.amounts] gli importi devono fare esattamente il totale, e il
  /// totale non può essere zero.
  bool isComplete(int? amountMinor, String currency) {
    if (checked.isEmpty) return false;
    if (_mode != SplitMode.amounts) return true;
    return amountMinor != null &&
        amountMinor > 0 &&
        amountsTotal(currency) == amountMinor;
  }

  /// La divisione da salvare. Va chiamata solo se [isComplete].
  ExpenseSplit toSplit({
    required String payerName,
    required String Function(String id) nameOf,
    required String currency,
  }) {
    return ExpenseSplit(
      payerName: payerName,
      mode: _mode,
      members: [
        for (final person in checked)
          SplitMember(
            id: person.id,
            name: nameOf(person.id),
            shares: _mode == SplitMode.shares ? person.shares : null,
            amountMinor: _mode == SplitMode.amounts
                ? (person.amount.text.trim().isEmpty
                      ? 0
                      : parseAmount(person.amount.text, currency))
                : null,
          ),
      ],
    );
  }

  /// La quota di ognuno con [SplitMode.shares] su [baseAmountMinor] (nella
  /// valuta del viaggio), come nei saldi: per difetto, con i centesimi che
  /// avanzano a [payerId].
  Map<String, int> sharesPreview({
    required int baseAmountMinor,
    required String? payerId,
  }) {
    final split = ExpenseSplit(
      payerName: '',
      mode: SplitMode.shares,
      members: [
        for (final person in checked)
          SplitMember(id: person.id, name: '', shares: person.shares),
      ],
    );
    return sharesOf(
          split,
          baseAmountMinor: baseAmountMinor,
          amountMinor: baseAmountMinor,
          payerId: payerId ?? '',
        ) ??
        const {};
  }

  @override
  void dispose() {
    for (final person in [..._people, ..._removed]) {
      person.amount.dispose();
    }
    super.dispose();
  }
}

/// Il testo "Restano X" / "Troppo di X" per lo scarto [gap], o null se gli
/// importi tornano.
String? splitGapText(AppLocalizations l10n, int? gap, String currency) {
  if (gap == null || gap == 0) return null;
  return gap > 0
      ? l10n.splitLeft(formatMoney(gap, currency))
      : l10n.splitOver(formatMoney(-gap, currency));
}

/// Foglio dal basso "Diviso tra": chi divide la spesa e come. Modifica
/// [draft] mentre si usa; si chiude con "Fatto" o scorrendo in basso.
///
/// [amountMinor] è l'importo nella valuta pagata [currency]; [baseAmountMinor]
/// lo stesso nella valuta del viaggio [baseCurrency] (null se manca il
/// cambio): serve alle quote accanto ai nomi.
Future<void> showSplitSheet(
  BuildContext context, {
  required SplitDraft draft,
  required String Function(String id) nameOf,
  required int? amountMinor,
  required String currency,
  required int? baseAmountMinor,
  required String baseCurrency,
  required String? payerId,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (context) => _SplitSheet(
      draft: draft,
      nameOf: nameOf,
      amountMinor: amountMinor,
      currency: currency,
      baseAmountMinor: baseAmountMinor,
      baseCurrency: baseCurrency,
      payerId: payerId,
    ),
  );
}

class _SplitSheet extends StatelessWidget {
  const _SplitSheet({
    required this.draft,
    required this.nameOf,
    required this.amountMinor,
    required this.currency,
    required this.baseAmountMinor,
    required this.baseCurrency,
    required this.payerId,
  });

  final SplitDraft draft;
  final String Function(String id) nameOf;
  final int? amountMinor;
  final String currency;
  final int? baseAmountMinor;
  final String baseCurrency;
  final String? payerId;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: draft,
      builder: (context, _) {
        final shares = draft.mode == SplitMode.shares && baseAmountMinor != null
            ? draft.sharesPreview(
                baseAmountMinor: baseAmountMinor!,
                payerId: payerId,
              )
            : const <String, int>{};
        final gap = splitGapText(
          l10n,
          draft.amountsGap(amountMinor, currency),
          currency,
        );
        final onlyOne = draft.checked.length == 1;
        return Padding(
          // Sopra la tastiera dei campi degli importi.
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(0, 0, 0, 16),
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppShapes.inset,
                ),
                child: Text(
                  l10n.expenseSplit,
                  style: theme.textTheme.titleLarge,
                ),
              ),
              const SizedBox(height: 16),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppShapes.inset,
                ),
                child: ChoiceButtonGroup<SplitMode>(
                  choices: [
                    ButtonGroupChoice(
                      value: SplitMode.equal,
                      label: l10n.splitModeEqual,
                    ),
                    ButtonGroupChoice(
                      value: SplitMode.shares,
                      label: l10n.splitModeShares,
                    ),
                    ButtonGroupChoice(
                      value: SplitMode.amounts,
                      label: l10n.splitModeAmounts,
                    ),
                  ],
                  selected: draft.mode,
                  onChanged: (mode) => draft.mode = mode,
                ),
              ),
              const SizedBox(height: 8),
              for (final person in draft.people)
                _PersonTile(
                  key: ValueKey('split-person-${person.id}'),
                  person: person,
                  name: nameOf(person.id),
                  mode: draft.mode,
                  currency: currency,
                  share: shares[person.id] == null
                      ? null
                      : formatMoney(shares[person.id]!, baseCurrency),
                  onToggle: person.checked && onlyOne
                      ? null
                      : () => draft.toggle(person),
                  onShares: (value) => draft.setShares(person, value),
                ),
              // Con gli importi la riga c'è sempre (vuota se tornano):
              // "Fatto" non salta.
              if (draft.mode == SplitMode.amounts)
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppShapes.inset,
                    8,
                    AppShapes.inset,
                    0,
                  ),
                  child: Text(
                    gap ?? '',
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: theme.colorScheme.error,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              const SizedBox(height: AppSpacing.field),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppShapes.inset,
                ),
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                  ),
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(l10n.splitDone),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Una persona del foglio: la casella con il nome e, se è spuntata, il
/// contatore delle quote o il campo dell'importo.
class _PersonTile extends StatelessWidget {
  const _PersonTile({
    super.key,
    required this.person,
    required this.name,
    required this.mode,
    required this.currency,
    required this.share,
    required this.onToggle,
    required this.onShares,
  });

  final SplitPerson person;
  final String name;
  final SplitMode mode;
  final String currency;

  /// Quanto gli tocca con le quote, già scritto.
  final String? share;

  /// null: non si può togliere (è l'ultima spuntata).
  final VoidCallback? onToggle;
  final ValueChanged<int> onShares;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final tabular = const [FontFeature.tabularFigures()];
    Widget? trailing;
    if (person.checked && mode == SplitMode.shares) {
      trailing = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: l10n.splitSharesLess(name),
            onPressed: person.shares > 1
                ? () => onShares(person.shares - 1)
                : null,
            icon: const Icon(Icons.remove),
          ),
          SizedBox(
            width: 24,
            child: Text(
              '${person.shares}',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium?.copyWith(
                fontFeatures: tabular,
              ),
            ),
          ),
          IconButton(
            tooltip: l10n.splitSharesMore(name),
            onPressed: () => onShares(person.shares + 1),
            icon: const Icon(Icons.add),
          ),
        ],
      );
    } else if (person.checked && mode == SplitMode.amounts) {
      trailing = SizedBox(
        width: 128,
        child: Semantics(
          label: l10n.splitAmountOf(name),
          child: TextField(
            key: ValueKey('split-amount-${person.id}'),
            controller: person.amount,
            onTapOutside: (_) => FocusScope.of(context).unfocus(),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [
              AmountInputFormatter(decimals: currencyDecimals(currency)),
            ],
            textAlign: TextAlign.end,
            style: TextStyle(fontFeatures: tabular),
            decoration: InputDecoration(
              isDense: true,
              hintText: '0',
              suffixText: currency,
            ),
          ),
        ),
      );
    }
    return CheckboxListTile(
      value: person.checked,
      onChanged: onToggle == null ? null : (_) => onToggle!(),
      controlAffinity: ListTileControlAffinity.leading,
      contentPadding: const EdgeInsets.symmetric(horizontal: AppShapes.inset),
      title: Text(
        name,
        style: person.ex
            ? TextStyle(color: theme.colorScheme.onSurfaceVariant)
            : null,
      ),
      subtitle: share == null
          ? null
          : Text(share!, style: TextStyle(fontFeatures: tabular)),
      secondary: trailing,
    );
  }
}
