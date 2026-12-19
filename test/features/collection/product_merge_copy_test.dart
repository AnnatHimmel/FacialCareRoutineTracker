import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final locale in ['en', 'he', 'he_MA']) {
    test(
      '$locale merge copy has two answers, count and plain manual labels',
      () {
        final copy =
            jsonDecode(File('lib/core/l10n/app_$locale.arb').readAsStringSync())
                as Map<String, dynamic>;
        expect(copy.containsKey('uc24NotNow'), isFalse);
        expect(copy.containsKey('uc24NotNowHint'), isFalse);
        expect(copy.containsKey('uc24PossibleMatch'), isFalse);
        expect(copy.containsKey('uc24ReviewMatch'), isFalse);
        if (locale.startsWith('he')) {
          expect(copy['uc24SameProduct'], 'אותו מוצר');
          expect(copy['uc24DifferentProduct'], 'מוצר אחר');
        }
        for (final key in [
          'uc24MatchCount',
          'uc24BestMatches',
          'uc24AllAppProducts',
          'uc24UnavailableSlots',
          'uc24CardDisclosure',
          'uc24CompareDetails',
          'uc24ChooseMatchingProduct',
          'uc24DifferentSaved',
          'uc24UndoAnswer',
        ]) {
          expect(copy[key], isA<String>(), reason: key);
          expect((copy[key] as String).isNotEmpty, isTrue);
        }
        expect(copy['uc24MatchCount'], contains('plural'));
        expect(copy['uc24MatchCount'], contains('=1'));
        final updateWord = locale == 'en' ? 'updates' : 'עדכוני';
        expect(copy['uc24DifferentProductHint'], contains(updateWord));
        expect(copy['uc24NoneMatchHint'], contains(updateWord));
        if (locale == 'en') {
          for (final entry in copy.entries.where(
            (e) => e.key.startsWith('uc24') && e.value is String,
          )) {
            expect(
              (entry.value as String).toLowerCase(),
              isNot(contains('master')),
              reason: entry.key,
            );
          }
          expect(copy['uc24ReplaceProduct'], startsWith('Merge'));
        }
      },
    );
  }
}
