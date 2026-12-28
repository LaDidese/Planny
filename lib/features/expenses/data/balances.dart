import '../../../core/database/app_database.dart';
import 'expense_split.dart';
import 'expenses_table.dart';

/// I conti delle spese di gruppo: funzioni pure, senza database, come
/// funzioni C che lavorano solo sui parametri. Tutti gli importi sono interi
/// nella valuta del viaggio, in unità minori.
///
/// Spese e rimborsi si contano allo stesso modo: un rimborso è una spesa
/// pagata da chi dà e divisa tutta su chi riceve.

/// La quota di ognuno (per id) in [e], o null se la spesa non conta nei
/// saldi: cancellata, senza pagatore, o con una divisione che manca, non si
/// legge o non somma l'importo.
///
/// Le quote si arrotondano per difetto; i centesimi che avanzano vanno a chi
/// ha pagato, anche se non è nella divisione. La loro somma è sempre
/// `baseAmountMinor`.
Map<String, int>? sharesFor(Expense e) {
  final payerId = e.payerId;
  final split = ExpenseSplit.tryDecode(e.split);
  if (e.deletedAt != null || payerId == null || split == null) return null;
  return sharesOf(
    split,
    baseAmountMinor: e.baseAmountMinor,
    amountMinor: e.amountMinor,
    payerId: payerId,
  );
}

/// Le quote di [split] su [baseAmountMinor] (nella valuta del viaggio), con
/// le regole di [sharesFor]: [amountMinor] è l'importo nella valuta pagata,
/// che con [SplitMode.amounts] gli importi devono fare. Null se non lo fanno.
///
/// Serve anche al modulo, per mostrare a ognuno la stessa quota dei saldi.
Map<String, int>? sharesOf(
  ExpenseSplit split, {
  required int baseAmountMinor,
  required int amountMinor,
  required String payerId,
}) {
  final base = baseAmountMinor;
  final shares = <String, int>{};
  switch (split.mode) {
    case SplitMode.equal:
      for (final member in split.members) {
        shares[member.id] = base ~/ split.members.length;
      }
    case SplitMode.amounts:
      // tryDecode garantisce che ogni membro ha il suo importo.
      final total = split.members.fold(0, (sum, m) => sum + m.amountMinor!);
      // Con un importo zero non c'è una proporzione da fare.
      if (total != amountMinor || total == 0) return null;
      for (final member in split.members) {
        shares[member.id] = member.amountMinor! * base ~/ total;
      }
    case SplitMode.shares:
      // tryDecode garantisce almeno una quota a testa.
      final total = split.members.fold(0, (sum, m) => sum + m.shares!);
      if (total == 0) return null;
      for (final member in split.members) {
        shares[member.id] = member.shares! * base ~/ total;
      }
  }

  final remainder = base - shares.values.fold<int>(0, (a, b) => a + b);
  if (remainder != 0) {
    shares[payerId] = (shares[payerId] ?? 0) + remainder;
  }
  return shares;
}

/// true se la spesa dovrebbe contare nei saldi ma non può: l'utente deve
/// sistemare chi ha pagato o la divisione. Una spesa cancellata mai.
bool needsFixing(Expense e) => e.deletedAt == null && sharesFor(e) == null;

/// Il saldo di ogni persona: quanto ha pagato meno le sue quote. Positivo se
/// deve ricevere, negativo se deve dare; la somma è sempre zero.
///
/// Ci sono solo le persone presenti nelle spese che contano, anche con saldo
/// zero.
Map<String, int> balancesOf(List<Expense> expenses) {
  final balances = <String, int>{};
  for (final e in expenses) {
    final shares = sharesFor(e);
    if (shares == null) continue;
    final payerId = e.payerId!;
    balances[payerId] = (balances[payerId] ?? 0) + e.baseAmountMinor;
    for (final MapEntry(key: id, value: share) in shares.entries) {
      balances[id] = (balances[id] ?? 0) - share;
    }
  }
  return balances;
}

/// Che cosa significa una spesa per una persona: ha prestato, deve, ha dato o
/// ricevuto un rimborso, oppure non c'entra.
enum InvolvementKind { lent, owes, gave, received, none }

/// La parte di una persona in una spesa: il verso e l'importo.
class Involvement {
  const Involvement(this.kind, this.amountMinor);

  final InvolvementKind kind;

  /// Nella valuta del viaggio, mai negativo; zero con [InvolvementKind.none].
  final int amountMinor;

  @override
  bool operator ==(Object other) =>
      other is Involvement &&
      other.kind == kind &&
      other.amountMinor == amountMinor;

  @override
  int get hashCode => Object.hash(kind, amountMinor);

