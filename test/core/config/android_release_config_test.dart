import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final gradle = File('android/app/build.gradle.kts').readAsStringSync();
  final release = RegExp(
    r'^([ \t]*)release\s*\{([\s\S]*?)^\1\}',
    multiLine: true,
  ).firstMatch(gradle)?.group(2);

  for (final flag in ['isMinifyEnabled', 'isShrinkResources']) {
    test('Android release enables $flag', () {
      expect(
        release,
        matches(RegExp('^\\s*$flag\\s*=\\s*true\\b', multiLine: true)),
      );
    });
  }

  test('R8 keeps ML Kit registrar constructors for Firebase discovery', () {
    final rules = File('android/app/proguard-rules.pro');
    expect(rules.existsSync(), isTrue, reason: rules.path);
    expect(
      rules.readAsStringSync(),
      matches(
        RegExp(
          r'^\s*-keep\s+class\s+com\.google\.mlkit\.\*\*\s+implements\s+'
          r'com\.google\.firebase\.components\.ComponentRegistrar\s*'
          r'\{\s*public\s+<init>\s*\(\s*\)\s*;\s*\}',
          multiLine: true,
        ),
      ),
    );
  });
}
