import 'package:flutter_test/flutter_test.dart';
import 'package:skincare_tracker/domain/entities/master_product.dart';
import 'package:skincare_tracker/domain/services/manual_product_ranker.dart';

import 'product_match_fixture.dart';

MasterProduct product(
  String id,
  String name, {
  String? brand,
  String category = 'cat',
}) => MasterProduct(
  id: id,
  name: name,
  brand: brand,
  categoryId: category,
  isDeprecated: false,
  morningConfig: const SlotConfig(order: 1, frequencyRule: DailyRule()),
);

void main() {
  const ranker = ManualProductRanker();
  // Frozen names/brands/categories copied from the reviewed product list on
  // 2026-12-19. No asset or live-content dependency: later catalogue updates
  // must not change these short-name regression cases.
  final shortNameProducts = [
    product(
      'prod-021',
      'Niacinamide 20 Serum',
      brand: 'JUMISO',
      category: 'cat-serum',
    ),
    product(
      'prod-030',
      'Niacinamide 10% + TXA 4% Serum',
      brand: 'Anua',
      category: 'cat-serum',
    ),
    product(
      'prod-032',
      'Deep Vita A Retinol Serum',
      brand: 'Medicube',
      category: 'cat-retinoid',
    ),
    product(
      'prod-047',
      'SH Snail Mucin Hyaluronic Acid Serum',
      brand: 'Cos De BAHA',
      category: 'cat-moisturizer',
    ),
    product(
      'prod-051',
      'Ret-Avit Cream (Tretinoin)',
      brand: 'CTS',
      category: 'cat-retinoid',
    ),
    product(
      'prod-008',
      'All Clean Balm',
      brand: 'Heimish',
      category: 'cat-cleanser',
    ),
    product(
      'prod-011',
      'Ceramide Ato Concentrate Cream',
      brand: 'ILLIYOON',
      category: 'cat-moisturizer',
    ),
    product(
      'prod-007',
      'Relief Sun: Rice + Probiotics',
      brand: 'Beauty of Joseon',
      category: 'cat-spf',
    ),
    product(
      'prod-019',
      'Relief Sun Aqua Fresh Rice+B5',
      brand: 'Beauty of Joseon',
      category: 'cat-spf',
    ),
    product(
      'prod-031',
      'Dynasty Cream',
      brand: 'Beauty of Joseon',
      category: 'cat-moisturizer',
    ),
    product(
      'prod-034',
      'Glow Replenishing Rice Milk',
      brand: 'Beauty of Joseon',
      category: 'cat-toner',
    ),
    product(
      'prod-016',
      'Light On Serum Centella + Vita C',
      brand: 'Beauty of Joseon',
      category: 'cat-serum',
    ),
    product(
      'prod-038',
      'Revive Eye Serum Ginseng + Retinal',
      brand: 'Beauty of Joseon',
      category: 'cat-retinoid',
    ),
    product(
      'prod-071',
      'Centella 5% Niacinamide Radiance Gel Cream',
      brand: 'haruharu wonder',
      category: 'cat-moisturizer',
    ),
  ];

  group('short typed names against a fixed realistic catalogue', () {
    for (final example in <({String name, List<String> expected})>[
      (name: 'retinol serum', expected: ['prod-032']),
      (name: 'snail mucin', expected: ['prod-047']),
      (name: 'tretinoin', expected: ['prod-051']),
      (name: 'heimish balm', expected: ['prod-008']),
      (name: 'illiyoon cream', expected: ['prod-011']),
      (name: 'Beauty of Joseon sunscreen', expected: ['prod-007', 'prod-019']),
      (name: 'Niacinamide 10 serum anua', expected: ['prod-030']),
      (name: 'niacinamide 10%', expected: ['prod-030']),
      (name: 'Relief Sun', expected: ['prod-007', 'prod-019']),
    ]) {
      test('finds ${example.name}', () {
        final custom = matchCustom('custom').copyWith(name: example.name);
        final ids = ranker
            .bestMatches(custom: custom, products: shortNameProducts)
            .map((p) => p.id)
            .toList();
        expect(ids, containsAll(example.expected));
        expect(
          ids.first,
          isIn(example.expected),
          reason:
              'A matching short name must rank before unrelated products or conflicting strengths.',
        );
        expect(
          ranker
              .bestMatches(
                custom: custom,
                products: shortNameProducts.reversed.toList(),
              )
              .map((p) => p.id),
          ids,
          reason: 'Ranking must not depend on catalogue order.',
        );
      });
    }

    for (final name in [
      'cream',
      'creams',
      'serum',
      'serums',
      'toner',
      'toners',
      'balm',
      'balms',
      'sunscreen',
      'sunscreens',
    ]) {
      test('generic type alone gives no guesses: $name', () {
        expect(
          ranker.bestMatches(
            custom: matchCustom('custom').copyWith(name: name),
            products: shortNameProducts,
          ),
          isEmpty,
        );
      });
    }

    test(
      'a contained strength agrees even when the product has another active',
      () {
        final custom = matchCustom(
          'custom',
        ).copyWith(name: 'Niacinamide 10% Serum');
        final options = [
          product('wrong-strength', 'Niacinamide 20 Serum', brand: 'JUMISO'),
          product(
            'combination',
            'Niacinamide 10% + TXA 4% Serum',
            brand: 'Anua',
          ),
        ];
        expect(
          ranker.bestMatches(custom: custom, products: options).first.id,
          'combination',
        );
      },
    );
  });

  test(
    'name words outweigh category and a small typo still finds the product',
    () {
      final custom = matchCustom('custom').copyWith(name: 'Vitamin C Serun');
      final result = ranker.bestMatches(
        custom: custom,
        products: [
          product('category-only', 'Gentle Cleansing Oil'),
          product('name', 'Vitamin C Serum', category: 'other-category'),
        ],
      );
      expect(result.first.id, 'name');
      expect(result.map((p) => p.id), isNot(contains('category-only')));
    },
  );

  test(
    'same strength ranks ahead of an otherwise matching different strength',
    () {
      final custom = matchCustom(
        'custom',
      ).copyWith(name: 'Vitamin C 30% Serum');
      final result = ranker.bestMatches(
        custom: custom,
        products: [
          product('wrong', 'Vitamin C 10% Serum'),
          product('right', 'Vitamin C 30% Serum'),
        ],
      );
      expect(result.first.id, 'right');
    },
  );

  test('brand helps distinguish same-name products', () {
    final custom = matchCustom('custom').copyWith(brand: 'Some By Mi');
    final result = ranker.bestMatches(
      custom: custom,
      products: [
        product('other', 'Vitamin C Serum', brand: 'Other Brand'),
        product('brand', 'Vitamin C Serum', brand: 'SOMEBYMI'),
      ],
    );
    expect(result.first.id, 'brand');
  });

  test('unrelated Hebrew nickname has no guesses based only on category', () {
    final custom = matchCustom('custom').copyWith(
      name:
          '\u05d4\u05d1\u05e7\u05d1\u05d5\u05e7 \u05d4\u05db\u05d7\u05d5\u05dc',
    );
    expect(
      ranker.bestMatches(
        custom: custom,
        products: [
          product('serum', 'Vitamin C Serum'),
          product('cream', 'Moisturizing Cream'),
        ],
      ),
      isEmpty,
    );
  });

  test('at most three ties are stable by id regardless of input order', () {
    final products = [
      'd',
      'b',
      'c',
      'a',
    ].map((id) => product(id, 'Vitamin C Serum')).toList();
    final first = ranker.bestMatches(
      custom: matchCustom('custom'),
      products: products,
    );
    final reversed = ranker.bestMatches(
      custom: matchCustom('custom'),
      products: products.reversed.toList(),
    );
    expect(first.map((p) => p.id), ['a', 'b', 'c']);
    expect(reversed.map((p) => p.id), ['a', 'b', 'c']);
  });

  test(
    'the closest full name comes before longer names with the same words',
    () {
      final result = const ManualProductRanker().bestMatches(
        custom: matchCustom('custom'), // Vitamin C Serum
        products: [
          product('a', '10% Vitamin C + E Ferulic Acid Serum'),
          product('b', '20% Vitamin C + E Ferulic Acid Serum'),
          product('c', 'Vitamin C 30% Serum'),
          product('z', 'Vitamin C Serum', brand: 'Benton'),
        ],
      );
      expect(result.first.id, 'z');
      expect(result[1].id, 'c');
    },
  );
}