  @override
  String toString() => 'Involvement(${kind.name}: $amountMinor)';
}

/// La parte di [uid] in [e]. Se la spesa non conta nei saldi, nessuna.
Involvement involvementFor(Expense e, String uid) {
  const none = Involvement(InvolvementKind.none, 0);
  final shares = sharesFor(e);
  if (shares == null) return none;
  final paid = e.payerId == uid;
  final share = shares[uid];

  switch (e.kind) {
    case ExpenseKind.expense:
      if (paid) {
        // Ha prestato tutto ciò che non è la sua quota.
        final lent = e.baseAmountMinor - (share ?? 0);
        return lent == 0 ? none : Involvement(InvolvementKind.lent, lent);
      }
      // Una quota zero vale come nessuna quota: non si deve niente.
      return share == null || share == 0
          ? none
          : Involvement(InvolvementKind.owes, share);
    case ExpenseKind.settlement:
      if (paid) {
        return Involvement(InvolvementKind.gave, e.baseAmountMinor);
      }
      return share == null
          ? none
          : Involvement(InvolvementKind.received, e.baseAmountMinor);
  }
}

/// Quanto costa il viaggio a [uid]: la somma delle sue quote nelle spese che
/// contano. I rimborsi non sono spese e restano fuori.
int ownShareTotal(List<Expense> expenses, String uid) {
  var total = 0;
  for (final e in expenses) {
    if (e.kind != ExpenseKind.expense) continue;
    total += sharesFor(e)?[uid] ?? 0;
  }
  return total;
}

/// Un passaggio di soldi: [fromId] dà [amountMinor] a [toId].
class Transfer {
  const Transfer({
    required this.fromId,
    required this.toId,
    required this.amountMinor,
  });

  final String fromId;
  final String toId;
  final int amountMinor;

  @override
  bool operator ==(Object other) =>
      other is Transfer &&
      other.fromId == fromId &&
      other.toId == toId &&
      other.amountMinor == amountMinor;

  @override
  int get hashCode => Object.hash(fromId, toId, amountMinor);

  @override
  String toString() => 'Transfer($fromId → $toId: $amountMinor)';
}

/// Chi dà a chi per azzerare [balances] (la somma dev'essere zero).
///
/// A ogni giro chi ha il debito più grande paga a chi ha il credito più
/// grande il minore dei due importi; a parità vince l'id minore.
List<Transfer> settleUp(Map<String, int> balances) {
  // Una copia ordinata per id: la mappa ricevuta non si tocca.
  final ids = balances.keys.toList()..sort();
  final left = {for (final id in ids) id: balances[id]!};
  final transfers = <Transfer>[];
  while (true) {
    String? debtor;
    String? creditor;
    for (final id in ids) {
      // Confronti stretti: a parità resta il primo, cioè l'id minore.
      if (left[id]! < 0 && (debtor == null || left[id]! < left[debtor]!)) {
        debtor = id;
      }
      if (left[id]! > 0 && (creditor == null || left[id]! > left[creditor]!)) {
        creditor = id;
      }
    }
    if (debtor == null || creditor == null) return transfers;

    final debt = -left[debtor]!;
    final credit = left[creditor]!;
    final amount = debt < credit ? debt : credit;
    left[debtor] = left[debtor]! + amount;
    left[creditor] = left[creditor]! - amount;
    transfers.add(
      Transfer(fromId: debtor, toId: creditor, amountMinor: amount),
    );
  }
}

/// Il nome da mostrare per la persona [id], nell'ordine:
/// 1. il membro attivo;
/// 2. la riga cancellata in `members`;
/// 3. il nome salvato nella divisione di una spesa, la più recente per
///    `updatedAt`; a parità vince la spesa con l'`id` maggiore, così non
///    conta l'ordine della lista;
/// 4. [exMember].
String personName(
  String id, {
  required List<Member> active,
  required List<Member> removed,
  required List<Expense> expenses,
  required String exMember,
}) {
  for (final member in [...active, ...removed]) {
    if (member.id == id) return member.displayName;
  }

  String? name;
  Expense? source;
  for (final e in expenses) {
    if (source != null) {
      final byDate = e.updatedAt.compareTo(source.updatedAt);
      if (byDate < 0 || (byDate == 0 && e.id.compareTo(source.id) < 0)) {
        continue;
      }
    }
    final split = ExpenseSplit.tryDecode(e.split);
    if (split == null) continue;
    final saved = e.payerId == id
        ? split.payerName
        : split.members.where((m) => m.id == id).firstOrNull?.name;
    if (saved == null) continue;
    name = saved;
    source = e;
  }
  return name ?? exMember;
}
