import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../../l10n/app_localizations.dart';

/// Le due righe del modulo nei viaggi condivisi: "Pagato da" e "Diviso
/// tra". Come il campo della data, ognuna apre un foglio dal basso.
class ExpenseSplitRows extends StatelessWidget {
  const ExpenseSplitRows({
    super.key,
    required this.payer,
    required this.payerGrey,
    required this.split,
    required this.splitError,
    required this.onPayer,
    required this.onSplit,
  });

  /// Il nome di chi ha pagato, o "Nessuno".
  final String payer;

  /// Il pagatore non è un membro attivo (ex membro o nessuno).
  final bool payerGrey;

  /// Il riassunto della divisione ("Tutti (4) · in parti uguali").
  final String split;

  /// "Restano X" o "Troppo di X": la divisione non si può salvare.
  final String? splitError;

  final VoidCallback? onPayer;

  /// null finché non si sa chi ha pagato.
  final VoidCallback? onSplit;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final grey = TextStyle(color: theme.colorScheme.onSurfaceVariant);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PickerFieldRow(
          key: const ValueKey('expense-payer'),
          label: l10n.expensePayer,
          value: payer,
          style: payerGrey ? grey : null,
          onTap: onPayer,
        ),
        const SizedBox(height: AppSpacing.field),
        PickerFieldRow(
          key: const ValueKey('expense-split'),
          label: l10n.expenseSplit,
          value: split,
          style: onSplit == null ? grey : null,
          errorText: splitError,
          onTap: onSplit,
        ),
      ],
    );
  }
}

/// Un campo del modulo che apre un foglio dal basso: etichetta, valore e
/// `chevron_right`, come il campo della data. Spento senza [onTap].
class PickerFieldRow extends StatelessWidget {
  const PickerFieldRow({
    super.key,
    required this.label,
    required this.value,
    required this.onTap,
    this.style,
    this.errorText,
  });

  final String label;
  final String value;
  final TextStyle? style;
  final String? errorText;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppShapes.field),
      child: InputDecorator(
        isEmpty: false,
        decoration: InputDecoration(
          labelText: label,
          errorText: errorText,
          enabled: onTap != null,
          suffixIcon: const Icon(Icons.chevron_right),
        ),
        child: Text(
          value,
          style: style,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
  }
}
