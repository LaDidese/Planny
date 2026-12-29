import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../../core/database/app_database.dart';
import '../../../core/money/money.dart';
import '../../../l10n/app_localizations.dart';
import '../data/expense_summary.dart';
import '../data/expenses_table.dart';
import 'expense_category_style.dart';

/// Riepilogo in cima alla scheda Spese: totale nella valuta del viaggio,
/// barra divisa per categoria e, sotto, le percentuali in parole.
class ExpenseSummaryCard extends StatelessWidget {
  const ExpenseSummaryCard({
    super.key,
    required this.expenses,
    required this.baseCurrency,
  });

  final List<Expense> expenses;
  final String baseCurrency;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final total = totalBaseMinor(expenses);
    final percent = percentByCategory(expenses);

    // Importo per categoria, dalla più grande (a parità, ordine fisso). I
    // rimborsi non sono spese: come nel totale, restano fuori.
    final amounts = <ExpenseCategory, int>{};
    for (final e in expenses) {
      if (e.kind == ExpenseKind.settlement) continue;
      amounts[e.category] = (amounts[e.category] ?? 0) + e.baseAmountMinor;
    }
    final order = percent.keys.toList()
      ..sort((a, b) {
        final cmp = amounts[b]!.compareTo(amounts[a]!);
        return cmp != 0 ? cmp : a.index.compareTo(b.index);
      });
    final breakdown = [
      for (final c in order)
        l10n.expensePercent(categoryStyle(context, c).label, percent[c]!),
    ].join(' · ');

    return Card(
      color: theme.colorScheme.surfaceContainer,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.page),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.expensesTotal,
              style: theme.textTheme.labelLarge?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              formatMoney(total, baseCurrency),
              style: theme.textTheme.headlineMedium,
            ),
            if (order.isNotEmpty) ...[
              const SizedBox(height: 16),
              // Per VoiceOver la barra è una frase sola, come il testo sotto.
              Semantics(
                // Nodo a sé: senza, la frase si unirebbe al totale.
                container: true,
                label: breakdown,
                excludeSemantics: true,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: SizedBox(
                    height: 12,
                    child: Row(
                      // Senza stretch i segmenti, vuoti, sarebbero alti 0.
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final (i, c) in order.indexed) ...[
                          if (i > 0) const SizedBox(width: 2),
                          Expanded(
                            flex: amounts[c]!,
                            child: ColoredBox(
                              color: categoryStyle(context, c).fill,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              ExcludeSemantics(
                child: Text(
                  breakdown,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
