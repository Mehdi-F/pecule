import 'dart:io';

import 'package:budget_app/banknote_image.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('le billet du solde de la notification est rendu en PNG', () async {
    final path = await renderBalanceNote(
      balanceCents: 219933,
      caption: '-28,15 € depuis hier',
      account: 'Compte de dépôts',
      parts: const [(Color(0xFF3A6EA8), 87006), (Color(0xFFD9822B), 57694), (Color(0xFFC2473D), 19616)],
    );
    expect(path, isNotNull);
    final bytes = File(path!).readAsBytesSync();
    expect(bytes.length, greaterThan(5000));
    expect(String.fromCharCodes(bytes.sublist(1, 4)), 'PNG');
  });

  test('un solde très long tient sur le billet', () async {
    final path = await renderBalanceNote(balanceCents: -123456789, caption: 'Solde du 1/01');
    expect(path, isNotNull);
  });
}
