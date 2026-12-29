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
import 'package:tplanner/core/database/app_database.dart';
import 'package:tplanner/features/expenses/data/balances.dart';
import 'package:tplanner/features/expenses/data/expense_providers.dart';
import 'package:tplanner/features/expenses/data/expense_split.dart';
import 'package:tplanner/features/expenses/data/expense_summary.dart';
import 'package:tplanner/features/expenses/data/expenses_table.dart';
import 'package:tplanner/features/expenses/ui/balances_card.dart';
import 'package:tplanner/features/expenses/ui/expense_summary_card.dart';
import 'package:tplanner/features/expenses/ui/expense_tile.dart';
import 'package:tplanner/features/members/data/files_elsewhere.dart';
import 'package:tplanner/features/members/data/member_providers.dart';
import 'package:tplanner/features/trips/data/trip_providers.dart';
import 'package:tplanner/l10n/app_localizations.dart';

/// Scheda Spese: totale del viaggio con la ripartizione per categoria e,
/// sotto, le spese raggruppate per giorno (il più recente prima).
///
/// Nei viaggi condivisi, tra le due, la scheda Saldi; toccando "N spese da
/// sistemare" l'elenco mostra solo quelle, finché non si toglie il chip.
class ExpensesScreen extends ConsumerStatefulWidget {
  const ExpensesScreen({super.key, required this.tripId});

  final String tripId;

  @override
  ConsumerState<ExpensesScreen> createState() => _ExpensesScreenState();
}

class _ExpensesScreenState extends ConsumerState<ExpensesScreen> {
  /// L'elenco mostra solo le spese da sistemare. Non si ricorda: riaprendo
  /// l'app si vede tutto.
  bool _onlyNeedsFixing = false;

  String get tripId => widget.tripId;

  String get _base => '/trips/$tripId/expenses';

  /// Ciò che la riga dice nei viaggi condivisi: il titolo di un rimborso,
  /// "Pagato da …" e la parte di chi usa il telefono.
  ExpenseTile _tile(
    BuildContext context,
    Expense e, {
    required String baseCurrency,
    required GroupPeople? people,
    required AsyncValue<FilesElsewhere> elsewhere,
  }) {
    final l10n = AppLocalizations.of(context);
    String? settlementTitle;
    String? paidBy;
    Involvement? involvement;
    if (people != null) {
      final payerId = e.payerId;
      final myId = people.myId;
      if (e.kind == ExpenseKind.settlement && payerId != null) {
        final toId = ExpenseSplit.tryDecode(e.split)?.members.firstOrNull?.id;
        settlementTitle = l10n.settlementTitle(
          people.nameOf(payerId),
          toId == null ? people.exMember : people.nameOf(toId),
        );
      } else if (payerId != null) {
        final name = people.nameOf(payerId);
        paidBy = l10n.expensePaidBy(
          payerId == myId ? l10n.expensePayerYou(name) : name,
        );
      }
      if (myId != null) {
        final mine = involvementFor(e, myId);
        if (mine.kind != InvolvementKind.none) involvement = mine;
      }
    }
    return ExpenseTile(
      expense: e,
      baseCurrency: baseCurrency,
      settlementTitle: settlementTitle,
      paidBy: paidBy,
      involvement: involvement,
      needsFixing: people != null && needsFixing(e),
      onTap: () => context.push('$_base/${e.id}'),
      receiptElsewhere: elsewhere.value?.containsKey(e.id) ?? false
          ? fileElsewhereLabel(l10n, elsewhere.value![e.id])
          : null,
      onReceipt: e.receiptFileName == null
          ? null
          : () => context.push('$_base/${e.id}/receipt'),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final expenses = ref.watch(expensesProvider(tripId));
    final trip = ref.watch(tripProvider(tripId));
    final elsewhere = ref.watch(expensesElsewhereProvider(tripId));
    final shared = trip.value?.sharedAt != null;
    final members = ref.watch(membersProvider(tripId));
    final removed = ref.watch(removedMembersProvider(tripId));
    // Si aspetta anche di sapere quali scontrini mancano (e, nei viaggi
    // condivisi, chi sono i membri): le righe non crescono dopo essere
    // comparse.
    bool waiting(AsyncValue<Object?> value) =>
        !value.hasValue && !value.hasError;
    final checking =
        waiting(elsewhere) ||
        (shared && (waiting(members) || waiting(removed)));

    // Il filtro vale finché c'è qualcosa da sistemare; poi si spegne (anche
    // se l'elenco si svuota), così una spesa da sistemare arrivata più tardi
    // non lo riaccende da sola. (Solo un campo, senza setState: questo build
    // lo usa già spento.)
    if (_onlyNeedsFixing &&
        expenses.hasValue &&
        !expenses.requireValue.any(needsFixing)) {
      _onlyNeedsFixing = false;
    }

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
      final all = expenses.requireValue;
      final tripRow = trip.requireValue!;
      final baseCurrency = tripRow.baseCurrency;
      final today = calendarDateUtc(ref.watch(clockProvider)());
      final people = shared
          ? GroupPeople(
              active: members.value ?? const [],
              removed: removed.value ?? const [],
              expenses: all,
              myId: tripRow.accountUid,
              exMember: l10n.exMember,
            )
          : null;
      final filtering = people != null && _onlyNeedsFixing;
      final list = filtering ? all.where(needsFixing).toList() : all;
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
                expenses: all,
                baseCurrency: baseCurrency,
              ),
            ),
            if (people != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.block,
                  AppSpacing.block,
                  AppSpacing.block,
                  0,
                ),
                child: BalancesCard(
                  expenses: all,
                  people: people,
                  baseCurrency: baseCurrency,
                  onSeeTransfers: () => context.push('$_base/balances'),
                  onShowNeedsFixing: () =>
                      setState(() => _onlyNeedsFixing = true),
                ),
              ),
            if (filtering)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.page,
                  AppSpacing.block,
                  AppSpacing.page,
                  0,
                ),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: InputChip(
                    label: Text(l10n.expensesFilterNeedsFixing),
                    deleteIcon: const Icon(Icons.close, size: 18),
                    // Anche il tocco sul chip toglie il filtro, non solo la X.
                    onPressed: () => setState(() => _onlyNeedsFixing = false),
                    onDeleted: () => setState(() => _onlyNeedsFixing = false),
                  ),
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
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                        ),
                      ),
                    ),
                    ListBlock(
                      children: [
                        for (final e in group.expenses)
                          _tile(
                            context,
                            e,
                            baseCurrency: baseCurrency,
                            people: people,
                            elsewhere: elsewhere,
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
              size: 64,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(height: 16),
            Text(
              l10n.expensesEmpty,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyLarge,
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
