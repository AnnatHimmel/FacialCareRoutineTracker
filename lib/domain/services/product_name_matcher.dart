/// Offline, conservative name comparison for UC-24 suggestions only.
/// Matching never authorizes a merge; the user must confirm the pair.
class ProductNameMatcher {
  const ProductNameMatcher();

  bool isMatch({
    required String customName,
    required String masterName,
    String? customBrand,
    String? masterBrand,
  }) {
    final customBrandWords = _words(customBrand ?? '');
    final masterBrandWords = _words(masterBrand ?? '');
    if (customBrandWords.isNotEmpty &&
        masterBrandWords.isNotEmpty &&
        !_similar(
          customBrandWords.replaceAll(' ', ''),
          masterBrandWords.replaceAll(' ', ''),
        )) {
      return false;
    }
    final brands = {customBrandWords, masterBrandWords}..remove('');
    final custom = _withoutPackaging(customName);
    final master = _withoutPackaging(masterName);
    if (_strengths(custom) != _strengths(master)) return false;
    final customWords = _name(custom, brands);
    final masterWords = _name(master, brands);
    if (customWords.isNotEmpty &&
        customWords.replaceAll(' ', '') == masterWords.replaceAll(' ', '')) {
      return true;
    }
    // Short active names (C/E, AHA/BHA) are meaningful, not spelling noise.
    String shortWords(String name) =>
        name.split(' ').where((w) => w.length <= 4).join(' ');
    if (shortWords(customWords) != shortWords(masterWords)) return false;
    return _similar(customWords, masterWords);
  }

  static String _withoutPackaging(String value) => value
      .toLowerCase()
      .replaceAll(
        RegExp(
          r'\b\d+(?:[.,]\d+)?\s*(?:fl\.?\s*oz\.?|ml|milliliters?|millilitres?|oz|ounces?|g|grams?|kg|l|liters?|litres?|pads?|pieces?|pcs|count|ct)(?![\p{L}\p{N}])',
          unicode: true,
        ),
        ' ',
      )
      .replaceAll(
        RegExp(
          r'\d+(?:[.,]\d+)?\s*(?:\u05de["\u05f4]?\u05dc|\u05d2\u05e8\u05dd|\u05d9\u05d7\u05d9\u05d3\u05d5\u05ea|\u05e4\u05d3\u05d9\u05dd)(?![\p{L}\p{N}])',
          unicode: true,
        ),
        ' ',
      );

  static String _strengths(String value) => RegExp(r'\d+(?:[.,]\d+)?')
      .allMatches(value)
      .map((match) => double.parse(match[0]!.replaceAll(',', '.')))
      .join(',');
  static String _words(String value) => value
      .toLowerCase()
      .replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ')
      .trim()
      .replaceAll(RegExp(r'\s+'), ' ');

  static String _name(String value, Set<String> brands) {
    var name = ' ${_words(value)} ';
    for (final brand in brands) {
      final letters = brand.replaceAll(' ', '').split('').map(RegExp.escape);
      name = name.replaceAll(RegExp(' ${letters.join(r'\s*')} '), ' ');
    }
    return name
        .trim()
        .split(RegExp(r'\s+'))
        .map((word) {
          if (word.length > 4 && word.endsWith('ies')) {
            return '${word.substring(0, word.length - 3)}y';
          }
          if (word.length > 3 && word.endsWith('s') && !word.endsWith('ss')) {
            return word.substring(0, word.length - 1);
          }
          return word;
        })
        .join(' ');
  }

  static bool _similar(String a, String b) {
    if (a.isEmpty || b.isEmpty) return false;
    if (a == b) return true;
    final length = a.length < b.length ? a.length : b.length;
    final allowance = length < 5 ? 0 : (length >= 24 ? 2 : 1);
    if ((a.length - b.length).abs() > allowance) return false;
    var previous = List<int>.generate(b.length + 1, (index) => index);
    for (var i = 1; i <= a.length; i++) {
      final current = List<int>.filled(b.length + 1, 0)..[0] = i;
      for (var j = 1; j <= b.length; j++) {
        final insertion = current[j - 1] + 1;
        final deletion = previous[j] + 1;
        final replacement = previous[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1);
        final minimum = insertion < deletion ? insertion : deletion;
        current[j] = replacement < minimum ? replacement : minimum;
      }
      previous = current;
    }
    return previous.last <= allowance;
  }
}
