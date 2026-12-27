import 'dart:math';

import 'package:flutter_test/flutter_test.dart';

import 'package:tplanner/features/members/data/invite_code.dart';

void main() {
  const alphabet = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';

  test('8 caratteri, tutti dell\'alfabeto senza quelli ambigui', () {
    expect(kInviteAlphabet, alphabet);
    final random = Random(1);
    for (var i = 0; i < 500; i++) {
      final code = newInviteCode(random);
      expect(code, hasLength(8));
      expect(code.split(''), everyElement(isIn(alphabet.split(''))));
    }
  });

  test('senza Random ne crea comunque uno, ogni volta diverso', () {
    expect(newInviteCode(), isNot(newInviteCode()));
  });
}
