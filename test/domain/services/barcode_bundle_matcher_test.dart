import 'package:flutter_test/flutter_test.dart';
import 'package:skincare_tracker/domain/entities/master_product.dart';
import 'package:skincare_tracker/domain/entities/scanned_product_info.dart';
import 'package:skincare_tracker/domain/services/barcode_bundle_matcher.dart';

const _cream = MasterProduct(
  id: 'prod-052',
  brand: 'Real Barrier',
  name: 'Extreme Cream',
  categoryId: 'cat-moisturizer',
  isDeprecated: false,
  barcodes: ['8809723781249'],
  eveningConfig: SlotConfig(order: 1, frequencyRule: DailyRule()),
);

const _evening = MasterProduct(
  id: 'evening',
  name: 'Evening Cream',
  categoryId: 'cat-moisturizer',
  isDeprecated: false,
  eveningConfig: SlotConfig(order: 2, frequencyRule: DailyRule()),
);

Iterable<String> _match(
  String title, {
  String? brand,
  List<MasterProduct> catalog = const [_cream, _evening],
}) =>
    matchBundleTitle(
      ScannedProductInfo(barcode: 'unassigned-kit', name: title, brand: brand),
      catalog,
    ).map((product) => product.id);

void main() {
  group('Daily Soft Touch packs', () {
    const catalog = [
      MasterProduct(
        id: 'prod-012',
        name: 'Daily Soft Touch Sunscreen',
        brand: 'Purito SEOUL',
        categoryId: 'cat-spf',
        isDeprecated: false,
        morningConfig: SlotConfig(order: 23, frequencyRule: DailyRule()),
      ),
    ];

    for (final count in [
      '(4EA)',
      '(4 EA)',
      '(2EA)',
      '(10EA)',
      '4EA',
      '5pcs Bundle Set',
      '4pcs',
      '6-pack',
      'x5',
      'Double Set',
      'Triple Pack',
      'Quadruple Set',
      'Pack of 4',
    ]) {
      test('$count selects one sunscreen', () {
        expect(_match('Daily Soft Touch Sunscreen 60ml $count', catalog: catalog),
            ['prod-012']);
      });
    }

    test('a leading count and size select one sunscreen', () {
      expect(_match('3 x 60ml Daily Soft Touch Sunscreen', catalog: catalog),
          ['prod-012']);
    });

    test('an unknown extra rejects the four-pack', () {
      expect(
        _match('Daily Soft Touch Sunscreen 60ml (4EA) + Unknown Cream',
            catalog: catalog),
        isEmpty,
      );
    });
  });

  group('Relief Sun bundles', () {
    final sunscreen = _cream.copyWith(
      id: 'prod-007',
      brand: 'Beauty of Joseon',
      name: 'Relief Sun: Rice + Probiotics',
      barcodes: [],
    );
    final catalog = [
      sunscreen,
      sunscreen.copyWith(id: 'aqua', name: 'Relief Sun Aqua Fresh Rice+B5'),
      _evening,
    ];

    for (final suffix in ['Triple Set', '3pcs set', '3-pack', 'x3']) {
      test('$suffix preserves the plus inside the product name', () {
        expect(
          _match('Beauty of Joseon Relief Sun Rice+Probiotics 50ml $suffix',
              catalog: catalog),
          ['prod-007'],
        );
      });
    }

    test('a separate cream can follow the full sunscreen name', () {
      expect(
        _match('Beauty of Joseon Relief Sun Rice + Probiotics 50ml + Evening Cream',
            catalog: catalog),
        ['prod-007', 'evening'],
      );
    });

    test('an unknown extra rejects the complete bundle', () {
      expect(
        _match('Beauty of Joseon Relief Sun Rice+Probiotics 50ml + Unknown Cream',
            catalog: catalog),
        isEmpty,
      );
    });
  });

  group('Package size and concentration', () {
    final five = _evening.copyWith(id: 'five', name: 'Serum 5% 30ml');
    final ten = _evening.copyWith(id: 'ten', name: 'Serum 10% 30ml');
    final catalog = [five, ten];

    test('different single sizes identify the same cream', () {
      final sized = _cream.copyWith(name: 'Extreme Cream 50 ml');
      expect(_match('Real Barrier Extreme Cream 70ml', catalog: [sized]),
          ['prod-052']);
    });

    test('pack size can differ while strength chooses the correct ID', () {
      expect(_match('Serum 5% 50 ml Double Pack', catalog: catalog), ['five']);
    });

    test('milliliters and fluid ounces can describe the same product', () {
      expect(_match('Serum 5% 1.69 fl oz + Serum 5% 50 ml', catalog: catalog),
          ['five']);
    });

    test('different strengths stay separate in a mixed bundle', () {
      expect(_match('Serum 5% 50ml + Serum 10% 15ml', catalog: catalog),
          ['five', 'ten']);
    });

    for (final title in ['Serum 30ml Double Pack', 'Serum 10% 30ml x 2']) {
      test('$title cannot select the 5% product', () {
        expect(_match(title, catalog: [five]), isEmpty);
      });
    }

    test('mg/ml identifies concentration independently of bottle size', () {
      final dose = _evening.copyWith(name: 'Serum 5 mg/ml 30ml');
      expect(_match('Serum 5 mg/ml 50ml x 2', catalog: [dose]), ['evening']);
      expect(_match('Serum 10 mg/ml 50ml x 2', catalog: [dose]), isEmpty);
      expect(_match('Serum 50ml x 2', catalog: [dose]), isEmpty);
    });
  });

  group('Barcode bundle titles', () {
    test('YesStyle jumbo set title resolves one cream', () {
      expect(_match('Realbarrier - Extreme Cream Jumbo 2pcs Bundle Set'),
          ['prod-052']);
    });

    test('YesStyle jumbo set with separate brand resolves one cream', () {
      expect(
        _match('Extreme Cream Jumbo 2pcs Bundle Set', brand: 'Realbarrier'),
        ['prod-052'],
      );
    });

    test('YesStyle set with an unknown second cream stays unknown', () {
      expect(
        _match('Realbarrier - Extreme Cream + Unknown Cream 2pcs Bundle Set'),
        isEmpty,
      );
    });

    test('leading size on a double pack identifies the cream', () {
      expect(_match('70 ml Real Barrier Extreme Cream double pack'),
          ['prod-052']);
    });

    test('a double pack adds one distinct product', () {
      expect(_match('Real Barrier Extreme Cream 70ml Double Pack'), ['prod-052']);
    });

    test('a size and multiplier with separate brand identify one product', () {
      expect(_match('Extreme Cream 70 ml x 2', brand: 'Real Barrier'),
          ['prod-052']);
    });

    test('repeated names select the same product only once', () {
      expect(_match('Extreme Cream + Extreme Cream'), ['prod-052']);
    });

    test('each distinct member can include its own size', () {
      expect(_match('Real Barrier Extreme Cream 70ml + Evening Cream 50 ml'),
          ['prod-052', 'evening']);
    });

    test('a conflicting brand rejects the pack', () {
      expect(_match('Extreme Cream 70 ml x 2', brand: 'Other'), isEmpty);
    });

    test('an unknown extra member rejects the entire set', () {
      expect(_match('Real Barrier Extreme Cream 70ml + Unknown Serum'), isEmpty);
    });

    test('two possible product IDs reject a double pack', () {
      expect(
        _match('Real Barrier Extreme Cream 70ml Double Pack', catalog: [
          _cream,
          _cream.copyWith(id: 'another', barcodes: []),
        ]),
        isEmpty,
      );
    });
  });
}
