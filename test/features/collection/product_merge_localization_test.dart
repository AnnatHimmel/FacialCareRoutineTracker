import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final locale in ['en', 'he', 'he_MA']) {
    test('$locale retired UC24 disclosures are removed from ARB', () {
      final arb =
          jsonDecode(File('lib/core/l10n/app_$locale.arb').readAsStringSync())
              as Map<String, dynamic>;
      for (final key in ['uc24ReplacementNotice', 'uc24LeavingSlots']) {
        expect(
          arb.containsKey(key),
          isFalse,
          reason: '$key is no longer shown',
        );
        expect(
          arb.containsKey('@$key'),
          isFalse,
          reason: 'Remove retired placeholder metadata too',
        );
      }
    });
  }
}
