import 'package:material_ui/material_ui.dart';

/// Mostra [child] in una sola pagina alla volta fra quelle dello stesso
/// [group]: la più recente. Le altre mostrano [placeholder].
///
/// Serve per la pagina del viaggio: la sua barra delle schede ha una chiave
/// unica (GlobalKey), e se si riapre il viaggio mentre la pagina di prima si
/// sta ancora chiudendo ci sarebbero due copie della barra. La pagina che si
/// chiude la cede alla nuova e finisce la chiusura vuota.
class ExclusiveChild extends StatefulWidget {
  const ExclusiveChild({
    super.key,
    required this.group,
    required this.child,
    this.placeholder = const SizedBox.expand(),
  });

  final Object group;
  final Widget child;
  final Widget placeholder;

  @override
  State<ExclusiveChild> createState() => _ExclusiveChildState();
}

/// Pagine aperte di un gruppo, dalla più vecchia alla più recente.
class _Holders extends ChangeNotifier {
  final list = <_ExclusiveChildState>[];

  void changed() => notifyListeners();
}

final _groups = <Object, _Holders>{};

class _ExclusiveChildState extends State<ExclusiveChild> {
  late final _Holders _holders;

  @override
  void initState() {
    super.initState();
    _holders = _groups.putIfAbsent(widget.group, _Holders.new);
    if (_holders.list.isEmpty) {
      _holders.list.add(this);
      return;
    }
    // C'è una pagina che si sta chiudendo. Durante la costruzione non si può
    // aggiornarla, quindi il passaggio avviene al fotogramma dopo, per tutte
    // e due insieme (la pagina nuova è ancora invisibile all'inizio).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _holders.list.add(this);
      _holders.changed();
    });
  }

  @override
  void dispose() {
    final wasShowing = _holders.list.isNotEmpty && _holders.list.last == this;
    _holders.list.remove(this);
    if (wasShowing && _holders.list.isNotEmpty) {
      // Ridà [child] alla pagina che resta, fuori dalla chiusura dell'albero.
      final holders = _holders;
      WidgetsBinding.instance.addPostFrameCallback((_) => holders.changed());
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _holders,
    builder: (context, _) =>
        _holders.list.isNotEmpty && _holders.list.last == this
        ? widget.child
        : widget.placeholder,
  );
}
