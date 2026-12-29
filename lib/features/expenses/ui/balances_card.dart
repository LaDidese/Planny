import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../../core/database/app_database.dart';
import '../../../core/money/money.dart';
import '../../../l10n/app_localizations.dart';
import '../data/balances.dart';
import '../data/expense_split.dart';
import '../data/expenses_table.dart';

/// Le persone di un viaggio condiviso per le schermate delle spese: i nomi
/// (anche di chi è uscito) e chi è "io".
class GroupPeople {
  const GroupPeople({
    required this.active,
    required this.removed,
    required this.expenses,
    required this.myId,
    required this.exMember,
  });

  final List<Member> active;
  final List<Member> removed;

  /// Le spese del viaggio: hanno i nomi salvati di chi non ha più la riga.
  final List<Expense> expenses;

  /// L'account del viaggio su questo telefono (`trip.accountUid`).
  final String? myId;

  /// "Ex membro", per chi non ha un nome da nessuna parte.
  final String exMember;

  String nameOf(String id) => personName(
    id,
    active: active,
    removed: removed,
    expenses: expenses,
    exMember: exMember,
  );

  /// true se [id] è un membro attivo: gli altri si mostrano in grigio.
  bool isActive(String? id) => active.any((m) => m.id == id);
}

/// Un saldo con il segno: "+42,10 €", "−30,00 €" (meno tipografico), o
/// l'importo senza segno se è zero.
String formatBalance(int amountMinor, String currency) {
  final text = formatMoney(amountMinor.abs(), currency);
  if (amountMinor > 0) return '+$text';
  if (amountMinor < 0) return '\u2212$text';
  return text;
}

/// Le persone di [balances] nell'ordine della scheda: prima chi riceve, poi
/// chi dà, ognuno dall'importo più grande (come nella specifica: +42,10,
/// −30,00, −12,10); chi è a zero in fondo. A parità di importo, per nome e
/// poi per id, così l'ordine è lo stesso su ogni telefono.
List<MapEntry<String, int>> sortedBalances(
  Map<String, int> balances,
  String Function(String id) nameOf,
) {
  int group(int amount) => amount > 0 ? 0 : (amount < 0 ? 1 : 2);
  return balances.entries.toList()..sort((a, b) {
    final byGroup = group(a.value) - group(b.value);
    if (byGroup != 0) return byGroup;
    final bySize = b.value.abs().compareTo(a.value.abs());
    if (bySize != 0) return bySize;
    final byName = nameOf(a.key)
        .toLowerCase()
        .compareTo(nameOf(b.key).toLowerCase());
    if (byName != 0) return byName;
    return a.key.compareTo(b.key);
  });
}

/// true se [uid] è tra le persone della divisione di almeno una spesa che
/// conta (non i rimborsi): solo allora "La tua parte del viaggio" ha senso.
/// Chi ha solo pagato non conta, anche se gli restano i centesimi avanzati.
bool hasOwnShare(List<Expense> expenses, String uid) => expenses.any(
  (e) =>
      e.kind == ExpenseKind.expense &&
      sharesFor(e) != null &&
      ExpenseSplit.tryDecode(e.split)!.members.any((m) => m.id == uid),
);

/// Il saldo a parole per VoiceOver: "Marco riceve 42,10 €".
String balanceSemantics(
  AppLocalizations l10n,
  String name,
  int amountMinor,
  String currency,
) {
  final amount = formatMoney(amountMinor.abs(), currency);
  if (amountMinor > 0) return l10n.balanceSemanticsGets(name, amount);
  if (amountMinor < 0) return l10n.balanceSemanticsGives(name, amount);
  return l10n.balanceSemanticsEven(name);
}

/// Una riga di saldo: nome (in grigio per chi è uscito) e importo con il
/// segno, `primary` se riceve, `error` se dà (il segno lo dice comunque).
class BalanceRow extends StatelessWidget {
  const BalanceRow({
    super.key,
    required this.name,
    required this.grey,
    required this.amountMinor,
    required this.currency,
  });

  final String name;
  final bool grey;
  final int amountMinor;
  final String currency;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final amountColor = amountMinor > 0
        ? colors.primary
        : amountMinor < 0
        ? colors.error
        : colors.onSurfaceVariant;
    Widget row(double maxWidth) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Text(
            name,
            style: theme.textTheme.bodyLarge?.copyWith(
              color: grey ? colors.onSurfaceVariant : null,
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(width: 12),
        // Un importo lungo con il testo grande si rimpicciolisce, e al
        // nome resta posto.
        ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth * 0.6),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              formatBalance(amountMinor, currency),
              style: theme.textTheme.titleMedium?.copyWith(
                color: amountColor,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ),
      ],
    );
    return Semantics(
      container: true,
      label: balanceSemantics(
        AppLocalizations.of(context),
        name,
        amountMinor,
        currency,
      ),
      excludeSemantics: true,
      child: LayoutBuilder(
        builder: (context, constraints) => row(constraints.maxWidth),
      ),
    );
  }
}

