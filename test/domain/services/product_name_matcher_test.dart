import 'package:flutter_test/flutter_test.dart';
import 'package:skincare_tracker/domain/services/product_name_matcher.dart';

void main() {
  reviewMatchingTests();
  late ProductNameMatcher matcher;

  setUp(() {
    matcher = const ProductNameMatcher();
  });

  group('UC-24 name matching acceptance examples', () {
    test('letter case does not affect vitamin C strength match', () {
      expect(
        matcher.isMatch(
          customName: 'vitamin c 30% serum',
          masterName: 'Vitamin C 30% Serum',
        ),
        isTrue,
      );
    });

    test('singular and plural product names match', () {
      expect(
        matcher.isMatch(
          customName: 'zero pore pads',
          masterName: 'Zero Pore Pad',
        ),
        isTrue,
      );
    });

    test('brand embedded in name and package size are ignored', () {
      expect(
        matcher.isMatch(
          customName: 'derma e Advanced Peptides & Collagen Serum - 2 fl oz',
          masterName: 'Advanced Peptides & Collagen Serum',
          masterBrand: 'DERMA E',
        ),
        isTrue,
      );
    });

    test('different strength without percent is never suggested', () {
      expect(
        matcher.isMatch(
          customName: 'Niacinamide 10 Serum',
          masterName: 'Niacinamide 20 Serum',
        ),
        isFalse,
      );
    });

    test('Hebrew nickname is not inferred from English product name', () {
      expect(
        matcher.isMatch(
          customName: 'הסרום הכחול',
          masterName: 'Power 10 Formula LI Effector',
        ),
        isFalse,
      );
    });
  });

  group('UC-24 matching rules', () {
    test('punctuation and repeated whitespace do not prevent a suggestion', () {
      expect(
        matcher.isMatch(
          customName: '  Advanced  Peptides, Collagen - Serum! ',
          masterName: 'Advanced Peptides Collagen Serum',
        ),
        isTrue,
      );
    });

    for (final suffix in ['30 ml', '2 fl oz', '70 pads']) {
      test('package size or quantity $suffix is ignored', () {
        expect(
          matcher.isMatch(
            customName: 'Zero Pore Pad - $suffix',
            masterName: 'Zero Pore Pad',
          ),
          isTrue,
        );
      });
    }

    test('small spelling difference does not prevent a suggestion', () {
      expect(
        matcher.isMatch(
          customName: 'Niacinamde 10% Serum',
          masterName: 'Niacinamide 10% Serum',
        ),
        isTrue,
      );
    });

    test('clearly different known brands prevent same-name suggestion', () {
      expect(
        matcher.isMatch(
          customName: 'Niacinamide 10% Serum',
          masterName: 'Niacinamide 10% Serum',
          customBrand: 'The Ordinary',
          masterBrand: 'COSRX',
        ),
        isFalse,
      );
    });

    test('brand case and spacing do not make brands different', () {
      expect(
        matcher.isMatch(
          customName: 'Advanced Peptides Collagen Serum',
          masterName: 'Advanced Peptides Collagen Serum',
          customBrand: '  derma   e ',
          masterBrand: 'DERMA E',
        ),
        isTrue,
      );
    });

    test('missing brand does not suppress an otherwise matching name', () {
      expect(
        matcher.isMatch(
          customName: 'Zero Pore Pads',
          masterName: 'Zero Pore Pad',
          customBrand: 'Medicube',
        ),
        isTrue,
      );
    });

    test('different percentage strengths never match', () {
      expect(
        matcher.isMatch(
          customName: 'Niacinamide 10% Serum',
          masterName: 'Niacinamide 20% Serum',
        ),
        isFalse,
      );
    });

    test('package normalization does not discard strength numbers', () {
      expect(
        matcher.isMatch(
          customName: 'Niacinamide 10% Serum 30 ml',
          masterName: 'Niacinamide 20% Serum 30 ml',
        ),
        isFalse,
      );
    });

    test('decimal strengths must agree', () {
      expect(
        matcher.isMatch(
          customName: 'Retinol 0.2% Serum',
          masterName: 'Retinol 0.5% Serum',
        ),
        isFalse,
      );
    });

    test('unrelated names are not suggestions', () {
      expect(
        matcher.isMatch(
          customName: 'Gentle Foaming Cleanser',
          masterName: 'Niacinamide 10% Serum',
        ),
        isFalse,
      );
    });

    test('empty names cannot establish a likely pair', () {
      expect(matcher.isMatch(customName: '', masterName: ''), isFalse);
    });
  });
}

// Review regressions use Unicode escapes to keep source portable across shells.
void reviewMatchingTests() {
  const matcher = ProductNameMatcher();
  test('spacing inside a product word is insignificant', () {
    expect(
      matcher.isMatch(
        customName: 'Soonjung Barrier Cream',
        masterName: 'Soon Jung Barrier Cream',
      ),
      isTrue,
    );
  });
  for (final pair in [
    ('Vitamin E Serum', 'Vitamin C Serum'),
    ('AHA Exfoliating Toner', 'BHA Exfoliating Toner'),
  ]) {
    test('short active tokens must agree: ${pair.$1}', () {
      expect(
        matcher.isMatch(customName: pair.$1, masterName: pair.$2),
        isFalse,
      );
    });
  }
  test('brand spaces are insignificant', () {
    expect(
      matcher.isMatch(
        customName: 'Toner',
        masterName: 'Toner',
        customBrand: 'Some By Mi',
        masterBrand: 'SOMEBYMI',
      ),
      isTrue,
    );
  });
  test('brand stripping ignores spaces in embedded brand', () {
    expect(
      matcher.isMatch(
        customName: 'ROUNDLAB Pine Cica Cleansing Oil',
        masterName: 'Pine Cica Cleansing Oil',
        masterBrand: 'ROUND LAB',
      ),
      isTrue,
    );
    expect(
      matcher.isMatch(
        customName: 'ROUND LAB Pine Cica Cleansing Oil',
        masterName: 'Pine Cica Cleansing Oil',
        masterBrand: 'ROUNDLAB',
      ),
      isTrue,
    );
  });
  for (final unit in [
    '\u05de"\u05dc',
    '\u05de\u05f4\u05dc',
    '\u05de\u05dc',
    '\u05d2\u05e8\u05dd',
    '\u05d9\u05d7\u05d9\u05d3\u05d5\u05ea',
    '\u05e4\u05d3\u05d9\u05dd',
  ]) {
    test('Hebrew packaging unit $unit is ignored', () {
      const name = '\u05e7\u05e8\u05dd \u05dc\u05d7\u05d5\u05ea';
      expect(
        matcher.isMatch(customName: '$name 50 $unit', masterName: name),
        isTrue,
      );
    });
  }
}
