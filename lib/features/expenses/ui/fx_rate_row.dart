import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../../core/money/amount_input_formatter.dart';
import '../../../core/money/money.dart';
import '../../../l10n/app_localizations.dart';
import '../data/expenses_table.dart';
import '../data/fx_rate_repository.dart';

/// Da dove viene il cambio mostrato nella riga.
enum FxRateTag {
  /// Appena arrivato dal servizio: "aggiornato".
  fresh,

  /// Salvato prima, usato senza rete: "ultimo salvato".
  saved,

  /// Salvato con la spesa che si sta modificando: nessuna scritta.
  kept,
}

/// Scrive un cambio con al massimo 6 cifre significative, all'italiana
/// (`162,4`, `0,0061`).
String formatRate(double rate) {
  final rounded = double.parse(rate.toStringAsPrecision(6));
  return NumberFormat('#,##0.##########', 'it_IT').format(rounded);
}

/// La riga del cambio nel modulo di una spesa in un'altra valuta: importo
/// convertito, cambio usato e da dove viene, e il pulsante per scriverlo a
/// mano.
class FxRateRow extends StatelessWidget {
  const FxRateRow({
    super.key,
    required this.currency,
    required this.baseCurrency,
    required this.loading,
    required this.quote,
    required this.tag,
    required this.converted,
    required this.showError,
    required this.onEditRate,
  });

  final String currency;
  final String baseCurrency;

  /// Si sta aspettando il cambio.
  final bool loading;

  /// Il cambio scelto (null: non c'è, va scritto a mano).
  final FxQuote? quote;
  final FxRateTag tag;

  /// L'importo già convertito e scritto (`≈ 2.030 ¥`), o null.
  final String? converted;

  /// "Salva" è stato toccato senza un cambio: lo si dice in rosso.
  final bool showError;
  final VoidCallback onEditRate;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final quote = this.quote;

    final List<Widget> lines;
    final Widget? action;
    if (loading) {
      lines = [
        Row(
          children: [
            const SizedBox.square(
              dimension: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: 12),
            Text(l10n.expenseRateLoading, style: theme.textTheme.bodyMedium),
          ],
        ),
      ];
      action = null;
    } else if (quote == null) {
      lines = [
        Text(l10n.expenseRateMissing, style: theme.textTheme.bodyMedium),
        if (showError)
          Text(
            l10n.expenseRateRequired,
            style: theme.textTheme.bodySmall?.copyWith(color: colors.error),
          ),
      ];
      action = TextButton(
        onPressed: onEditRate,
        child: Text(l10n.expenseRateWrite),
      );
    } else {
      // Nel verso in cui il numero è almeno 1: "1 EUR = 27.000 VND" e non
      // "1 VND = 0,000037 EUR".
      final rateText = quote.rate >= 1
          ? l10n.expenseRateLine(currency, formatRate(quote.rate), baseCurrency)
          : l10n.expenseRateLine(
              baseCurrency,
              formatRate(1 / quote.rate),
              currency,
            );
      final String detail;
      if (quote.source == FxSource.manual) {
        detail = '$rateText · ${l10n.expenseRateManual}';
      } else {
        final date = MaterialLocalizations.of(context).formatShortMonthDay(
          DateTime(
            quote.rateDate.year,
            quote.rateDate.month,
            quote.rateDate.day,
          ),
        );
        final origin = switch (tag) {
          FxRateTag.fresh => ' · ${l10n.expenseRateFresh}',
          FxRateTag.saved => ' · ${l10n.expenseRateSaved}',
          FxRateTag.kept => '',
        };
        final from = quote.source == FxSource.market
            ? l10n.expenseRateMarket(date)
            : l10n.expenseRateEcb(date);
        detail = '$rateText · $from$origin';
      }
      lines = [
        if (converted case final converted?)
          Text(
            l10n.expenseConverted(converted),
            style: theme.textTheme.titleMedium,
          ),
        Text(
          detail,
          style: theme.textTheme.bodySmall?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
      ];
      action = TextButton(
        onPressed: onEditRate,
        child: Text(l10n.expenseRateFix),
      );
    }

    return Container(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 8, 12),
      decoration: BoxDecoration(
        color: colors.surfaceContainer,
        borderRadius: BorderRadius.circular(AppShapes.medium),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 2,
              children: lines,
            ),
          ),
          ?action,
        ],
      ),
    );
  }
}

/// Cosa si è scelto nel dialogo del cambio.
sealed class RateDialogResult {
  const RateDialogResult();
}

/// Cambio scritto a mano (quante unità della valuta del viaggio vale una
/// unità della valuta pagata).
class ManualRateResult extends RateDialogResult {
  const ManualRateResult(this.rate);
  final double rate;
}

/// Cambio appena scaricato (BCE o mercato) con "Aggiorna cambio".
class FetchedRateResult extends RateDialogResult {
  const FetchedRateResult(this.quote);
  final FxQuote quote;
}

