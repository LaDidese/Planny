import 'package:material_ui/material_ui.dart';

import '../../../core/money/currencies.dart';
import '../../../core/widgets/page_title.dart';
import '../../../l10n/app_localizations.dart';

/// Foglio in basso a tutta altezza per scegliere la valuta di una spesa.
///
/// In cima la valuta del viaggio e quelle già usate ([used]), poi tutte.
/// Con la ricerca (codice o nome) resta un solo elenco filtrato. Accanto
/// alle valute che la BCE non pubblica c'è "cambio di mercato". Restituisce il
/// codice scelto, o null se il foglio si chiude.
Future<String?> showCurrencyPicker(
  BuildContext context, {
  required String tripCurrency,
  required List<String> used,
  required String selected,
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (context) => _CurrencyPicker(
      tripCurrency: tripCurrency,
      used: used,
      selected: selected,
    ),
  );
}

class _CurrencyPicker extends StatefulWidget {
  const _CurrencyPicker({
    required this.tripCurrency,
    required this.used,
    required this.selected,
  });

  final String tripCurrency;
  final List<String> used;
  final String selected;

  @override
  State<_CurrencyPicker> createState() => _CurrencyPickerState();
}

class _CurrencyPickerState extends State<_CurrencyPicker> {
  String _query = '';

  bool _matches(CurrencyInfo c) {
    final q = _query.trim().toLowerCase();
    return q.isEmpty ||
        c.code.toLowerCase().contains(q) ||
        c.nameIt.toLowerCase().contains(q);
  }

  Widget _tile(BuildContext context, CurrencyInfo c) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    final market = !ecbCurrencies.contains(c.code);
    return ListTile(
      leading: Text(
        c.code,
        style: theme.textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.w700,
        ),
      ),
      title: Text(c.nameIt),
      subtitle: market ? Text(l10n.currencyPickerMarket) : null,
      trailing: c.code == widget.selected ? const Icon(Icons.check) : null,
      selected: c.code == widget.selected,
      onTap: () => Navigator.of(context).pop(c.code),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final searching = _query.trim().isNotEmpty;
    final suggested = <CurrencyInfo>[
      for (final code in [
        widget.tripCurrency,
        ...widget.used.where((c) => c != widget.tripCurrency),
      ])
        ?currencyInfo(code),
    ];

    return SizedBox(
      // A tutta altezza: la tastiera della ricerca non copre l'elenco.
      height: MediaQuery.sizeOf(context).height,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: TextField(
              autofocus: false,
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: l10n.currencyPickerSearch,
              ),
              onChanged: (value) => setState(() => _query = value),
            ),
          ),
          Expanded(
            child: ListView(
              padding: EdgeInsets.only(
                bottom: MediaQuery.viewInsetsOf(context).bottom,
              ),
              children: searching
                  ? [
                      for (final c in allCurrencies)
                        if (_matches(c)) _tile(context, c),
                    ]
                  : [
                      SectionHeader(l10n.currencyPickerSuggested),
                      for (final c in suggested) _tile(context, c),
                      SectionHeader(l10n.currencyPickerAll),
                      for (final c in allCurrencies) _tile(context, c),
                    ],
            ),
          ),
        ],
      ),
    );
  }
}
