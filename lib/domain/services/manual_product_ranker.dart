import '../entities/master_product.dart';
import '../entities/user_custom_product.dart';

/// Helpful ordering for an explicit manual search, never automatic matching.
class ManualProductRanker {
  const ManualProductRanker();

  List<MasterProduct> bestMatches({
    required UserCustomProduct custom,
    required List<MasterProduct> products,
  }) {
    final ranked = <({MasterProduct product, double score})>[];
    final own = _words(custom.name);
    final evidence = own
        .where((word) => !_genericTypes.contains(word))
        .toList();
    if (evidence.isEmpty) return [];
    final requestedStrengths = _strengths(custom.name);
    for (final product in products.where((p) => !p.isDeprecated)) {
      final other = _words('${product.name} ${product.brand ?? ''}');
      if (other.isEmpty) continue;
      final remaining = other.toList();
      var matched = 0.0;
      for (final word in evidence) {
        var index = remaining.indexOf(word);
        if (index >= 0) {
          matched += 1;
        } else {
          index = remaining.indexWhere(
            (candidate) => _smallTypo(word, candidate),
          );
          if (index >= 0) matched += .85;
        }
        if (index >= 0) remaining.removeAt(index);
      }
      // Short user-entered names need not include every catalogue name word.
      // Generic types can refine a match, but cannot supply its evidence.
      final lexical = matched / evidence.length;
      if (lexical < .6) continue;
      final requestedTypes = own.where(_genericTypes.contains).toList();
      final typeAgreement = requestedTypes.isEmpty
          ? 0.0
          : requestedTypes.where(other.contains).length / requestedTypes.length;
      final sameBrand =
          _compact(custom.brand).isNotEmpty &&
          _compact(custom.brand) == _compact(product.brand);
      final sameStrength = _strengths(
        product.name,
      ).containsAll(requestedStrengths);
      // Between equally good matches, prefer the name with the least extra text:
      // unmentioned words, then an unmentioned strength.
      final nameWords = _words(product.name);
      final closeness = nameWords.isEmpty
          ? 0.0
          : nameWords.where(own.contains).length / nameWords.length;
      final extraStrength = _strengths(
        product.name,
      ).difference(requestedStrengths).isNotEmpty;
      ranked.add((
        product: product,
        score:
            lexical +
            .15 * typeAgreement +
            (sameBrand ? .12 : 0) +
            .1 * closeness +
            (custom.categoryId == product.categoryId ? .03 : 0) -
            (extraStrength ? .05 : 0) -
            (sameStrength ? 0 : .6),
      ));
    }
    ranked.sort((a, b) {
      final score = b.score.compareTo(a.score);
      return score != 0 ? score : a.product.id.compareTo(b.product.id);
    });
    return ranked.take(3).map((entry) => entry.product).toList();
  }

  static String _normalize(String value) => value
      .toLowerCase()
      .replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ')
      .trim()
      .replaceAll(RegExp(r'\s+'), ' ');

  static String _compact(String? value) =>
      _normalize(value ?? '').replaceAll(' ', '');

  static String _withoutPackaging(
    String value,
  ) => value.toLowerCase().replaceAll(
    RegExp(
      r'\d+(?:[.,]\d+)?\s*(?:fl\.?\s*oz\.?|ml|milliliters?|millilitres?|oz|ounces?|g|grams?|kg|l|liters?|litres?|pads?|pieces?|pcs|count|ct|\u05de["\u05f4]?\u05dc|\u05d2\u05e8\u05dd|\u05d9\u05d7\u05d9\u05d3\u05d5\u05ea|\u05e4\u05d3\u05d9\u05dd)(?![\p{L}\p{N}])',
      unicode: true,
    ),
    ' ',
  );

  static Set<double> _strengths(String value) => RegExp(r'\d+(?:[.,]\d+)?')
      .allMatches(_withoutPackaging(value))
      .map((match) => double.parse(match[0]!.replaceAll(',', '.')))
      .toSet();

  static const _genericTypes = {
    'serum',
    'cream',
    'toner',
    'balm',
    'sun',
    'cleanser',
    'oil',
    'gel',
    'lotion',
    'mask',
    'moisturizer',
    'essence',
    'foam',
  };

  static List<String> _words(String value) {
    return _normalize(_withoutPackaging(value))
        .split(RegExp(r'\s+'))
        .where((word) => word.isNotEmpty && !RegExp(r'^\d+$').hasMatch(word))
        .map((word) {
          if (word == 'sunscreen' || word == 'sunscreens') return 'sun';
          if (word.endsWith('s')) {
            final singular = word.substring(0, word.length - 1);
            if (_genericTypes.contains(singular)) return singular;
          }
          return word;
        })
        .toSet()
        .toList()
      ..sort();
  }

  static bool _smallTypo(String a, String b) {
    if (a.length <= 4 || b.length <= 4 || (a.length - b.length).abs() > 1) {
      return false;
    }
    var i = 0;
    var j = 0;
    var edits = 0;
    while (i < a.length && j < b.length) {
      if (a[i] == b[j]) {
        i++;
        j++;
      } else {
        if (++edits > 1) return false;
        if (a.length >= b.length) i++;
        if (b.length >= a.length) j++;
      }
    }
    return edits + (a.length - i) + (b.length - j) <= 1;
  }
}
