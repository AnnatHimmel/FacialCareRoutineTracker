import '../entities/master_product.dart';
import '../entities/scanned_product_info.dart';

bool isScannableProduct(MasterProduct product) =>
    !product.isDeprecated &&
    (product.morningConfig != null || product.eveningConfig != null);

/// Accept only a complete list of uniquely identifiable catalog products.
/// A plus sign can also be part of a single formula's name.
List<MasterProduct> matchBundleTitle(
  ScannedProductInfo info,
  List<MasterProduct> products,
) {
  String normalize(String? text) => (text ?? '')
      .toLowerCase()
      .replaceAll(':', ' ')
      .replaceAll(RegExp(r'\s*\+\s*'), '+')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  final title = normalize(info.name);
  const count = r'(?:[2-9]|[1-9]\d+)';
  const pack = r'(?:pack|set)';
  const wordCount = r'(?:double|triple|quadruple|quintuple|sextuple)';
  const units = r'(?:ea|pcs?|pieces?)';
  const quantity =
      '(?:$wordCount $pack|$pack of $count|$count[- ]$pack'
      '|$count *$units(?: (?:bundle )?$pack)?|[x×*] *$count)';
  final packSuffix = RegExp(
    '(?: $quantity| *\\( *$quantity *\\)|(?<=ml|g|oz)[x×*] *$count)\$',
  );
  // Only remove package quantities at the edges. Strengths such as 5% and
  // 5 mg/ml remain part of the product identity.
  const size = r'\d+(?:[.,]\d+)? *(?:ml|g|fl\.? *oz\.?|oz)';
  const measured = '(?:$count *[x×*] *)?$size';
  final packageSize = RegExp('^$measured | (?:$measured|jumbo)\$');
  String withoutSize(String text) => text.replaceAll(packageSize, '').trim();
  final contents = title.replaceFirst(packSuffix, '');
  String brandKey(String? value) => normalize(value).replaceAll(' ', '');
  final brand = brandKey(info.brand);

  bool matches(MasterProduct product, String part) {
    final name = withoutSize(normalize(product.name));
    if (part == name) return true;
    if (!part.endsWith(' $name')) return false;
    final prefix = part.substring(0, part.length - name.length - 1);
    final maker = brandKey(product.brand);
    return maker.isNotEmpty &&
        brandKey(prefix.replaceFirst(RegExp(r' -$'), '')) == maker;
  }

  final wholeName = withoutSize(contents);
  final isSingleName = products.any((p) => matches(p, wholeName));
  if (title == contents && wholeName == contents && isSingleName) {
    return const [];
  }

  // Try only spans that occur in catalog names. A formula such as Rice +
  // Probiotics consumes two pieces. Reject competing matches at a boundary.
  final parts = contents.split('+');
  final widths = products.map((p) => p.name.split('+').length).toSet();
  final members = <String, MasterProduct>{};
  var start = 0;
  while (start < parts.length) {
    MasterProduct? match;
    var next = start;
    for (final width in widths) {
      final end = start + width;
      if (end > parts.length || (isSingleName && end != parts.length)) continue;
      final item = withoutSize(parts.sublist(start, end).join('+'));
      if (item.isEmpty) continue;
      for (final product in products) {
        if (brand.isNotEmpty && brand != brandKey(product.brand)) continue;
        if (!matches(product, item)) continue;
        if (match != null || !isScannableProduct(product)) return const [];
        match = product;
        next = end;
      }
    }
    if (match == null) return const [];
    members[match.id] = match;
    start = next;
  }
  return members.values.toList();
}
