import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/database/app_database.dart';
import '../../documents/data/document_file_store.dart';
import '../../documents/data/screen_brightness_controller.dart';
import '../../documents/ui/document_viewer_screen.dart';
import '../../../l10n/app_localizations.dart';
import '../../members/data/files_elsewhere.dart';
import '../data/expense_providers.dart';

/// Lo scontrino di una spesa a tutto schermo, con la luminosità al
/// massimo (si legge meglio, anche alla cassa). La luminosità torna normale
/// uscendo dalla pagina e quando l'app va in background; al ritorno torna
/// al massimo.
class ReceiptViewerScreen extends ConsumerStatefulWidget {
  const ReceiptViewerScreen({
    super.key,
    required this.tripId,
    required String this.expenseId,
  }) : fileName = null;

  /// Uno scontrino non ancora salvato in una spesa (dal modulo): si mostra
  /// direttamente il file [fileName] della cartella `receipts/`.
  const ReceiptViewerScreen.file({
    super.key,
    required this.tripId,
    required String this.fileName,
  }) : expenseId = null;

  final String tripId;
  final String? expenseId;
  final String? fileName;

  @override
  ConsumerState<ReceiptViewerScreen> createState() =>
      _ReceiptViewerScreenState();
}

class _ReceiptViewerScreenState extends ConsumerState<ReceiptViewerScreen> {
  /// Letto all'apertura: in dispose non si possono più leggere i provider.
  late final ScreenBrightnessController _brightness;
  late final AppLifecycleListener _lifecycle;

  /// Nome del file di cui si è controllata l'esistenza, e il risultato.
  String? _checkedName;
  File? _file;
  bool? _exists;
  bool _unreadable = false;

  @override
  void initState() {
    super.initState();
    _brightness = ref.read(screenBrightnessControllerProvider);
    _brightness.setMax();
    _lifecycle = AppLifecycleListener(
      onHide: _brightness.reset,
      onShow: _brightness.setMax,
    );
    if (widget.fileName case final fileName?) {
      _check(fileName);
    } else {
      ref.listenManual(expenseProvider(widget.expenseId!), (_, next) {
        final fileName = next.value?.receiptFileName;
        if (fileName != null) _check(fileName);
      }, fireImmediately: true);
    }
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _brightness.reset();
    super.dispose();
  }

  /// Controlla (una volta per nome) che il file dello scontrino ci sia.
  Future<void> _check(String fileName) async {
    if (fileName == _checkedName) return;
    _checkedName = fileName;
    final file = await ref.read(receiptFilesProvider).fileFor(fileName);
    final exists = await file.exists();
    if (!mounted || _checkedName != fileName) return;
    setState(() {
      _file = file;
      _exists = exists;
      _unreadable = false;
    });
  }

  Widget _unavailable(BuildContext context, {String? elsewhere}) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.receipt_long_outlined,
              size: 64,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 16),
            Text(
              elsewhere ?? AppLocalizations.of(context).receiptUnavailable,
              style: theme.textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final expenseId = widget.expenseId;
    final AsyncValue<Expense?>? async = expenseId == null
        ? null
        : ref.watch(expenseProvider(expenseId));
    final fileName = widget.fileName ?? async?.value?.receiptFileName;
    final loaded = async == null || async.hasValue;

    // Il file manca: forse è sul telefono di un altro membro.
    final elsewhere = expenseId != null && _exists == false
        ? ref.watch(expensesElsewhereProvider(widget.tripId))
        : null;
    final checking =
        elsewhere != null && !elsewhere.hasValue && !elsewhere.hasError;

    final Widget body;
    if (!loaded ||
        checking ||
        (fileName != null && (_checkedName != fileName || _exists == null))) {
      body = const Center(child: CircularProgressIndicator());
    } else if (fileName == null || _exists != true || _unreadable) {
      body = _unavailable(
        context,
        elsewhere: elsewhere?.value?.containsKey(expenseId) ?? false
            ? fileElsewhereLabel(l10n, elsewhere!.value![expenseId])
            : null,
      );
    } else {
      body = DocumentFileView(
        key: ValueKey(fileName),
        file: _file!,
        kind: documentKindForPath(fileName)!,
        onUnreadable: () {
          if (mounted && !_unreadable) setState(() => _unreadable = true);
        },
      );
    }

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
          icon: const Icon(Icons.close),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text(l10n.receiptTitle),
      ),
      body: body,
    );
  }
}
