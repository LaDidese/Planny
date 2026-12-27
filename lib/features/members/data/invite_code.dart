import 'dart:math';

/// Caratteri di un codice di invito: senza quelli che si confondono
/// (niente 0/O, 1/I/L).
const kInviteAlphabet = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';

/// Lunghezza di un codice di invito.
const kInviteCodeLength = 8;

/// Per quanto vale un codice.
const kInviteValidity = Duration(days: 7);

/// Un codice di invito nuovo. Di base usa il generatore sicuro del telefono
/// (chi ha il codice entra nel viaggio: non deve essere prevedibile).
String newInviteCode([Random? random]) {
  final source = random ?? Random.secure();
  return [
    for (var i = 0; i < kInviteCodeLength; i++)
      kInviteAlphabet[source.nextInt(kInviteAlphabet.length)],
  ].join();
}
