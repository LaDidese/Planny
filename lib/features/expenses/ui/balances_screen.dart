import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../../core/database/app_database.dart';
import '../../../core/money/amount_input_formatter.dart';
import '../../../core/money/money.dart';
import '../../../core/utils/clock.dart';
import '../../../core/utils/dates.dart';
import '../../../core/widgets/content_width.dart';
import '../../../core/widgets/list_block.dart';
import '../../../core/widgets/page_title.dart';
import '../../../core/widgets/round_back_button.dart';
import '../../../core/widgets/text_validation.dart';
import '../../../l10n/app_localizations.dart';
import '../../account/ui/account_screen.dart';
import '../../members/data/files_elsewhere.dart';
import '../../members/data/member_providers.dart';
import '../../trips/data/trip_providers.dart';
import '../data/balances.dart';
import '../data/expense_providers.dart';
import 'balances_card.dart';

/// Pagina Saldi (`/trips/:tripId/expenses/balances`): il saldo di ognuno e,
/// sotto, "Chi dà a chi" con "Segna come rimborsato" su ogni riga. Con
/// tutti a zero: "Siete pari".
class BalancesScreen extends ConsumerWidget {
  const BalancesScreen({super.key, required this.tripId});

  final String tripId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final expenses = ref.watch(expensesProvider(tripId));
    final trip = ref.watch(tripProvider(tripId));
    final members = ref.watch(membersProvider(tripId));
    final removed = ref.watch(removedMembersProvider(tripId));
    final values = [expenses, trip, members, removed];

    final Widget body;
    if (values.firstWhereOrNull((v) => v.hasError) case final failed?) {
      body = Center(child: Text(failed.error.toString()));
    } else if (values.any((v) => !v.hasValue)) {
      body = const Center(child: CircularProgressIndicator());
    } else if (trip.requireValue?.sharedAt == null) {
      // Un viaggio che non c'è o non è condiviso (da un link diretto): non
      // ha saldi da mostrare.
      body = const SizedBox.shrink();
    } else {
      final tripRow = trip.requireValue!;
      final all = expenses.requireValue;
      final people = GroupPeople(
        active: members.requireValue,
        removed: removed.requireValue,
        expenses: all,
        myId: tripRow.accountUid,
        exMember: l10n.exMember,
      );
      final balances = balancesOf(all);
      final transfers = settleUp(balances);
      body = _BalancesList(
        trip: tripRow,
        people: people,
        balances: sortedBalances(balances, people.nameOf),
        transfers: transfers,
      );
    }

    return Scaffold(
      appBar: AppBar(
        leading: const RoundBackButton(),
        title: Text(l10n.balancesTitle),
      ),
      body: body,
    );
  }
}

extension<T> on List<T> {
  T? firstWhereOrNull(bool Function(T) test) {
    for (final item in this) {
      if (test(item)) return item;
    }
    return null;
  }
}

class _BalancesList extends ConsumerWidget {
  const _BalancesList({
    required this.trip,
    required this.people,
    required this.balances,
    required this.transfers,
  });

  final Trip trip;
  final GroupPeople people;
  final List<MapEntry<String, int>> balances;
  final List<Transfer> transfers;

  String get _currency => trip.baseCurrency;

  /// Il dialogo con l'importo; confermato, il rimborso di oggi.
  Future<void> _markSettled(
    BuildContext context,
    WidgetRef ref,
    Transfer transfer,
  ) async {
    final from = people.nameOf(transfer.fromId);
    final to = people.nameOf(transfer.toId);
    final amount = await showDialog<int>(
      context: context,
      builder: (context) => _SettleDialog(
        names: AppLocalizations.of(context).balancesTransfer(from, to),
        maxMinor: transfer.amountMinor,
        currency: _currency,
      ),
    );
    if (amount == null || !context.mounted) return;
    try {
      await ref
          .read(expenseRepositoryProvider)
          .createSettlement(
            tripId: trip.id,
            fromId: transfer.fromId,
            fromName: from,
            toId: transfer.toId,
            toName: to,
            amountMinor: amount,
            currency: _currency,
            // Come nel modulo della spesa: il giorno di oggi sul telefono.
            date: calendarDateUtc(ref.read(clockProvider)()),
            addedBy: addedByFor(trip),
          );
    } catch (e) {
      if (context.mounted) showSaveError(context, e);
    }
  }

