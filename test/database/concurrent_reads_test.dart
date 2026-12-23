import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:quax/database/repository.dart';

import '../group/open_feed.dart';

void main() {
  useFreshDatabase();

  test('Should read while a transaction writes, as Android runs it exclusive', () async {
    final writing = Completer<void>();
    final written = Completer<void>();
    final transaction = (await Repository.writable()).transaction((txn) async {
      await txn.insert(tableInstalledVersion, {'version': '1.0.0'});
      writing.complete();
      await written.future;
    }, exclusive: true);
    await writing.future;

    final read = (await Repository.readOnly()).query(tableInstalledVersion);

    await expectLater(read, completes, reason: 'The screens read while the background refresh writes');
    written.complete();
    await transaction;
  });
}
