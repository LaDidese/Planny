import 'package:material_ui/material_ui.dart';

import '../../../core/database/app_database.dart';
import '../../../core/money/money.dart';
import '../../../core/widgets/icon_square.dart';
import '../../../l10n/app_localizations.dart';
import '../data/balances.dart';
import 'expense_category_style.dart';

/// Una spesa nell'elenco: icona della categoria, nota (o nome della
/// categoria) e, a destra, l'importo nella valuta del viaggio con sotto,
/// se diverso, quello pagato.
///
/// Nei viaggi condivisi sotto il titolo c'è "Pagato da Marco" con accanto
/// cosa riguarda chi usa il telefono ("Devi 33,33 €"). Un rimborso ha
/// un'icona sua e il titolo "Marco → Davide · rimborso".
class ExpenseTile extends StatelessWidget {
  const ExpenseTile({
    super.key,
    required this.expense,
    required this.baseCurrency,
    required this.onTap,
    this.onReceipt,
    this.receiptElsewhere,
    this.settlementTitle,
    this.paidBy,
    this.involvement,
    this.needsFixing = false,
  });

  final Expense expense;
  final String baseCurrency;
  final VoidCallback onTap;

  /// Apre lo scontrino; null se la spesa non ne ha uno.
  final VoidCallback? onReceipt;

  /// "File sul telefono di …": il pulsante dello scontrino è spento.
  final String? receiptElsewhere;

  /// "Marco → Davide · rimborso": la riga è un rimborso.
  final String? settlementTitle;

  /// "Pagato da Marco", nei viaggi condivisi (mai per un rimborso).
  final String? paidBy;

  /// Che cosa significa la riga per chi usa il telefono; niente con
  /// [InvolvementKind.none].
  final Involvement? involvement;

  /// Non conta nei saldi: sotto il titolo "Divisione da sistemare".
  final bool needsFixing;

  /// Il testo di [involvement] e il suo colore: `primary` per ciò che si
  /// deve ricevere, `error` per ciò che si deve.
  (String, Color)? _involvementText(BuildContext context) {
    final involvement = this.involvement;
    if (involvement == null) return null;
    final l10n = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    final amount = formatMoney(involvement.amountMinor, baseCurrency);
    return switch (involvement.kind) {
      InvolvementKind.lent => (l10n.involvementLent(amount), colors.primary),
      InvolvementKind.owes => (l10n.involvementOwes(amount), colors.error),
      InvolvementKind.gave => (
        l10n.involvementGave(amount),
        colors.onSurfaceVariant,
      ),
      InvolvementKind.received => (
        l10n.involvementReceived(amount),
        colors.onSurfaceVariant,
      ),
      InvolvementKind.none => null,
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = categoryStyle(context, expense.category);
    final settlementTitle = this.settlementTitle;
    final onReceipt = this.onReceipt;
    final small = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final involvement = _involvementText(context);
    final paidBy = this.paidBy;
    final lines = <Widget>[
      // "Pagato da Marco · Devi 33,33 €": una frase sola, che va a capo.
      if (paidBy != null || involvement != null)
        Text.rich(
          TextSpan(
            children: [
              if (paidBy != null) TextSpan(text: paidBy),
              if (paidBy != null && involvement != null)
                const TextSpan(text: ' · '),
              if (involvement case (final text, final color))
                TextSpan(
                  text: text,
                  style: TextStyle(color: color, fontWeight: FontWeight.w600),
                ),
            ],
          ),
          style: small,
        ),
      if (expense.fxProvisional)
        Text(AppLocalizations.of(context).expenseRateProvisional, style: small),
      if (receiptElsewhere case final label?) Text(label, style: small),
      if (needsFixing)
        Row(
          children: [
            Icon(Icons.error_outline, size: 16, color: theme.colorScheme.error),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                AppLocalizations.of(context).splitNeedsFixing,
                style: small?.copyWith(color: theme.colorScheme.error),
              ),
            ),
          ],
        ),
    ];

    return ListTile(
      contentPadding: const EdgeInsetsDirectional.only(start: 16, end: 12),
      leading: settlementTitle != null
          ? IconSquare(
              Icons.swap_horiz,
              background: theme.colorScheme.surfaceContainerHighest,
              foreground: theme.colorScheme.onSurfaceVariant,
            )
          : IconSquare(
              style.icon,
              background: style.fill,
              foreground: style.onFill,
            ),
      title: Text(
        settlementTitle ?? expense.note ?? style.label,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      // Cambio di riserva: si aggiorna da solo quando c'è rete.
      subtitle: lines.isEmpty
          ? null
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: lines,
            ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (onReceipt != null)
            IconButton(
              tooltip: AppLocalizations.of(context).receiptTitle,
              icon: const Icon(Icons.receipt_long, size: 20),
              onPressed: receiptElsewhere == null ? onReceipt : null,
            ),
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                formatMoney(expense.baseAmountMinor, baseCurrency),
                // Un rimborso non conta nel totale del giorno: in grigio.
                style: theme.textTheme.titleMedium?.copyWith(
                  color: settlementTitle != null
                      ? theme.colorScheme.onSurfaceVariant
                      : null,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              if (expense.currency != baseCurrency)
                Text(
                  formatMoney(expense.amountMinor, expense.currency),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
        ],
      ),
      onTap: onTap,
    );
  }
}
