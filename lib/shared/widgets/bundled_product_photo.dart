import 'package:flutter/widgets.dart';

/// Uses the bundled copy of a master photo while its download loads or fails.
Widget bundledProductPhoto({
  required String imageUrl,
  required double width,
  required double height,
  required BoxFit fit,
  required Widget fallback,
}) {
  final segments = Uri.tryParse(imageUrl)?.pathSegments;
  if (segments == null || segments.isEmpty || segments.last.isEmpty) {
    return fallback;
  }
  return Image.asset(
    'assets/images/products/${segments.last}',
    width: width,
    height: height,
    fit: fit,
    errorBuilder: (_, _, _) => fallback,
  );
}
