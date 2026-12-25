import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_localizations.dart';
import '../data/expenses_table.dart';

/// Come si mostra una categoria: icona, coppia di colori M3 (riempimento e
/// testo sopra) e nome.
class CategoryStyle {
  const CategoryStyle({
    required this.icon,
    required this.fill,
    required this.onFill,
    required this.label,
  });

  final IconData icon;
  final Color fill;
  final Color onFill;
  final String label;
}

/// Lo stile di [category], dai ruoli del `ColorScheme` del tema (così
/// funziona in chiaro, in scuro e con il contrasto alto).
CategoryStyle categoryStyle(BuildContext context, ExpenseCategory category) {
  final colors = Theme.of(context).colorScheme;
  final l10n = AppLocalizations.of(context);
  return switch (category) {
    ExpenseCategory.food => CategoryStyle(
      icon: Icons.restaurant,
      fill: colors.tertiaryContainer,
      onFill: colors.onTertiaryContainer,
      label: l10n.expenseCategoryFood,
    ),
    ExpenseCategory.transport => CategoryStyle(
      icon: Icons.train,
      fill: colors.primaryContainer,
      onFill: colors.onPrimaryContainer,
      label: l10n.expenseCategoryTransport,
    ),
    ExpenseCategory.lodging => CategoryStyle(
      icon: Icons.hotel,
      fill: colors.secondaryContainer,
      onFill: colors.onSecondaryContainer,
      label: l10n.expenseCategoryLodging,
    ),
    ExpenseCategory.activities => CategoryStyle(
      icon: Icons.local_activity,
      fill: colors.tertiary,
      onFill: colors.onTertiary,
      label: l10n.expenseCategoryActivities,
    ),
    ExpenseCategory.shopping => CategoryStyle(
      icon: Icons.shopping_bag,
      fill: colors.primary,
      onFill: colors.onPrimary,
      label: l10n.expenseCategoryShopping,
    ),
    ExpenseCategory.other => CategoryStyle(
      icon: Icons.more_horiz,
      fill: colors.surfaceContainerHighest,
      onFill: colors.onSurfaceVariant,
      label: l10n.expenseCategoryOther,
    ),
  };
}