  /// Chi compare in una riga di "Chi dà a chi".
  _Person _person(AppLocalizations l10n, String id) {
    final name = people.nameOf(id);
    return (
      name: name,
      label: id == people.myId ? l10n.expensePayerYou(name) : name,
      grey: !people.isActive(id),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final even = transfers.isEmpty;
    return ContentInsets(
      builder: (context, side) => ListView(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.block + side,
          8,
          AppSpacing.block + side,
          AppSpacing.page + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          if (balances.isNotEmpty)
            ListBlock(
              children: [
                for (final MapEntry(key: id, value: amount) in balances)
                  ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 56),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 16,
                      ),
                      child: BalanceRow(
                        name: _person(l10n, id).label,
                        grey: !people.isActive(id),
                        amountMinor: amount,
                        currency: _currency,
                      ),
                    ),
                  ),
              ],
            ),
          if (even)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 32),
              child: Column(
                children: [
                  Icon(
                    Icons.check_circle_outline,
                    size: 64,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    l10n.balancesEven,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyLarge,
                  ),
                ],
              ),
            )
          else ...[
            const SizedBox(height: 16),
            SectionHeader.inBlock(l10n.balancesTransfers),
            ListBlock(
              children: [
                for (final transfer in transfers)
                  _TransferRow(
                    key: ValueKey(
                      'transfer-${transfer.fromId}-${transfer.toId}',
                    ),
                    from: _person(l10n, transfer.fromId),
                    to: _person(l10n, transfer.toId),
                    semanticsLabel: l10n.transferSemantics(
                      people.nameOf(transfer.fromId),
                      people.nameOf(transfer.toId),
                      formatMoney(transfer.amountMinor, _currency),
                    ),
                    amount: formatMoney(transfer.amountMinor, _currency),
                    mine:
                        transfer.fromId == people.myId ||
                        transfer.toId == people.myId,
                    onMarkSettled: () => _markSettled(context, ref, transfer),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Una persona di una riga di "Chi dà a chi": il nome (per l'iniziale), la
/// scritta sotto ("Davide (tu)") e se non è più nel viaggio.
typedef _Person = ({String name, String label, bool grey});

/// Chi dà → chi riceve, con le iniziali e l'importo a destra; sotto "Segna
/// come rimborsato", tonale solo se riguarda chi usa il telefono.
class _TransferRow extends StatelessWidget {
  const _TransferRow({
    super.key,
    required this.from,
    required this.to,
    required this.semanticsLabel,
    required this.amount,
    required this.mine,
    required this.onMarkSettled,
  });

  final _Person from;
  final _Person to;

  /// "Marco dà a Davide 30,00 €".
  final String semanticsLabel;
  final String amount;

  /// Chi usa il telefono dà o riceve.
  final bool mine;
  final VoidCallback onMarkSettled;

  /// Il diametro di `AccountInitial`.
  static const double _avatar = 40;

  /// Iniziali, freccia e importo stanno al centro di una fascia alta [band].
  Widget _column(BuildContext context, _Person person, double band) {
    final theme = Theme.of(context);
    return Column(
      children: [
        SizedBox(
          height: band,
          child: Center(
            child: AccountInitial(
              name: person.name,
              radius: _avatar / 2,
              grey: person.grey,
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          person.label,
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: person.grey ? theme.colorScheme.onSurfaceVariant : null,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final label = Text(AppLocalizations.of(context).balancesMarkSettled);
    final amountStyle = theme.textTheme.titleMedium!;
    // Alta almeno come l'iniziale, di più se il testo grande lo chiede.
    final line = MediaQuery.textScalerOf(context).scale(amountStyle.fontSize!);
    final band = math.max(_avatar, line * (amountStyle.height ?? 1.5));
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            container: true,
            label: semanticsLabel,
            excludeSemantics: true,
            child: LayoutBuilder(
              builder: (context, constraints) => Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: _column(context, from, band)),
                  SizedBox(
                    height: band,
                    child: Icon(
                      Icons.arrow_forward,
                      size: 20,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  Expanded(child: _column(context, to, band)),
                  const SizedBox(width: 12),
                  // Largo quanto serve, al massimo metà riga: oltre si
                  // rimpicciolisce.
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 4),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: band,
                        maxWidth: constraints.maxWidth / 2,
                      ),
                      child: Align(
                        widthFactor: 1,
                        heightFactor: 1,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            amount,
                            style: amountStyle.copyWith(
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: mine
                ? FilledButton.tonal(onPressed: onMarkSettled, child: label)
                : TextButton(onPressed: onMarkSettled, child: label),
          ),
        ],
      ),
    );
  }
}

/// La conferma di "Segna come rimborsato": l'importo si può abbassare per un
/// rimborso parziale, da più di zero fino a [maxMinor]. Restituisce
/// l'importo scelto.
class _SettleDialog extends StatefulWidget {
  const _SettleDialog({
    required this.names,
    required this.maxMinor,
    required this.currency,
  });

  final String names;
  final int maxMinor;
  final String currency;

  @override
  State<_SettleDialog> createState() => _SettleDialogState();
}

class _SettleDialogState extends State<_SettleDialog> {
  late final _controller = TextEditingController(
    text: amountFieldText(widget.maxMinor, widget.currency),
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  int? get _amount {
    final amount = parseAmount(_controller.text, widget.currency);
    if (amount == null || amount <= 0 || amount > widget.maxMinor) return null;
    return amount;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final amount = _amount;
    void confirm() => Navigator.of(context).pop(amount);
    return AlertDialog(
      // Il titolo dice chi dà a chi; il pulsante cosa succede.
      title: Text(widget.names),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _controller,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [
              AmountInputFormatter(decimals: currencyDecimals(widget.currency)),
            ],
            decoration: InputDecoration(
              labelText: l10n.expenseAmount,
              suffixText: widget.currency,
              helperText: l10n.balancesSettleMax(
                formatMoney(widget.maxMinor, widget.currency),
              ),
            ),
            onChanged: (_) => setState(() {}),
            onSubmitted: amount == null ? null : (_) => confirm(),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.formCancel),
        ),
        TextButton(
          onPressed: amount == null ? null : confirm,
          child: Text(l10n.balancesMarkSettled),
        ),
      ],
    );
  }
}