/// La propria posizione, a parole e in grande: "Devi …", "Ti devono …" o
/// "Sei pari".
class _OwnPosition extends StatelessWidget {
  const _OwnPosition({required this.amountMinor, required this.currency});

  final int amountMinor;
  final String currency;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final amount = formatMoney(amountMinor.abs(), currency);
    final (text, color) = amountMinor < 0
        ? (l10n.balancesYouOwe(amount), colors.error)
        : amountMinor > 0
        ? (l10n.balancesYouAreOwed(amount), colors.primary)
        : (l10n.balancesYouEven, colors.onSurface);
    return Text(
      text,
      style: theme.textTheme.headlineSmall?.copyWith(
        color: color,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
  }
}

/// Scheda "Saldi" sotto il riepilogo, solo nei viaggi condivisi: la propria
/// posizione e la propria parte del viaggio, il saldo degli altri, le spese
/// da sistemare e il link a "Chi dà a chi".
class BalancesCard extends StatelessWidget {
  const BalancesCard({
    super.key,
    required this.expenses,
    required this.people,
    required this.baseCurrency,
    required this.onSeeTransfers,
    required this.onShowNeedsFixing,
  });

  final List<Expense> expenses;
  final GroupPeople people;
  final String baseCurrency;
  final VoidCallback onSeeTransfers;

  /// Filtra l'elenco sulle spese da sistemare.
  final VoidCallback onShowNeedsFixing;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final myId = people.myId;
    final all = balancesOf(expenses);
    final others = sortedBalances({...all}..remove(myId), people.nameOf);
    final fixing = expenses.where(needsFixing).length;
    final showOwnShare = myId != null && hasOwnShare(expenses, myId);

    final grey = theme.colorScheme.onSurfaceVariant;
    // Le righe che si toccano hanno 8 di margine dentro l'effetto del tocco:
    // la card ne ha 8 ai lati e il testo fermo altri 8, così tutto parte
    // dalla stessa linea.
    const inset = EdgeInsets.symmetric(horizontal: 8);

    return Card(
      color: theme.colorScheme.surfaceContainer,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, AppSpacing.page, 8, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: inset,
              child: Text(
                l10n.balancesTitle,
                style: theme.textTheme.labelLarge?.copyWith(color: grey),
              ),
            ),
            const SizedBox(height: 8),
            Padding(
              padding: inset,
              child: _OwnPosition(
                amountMinor: all[myId] ?? 0,
                currency: baseCurrency,
              ),
            ),
            if (showOwnShare)
              Padding(
                padding: inset.add(const EdgeInsets.only(top: 4)),
                child: Text(
                  l10n.balancesOwnShare(
                    formatMoney(ownShareTotal(expenses, myId), baseCurrency),
                  ),
                  style: theme.textTheme.bodyMedium?.copyWith(color: grey),
                ),
              ),
            if (others.isNotEmpty)
              const Padding(padding: inset, child: Divider(height: 24)),
            for (final MapEntry(key: id, value: amount) in others)
              Padding(
                padding: inset.add(const EdgeInsets.symmetric(vertical: 4)),
                child: BalanceRow(
                  name: people.nameOf(id),
                  grey: !people.isActive(id),
                  amountMinor: amount,
                  currency: baseCurrency,
                ),
              ),
            const SizedBox(height: 8),
            if (fixing > 0)
              _LinkRow(
                icon: Icons.error_outline,
                trailing: Icons.filter_list,
                color: theme.colorScheme.error,
                text: l10n.balancesNeedsFixing(fixing),
                onTap: onShowNeedsFixing,
              ),
            _LinkRow(
              trailing: Icons.chevron_right,
              color: theme.colorScheme.primary,
              text: l10n.balancesSeeTransfers,
              onTap: onSeeTransfers,
            ),
          ],
        ),
      ),
    );
  }
}

/// Una riga della card che si tocca, alta almeno 48: testo e icone in
/// [color].
class _LinkRow extends StatelessWidget {
  const _LinkRow({
    this.icon,
    required this.trailing,
    required this.color,
    required this.text,
    required this.onTap,
  });

  final IconData? icon;
  final IconData trailing;
  final Color color;
  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final icon = this.icon;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppShapes.medium),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Row(
            children: [
              if (icon != null) ...[
                Icon(icon, size: 20, color: color),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: Text(
                  text,
                  style: theme.textTheme.labelLarge?.copyWith(color: color),
                ),
              ),
              Icon(trailing, size: 20, color: color),
            ],
          ),
        ),
      ),
    );
  }
}
