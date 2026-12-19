import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skincare_tracker/app.dart';
import 'package:skincare_tracker/core/theme/app_layout.dart';
import 'package:skincare_tracker/main.dart' as startup;

void main() {
  testWidgets('Android startup requests edge-to-edge mode', (tester) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    final modes = <Object?>[];
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'SystemChrome.setEnabledSystemUIMode') {
        modes.add(call.arguments);
      }
      return null;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(SystemChannels.platform, null);
    });

    await startup.configureSystemUi();
    expect(modes, contains(SystemUiMode.edgeToEdge.toString()));
  });

  for (final insets in [
    const EdgeInsets.fromLTRB(42, 24, 0, 16),
    const EdgeInsets.fromLTRB(0, 55, 38, 72),
  ]) {
    testWidgets('Android navigator clears side cutouts once for $insets', (
      tester,
    ) async {
      const size = Size(800, 400);
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(padding: insets, viewPadding: insets),
            child: Builder(
              builder: (context) => buildAppViewport(context, child!),
            ),
          ),
          home: const SizedBox.expand(),
        ),
      );

      final navigator = find.byType(Navigator);
      expect(
        tester.getRect(navigator),
        Rect.fromLTRB(insets.left, 0, size.width - insets.right, size.height),
      );
      final media = MediaQuery.of(tester.element(navigator));
      expect(
        media.padding,
        EdgeInsets.only(
          top: insets.top < AppLayout.safeTop ? AppLayout.safeTop : insets.top,
          bottom: insets.bottom < AppLayout.safeBottom
              ? AppLayout.safeBottom
              : insets.bottom,
        ),
      );
    });
  }
}
