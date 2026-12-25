import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/round_back_button.dart';
import '../../../l10n/app_localizations.dart';

/// Modulo di una spesa: nuova se [expenseId] è null, altrimenti modifica.
/// Per ora solo la pagina vuota: i campi arrivano nel passo successivo.
class ExpenseFormScreen extends StatelessWidget {
  const ExpenseFormScreen({super.key, required this.tripId, this.expenseId});

  final String tripId;
  final String? expenseId;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        leading: const RoundBackButton(),
        title: Text(expenseId == null ? l10n.expensesNew : l10n.expensesEdit),
      ),
    );
  }
}
