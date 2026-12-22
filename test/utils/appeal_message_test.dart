import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:quax/utils/appeal_message.dart';

void main() {
  test('Should name the suspended account in every message', () {
    expect(appealMessages('my account @alice').every((message) => message.contains('my account @alice')), isTrue,
        reason: 'X must know which account the appeal is about');
  });

  test('Should not write a name when the account is unknown', () {
    for (var seed = 0; seed < 20; seed++) {
      expect(appealMessage(null, random: Random(seed)), isNot(anyOf(contains('@'), contains('null'))),
          reason: 'An account may be saved without its name');
    }
  });

  test('Should give each of the messages', () {
    final given = {for (var seed = 0; seed < 100; seed++) appealMessage('alice', random: Random(seed))};

    expect(given, appealMessages('my account @alice').toSet(), reason: 'Users should not all send the same one');
    expect(given, hasLength(5), reason: 'They are all different');
  });
}