/// Dialogo per scrivere il cambio a mano. Si scrive nel verso che si
/// preferisce ("1 EUR in VND" oppure "1 VND in EUR", con "Inverti"); parte dal
/// verso in cui [initial] è almeno 1, o da "1 [baseCurrency] in [currency]"
/// se non c'è un cambio. Con [amountMinor] mostra in diretta l'importo
/// convertito.
///
/// Con [onRefresh] c'è anche "Aggiorna cambio": chiede il cambio al
/// servizio e, se arriva dalla rete, chiude il dialogo con quello; senza rete
/// avvisa e il dialogo resta aperto. Restituisce null se si annulla.
Future<RateDialogResult?> showManualRateDialog(
  BuildContext context, {
  required String currency,
  required String baseCurrency,
  double? initial,
  int? amountMinor,
  Future<FxQuote?> Function()? onRefresh,
}) {
  return showDialog<RateDialogResult>(
    context: context,
    builder: (context) => _ManualRateDialog(
      currency: currency,
      baseCurrency: baseCurrency,
      initial: initial,
      amountMinor: amountMinor,
      onRefresh: onRefresh,
    ),
  );
}

class _ManualRateDialog extends StatefulWidget {
  const _ManualRateDialog({
    required this.currency,
    required this.baseCurrency,
    required this.initial,
    required this.amountMinor,
    required this.onRefresh,
  });

  final String currency;
  final String baseCurrency;
  final double? initial;
  final int? amountMinor;
  final Future<FxQuote?> Function()? onRefresh;

  @override
  State<_ManualRateDialog> createState() => _ManualRateDialogState();
}

class _ManualRateDialogState extends State<_ManualRateDialog> {
  /// true: si scrive "1 [baseCurrency] = … [currency]".
  late bool _baseFirst = widget.initial == null || widget.initial! < 1;

  // Senza punto delle migliaia: "28.000" si rileggerebbe come 28.
  late final _controller = TextEditingController(
    text: widget.initial == null
        ? ''
        : NumberFormat('0.##########', 'it_IT').format(
            double.parse(
              (_baseFirst ? 1 / widget.initial! : widget.initial!)
                  .toStringAsPrecision(6),
            ),
          ),
  );
  bool _invalid = false;

  /// "Aggiorna dalla BCE" in corso, e se l'ultimo tentativo è andato a vuoto.
  bool _refreshing = false;
  bool _offline = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Il cambio come lo salva la spesa, dal numero scritto; null se non valido.
  double? get _rate {
    final value = parseRate(_controller.text);
    if (value == null) return null;
    return _baseFirst ? 1 / value : value;
  }

  void _use() {
    final rate = _rate;
    if (rate == null) {
      setState(() => _invalid = true);
      return;
    }
    Navigator.of(context).pop(ManualRateResult(rate));
  }

  Future<void> _refresh(Future<FxQuote?> Function() onRefresh) async {
    setState(() {
      _refreshing = true;
      _offline = false;
    });
    final quote = await onRefresh();
    if (!mounted) return;
    // Solo un cambio arrivato adesso dalla rete conta come aggiornato.
    if (quote != null && quote.fresh) {
      Navigator.of(context).pop(FetchedRateResult(quote));
      return;
    }
    setState(() {
      _refreshing = false;
      _offline = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final (from, to) = _baseFirst
        ? (widget.baseCurrency, widget.currency)
        : (widget.currency, widget.baseCurrency);
    final rate = _rate;
    final amount = widget.amountMinor;
    final preview = rate == null || amount == null
        ? null
        : l10n.expenseRatePreview(
            formatMoney(amount, widget.currency),
            formatMoney(
              convertMinor(
                amountMinor: amount,
                from: widget.currency,
                to: widget.baseCurrency,
                rate: rate,
              ),
              widget.baseCurrency,
            ),
          );
    final onRefresh = widget.onRefresh;
    final theme = Theme.of(context);
    final field = TextField(
      controller: _controller,
      autofocus: true,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: const [AmountInputFormatter(decimals: 10)],
      onChanged: (_) => setState(() => _invalid = false),
      decoration: InputDecoration(
        labelText: l10n.expenseRateDialogLabel(from, to),
        helperText: preview,
        errorText: _invalid ? l10n.expenseRateInvalid : null,
        suffixIcon: IconButton(
          tooltip: l10n.expenseRateSwap,
          icon: const Icon(Icons.swap_horiz),
          onPressed: () => setState(() => _baseFirst = !_baseFirst),
        ),
      ),
      onSubmitted: (_) => _use(),
    );
    return AlertDialog(
      title: Text(l10n.expenseRateDialogTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          field,
          if (onRefresh != null) ...[
            const SizedBox(height: 12),
            TextButton.icon(
              onPressed: _refreshing ? null : () => _refresh(onRefresh),
              icon: _refreshing
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.refresh),
              label: Text(l10n.expenseRateRefresh),
            ),
            if (_offline)
              Text(
                l10n.expenseRateOffline,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.formCancel),
        ),
        TextButton(onPressed: _use, child: Text(l10n.expenseRateUse)),
      ],
    );
  }
}
