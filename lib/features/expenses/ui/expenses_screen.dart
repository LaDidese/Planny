import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tplanner/app/container_transform.dart';
import 'package:tplanner/app/theme.dart';
import 'package:tplanner/core/money/money.dart';
import 'package:tplanner/core/utils/clock.dart';
import 'package:tplanner/core/utils/dates.dart';
import 'package:tplanner/core/widgets/content_width.dart';
import 'package:tplanner/core/widgets/list_block.dart';
import 'package:tplanner/core/widgets/page_title.dart';
import 'package:tplanner/features/expenses/data/expense_providers.dart';
import 'package:tplanner/features/expenses/data/expense_summary.dart';
import 'package:tplanner/features/expenses/ui/expense_summary_card.dart';
import 'package:tplanner/features/expenses/ui/expense_tile.dart';
import 'package:tplanner/features/members/data/files_elsewhere.dart';
import 'package:tplanner/features/trips/data/trip_providers.dart';
import 'package:tplanner/l10n/app_localizations.dart';

/// Scheda Spese: totale del viaggio con la ripartizione per categoria e,
/// sotto, le spese raggruppate per giorno (il più recente prima).
class ExpensesScreen extends ConsumerWidget {
  const ExpensesScreen({super.key, required this.tripId});

  final String tripId;

  String get _base => '/trips/$tripId/expenses';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final expenses = ref.watch(expensesProvider(tripId));
    final trip = ref.watch(tripProvider(tripId));
    final elsewhere = ref.watch(expensesElsewhereProvider(tripId));
    // Si aspetta anche di sapere quali scontrini mancano: le righe non
    // crescono dopo essere comparse.
    final checking = !elsewhere.hasValue && !elsewhere.hasError;

    final Widget body;
    if (expenses.hasError || trip.hasError) {
      final error = expenses.hasError ? expenses.error : trip.error;
      body = _UnderTitle(child: Center(child: Text(error.toString())));
    } else if (!expenses.hasValue || !trip.hasValue || checking) {
      body = const _UnderTitle(
        child: Center(child: CircularProgressIndicator()),
      );
    } else if (expenses.requireValue.isEmpty || trip.requireValue == null) {
      body = const _UnderTitle(child: _EmptyExpenses());
    } else {
      final list = expenses.requireValue;
      final baseCurrency = trip.requireValue!.baseCurrency;
      final today = calendarDateUtc(ref.watch(clockProvider)());
      body = ContentInsets(
        // Su iPad nella colonna da 840 ([side] ai lati).
        builder: (context, side) => ListView(
          // Spazio in fondo: il FAB non copre l'ultima riga.
          padding: EdgeInsets.fromLTRB(side, 0, side, AppSpacing.fabClearance),
          children: [
            PageTitle(l10n.tabExpenses),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.block),
              child: ExpenseSummaryCard(
                expenses: list,
                baseCurrency: baseCurrency,
              ),
            ),
            for (final group in groupByDay(list))
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.block,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 8),
                    SectionHeader.inBlock(
                      _dayLabel(context, group.day, today),
                      trailing: Padding(
                        padding: const EdgeInsetsDirectional.only(end: 12),
                        child: Text(
                          formatMoney(group.totalBaseMinor, baseCurrency),
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                              ),
                        ),
                      ),
                    ),
                    ListBlock(
                      children: [
                        for (final e in group.expenses)
                          ExpenseTile(
                            expense: e,
                            baseCurrency: baseCurrency,
                            onTap: () => context.push('$_base/${e.id}'),
                            receiptElsewhere:
                                elsewhere.value?.containsKey(e.id) ?? false
                                ? fileElsewhereLabel(
                                    l10n,
                                    elsewhere.value![e.id],
                                  )
                                : null,
                            onReceipt: e.receiptFileName == null
                                ? null
                                : () => context.push('$_base/${e.id}/receipt'),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
          ],
        ),
      );
    }

    // Uno Scaffold interno solo per il pulsante: la barra in alto con il
    // nome del viaggio è già nella cornice (TripShell).
    // La chiave fa ripartire il controllo anche passando a un altro viaggio
    // (il router conserva la scheda e riuserebbe lo stato).
    return _UpdateRatesOnOpen(
      key: ValueKey(tripId),
      child: Scaffold(
        // Su iPad dentro la colonna da 840, in basso a destra.
        floatingActionButtonLocation: AppLayout.fabLocation,
        floatingActionButton: Builder(
          // Il contesto del pulsante: da qui nasce il modulo.
          builder: (fabContext) => FloatingActionButton.extended(
            onPressed: () {
              setFabOrigin(fabContext, '$_base/new');
              context.push('$_base/new');
            },
            icon: const Icon(Icons.add),
            label: Text(l10n.expensesNew),
          ),
        ),
        body: body,
      ),
    );
  }

  /// "Oggi" o la data breve in italiano con l'iniziale maiuscola.
  static String _dayLabel(BuildContext context, DateTime day, DateTime today) {
    if (day == today) return AppLocalizations.of(context).expensesToday;
    final text = MaterialLocalizations.of(context).formatMediumDate(day);
    return text[0].toUpperCase() + text.substring(1);
  }
}

/// Titolo grande con sotto lo stato della pagina (vuota, in caricamento,
/// errore), che occupa il resto dello schermo.
class _UnderTitle extends StatelessWidget {
  const _UnderTitle({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ContentWidth(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PageTitle(AppLocalizations.of(context).tabExpenses),
          Expanded(child: child),
        ],
      ),
    );
  }
}

class _EmptyExpenses extends StatelessWidget {
  const _EmptyExpenses();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.page * 2),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.payments_outlined,
              size: 48,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 16),
            Text(
              l10n.expensesEmpty,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            Text(
              l10n.expensesEmptyHint,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Aprendo la scheda Spese si riprova ad aggiornare i cambi provvisori.
class _UpdateRatesOnOpen extends ConsumerStatefulWidget {
  const _UpdateRatesOnOpen({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<_UpdateRatesOnOpen> createState() => _UpdateRatesOnOpenState();
}

class _UpdateRatesOnOpenState extends ConsumerState<_UpdateRatesOnOpen> {
  @override
  void initState() {
    super.initState();
    ref.read(provisionalRateUpdaterProvider).run();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
