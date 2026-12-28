import 'dart:convert';

/// Come si divide una spesa: in parti uguali, o con un importo a testa.
enum SplitMode { equal, amounts }

/// Una persona tra cui si divide la spesa.
class SplitMember {
  const SplitMember({required this.id, required this.name, this.amountMinor});

  /// `Members.id` (l'uid).
  final String id;

  /// Il nome di quando si è divisa, per chi non ha più la riga del membro.
  final String name;

  /// La parte nella valuta pagata, in unità minori: solo con
  /// [SplitMode.amounts].
  final int? amountMinor;

  @override
  bool operator ==(Object other) =>
      other is SplitMember &&
      other.id == id &&
      other.name == name &&
      other.amountMinor == amountMinor;

  @override
  int get hashCode => Object.hash(id, name, amountMinor);
}

/// La divisione di una spesa, salvata come testo JSON nella colonna `split`.
///
/// Non sa quanto vale la spesa: che gli importi facciano il totale lo
/// controlla chi fa i conti.
class ExpenseSplit {
  const ExpenseSplit({
    required this.payerName,
    required this.mode,
    required this.members,
  });

  /// Il nome di chi ha pagato, di quando si è salvata la spesa.
  final String payerName;
  final SplitMode mode;
  final List<SplitMember> members;

  List<SplitMember> get _sortedById =>
      [...members]..sort((a, b) => a.id.compareTo(b.id));

  /// Il testo JSON: chiavi in ordine fisso e membri ordinati per id, così la
  /// stessa divisione dà sempre lo stesso testo.
  String encode() => jsonEncode({
    'payerName': payerName,
    'mode': mode.name,
    'members': [
      for (final member in _sortedById)
        {
          'id': member.id,
          'name': member.name,
          if (mode == SplitMode.amounts) 'amountMinor': member.amountMinor,
        },
    ],
  });

  /// La divisione scritta in [json], o null se manca o non è valida.
  static ExpenseSplit? tryDecode(String? json) {
    if (json == null) return null;
    final Object? data;
    try {
      data = jsonDecode(json);
    } on FormatException {
      return null;
    }
    if (data
        case {
          'payerName': final String payerName,
          'mode': final String modeName,
          'members': final List<Object?> list,
        }
        when list.isNotEmpty) {
      final mode = SplitMode.values.asNameMap()[modeName];
      if (mode == null) return null;
      final members = <SplitMember>[];
      final ids = <String>{};
      for (final item in list) {
        if (item case {'id': final String id, 'name': final String name}
            when ids.add(id)) {
          int? amountMinor;
          if (mode == SplitMode.amounts) {
            final amount = item['amountMinor'];
            if (amount is! int || amount < 0) return null;
            amountMinor = amount;
          }
          members.add(
            SplitMember(id: id, name: name, amountMinor: amountMinor),
          );
        } else {
          return null;
        }
      }
      return ExpenseSplit(payerName: payerName, mode: mode, members: members);
    }
    return null;
  }

  /// Uguali per valore: l'ordine dei membri non conta.
  @override
  bool operator ==(Object other) {
    if (other is! ExpenseSplit ||
        other.payerName != payerName ||
        other.mode != mode ||
        other.members.length != members.length) {
      return false;
    }
    final mine = _sortedById;
    final theirs = other._sortedById;
    for (var i = 0; i < mine.length; i++) {
      if (mine[i] != theirs[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(payerName, mode, Object.hashAll(_sortedById));
}
