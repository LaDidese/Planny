import 'package:material_ui/material_ui.dart';

import '../../../core/database/app_database.dart';
import '../../../core/money/money.dart';
import '../../../core/widgets/icon_square.dart';
import '../../../l10n/app_localizations.dart';
import 'expense_category_style.dart';

/// Una spesa nell'elenco: icona della categoria, nota (o nome della
/// categoria) e, a destra, l'importo nella valuta del viaggio con sotto,
/// se diverso, quello pagato.
class ExpenseTile extends StatelessWidget {
  const ExpenseTile({
    super.key,
    required this.expense,
    required this.baseCurrency,
    required this.onTap,
    this.onReceipt,
    this.receiptElsewhere,
  });

  final Expense expense;
  final String baseCurrency;
  final VoidCallback onTap;

  /// Apre lo scontrino; null se la spesa non ne ha uno.
  final VoidCallback? onReceipt;

  /// "File sul telefono di …": il pulsante dello scontrino è spento.
  final String? receiptElsewhere;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = categoryStyle(context, expense.category);
    final onReceipt = this.onReceipt;
    final lines = [
      if (expense.fxProvisional)
        AppLocalizations.of(context).expenseRateProvisional,
      ?receiptElsewhere,
    ];

    return ListTile(
      contentPadding: const EdgeInsetsDirectional.only(start: 16, end: 12),
      leading: IconSquare(
        style.icon,
        background: style.fill,
        foreground: style.onFill,
      ),
      title: Text(
        expense.note ?? style.label,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      // Cambio di riserva: si aggiorna da solo quando c'è rete.
      subtitle: lines.isEmpty
          ? null
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final line in lines)
                  Text(
                    line,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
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
                style: theme.textTheme.titleMedium,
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
