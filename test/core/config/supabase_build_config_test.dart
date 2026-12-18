import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// MOD-DEC-SUP-002: 1.5.4 shipped without the Supabase address, so the app
/// silently ran on its bundled content. Every release path must pass the
/// committed public config, and that file must never hold a privileged key.
void main() {
  const path = 'config/supabase_public.json';
  const flag = '--dart-define-from-file=$path';

  test('public config holds the project URL and an anon key, nothing else', () {
    final config =
        jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;
    expect(config.keys, unorderedEquals(['SUPABASE_URL', 'SUPABASE_ANON_KEY']));
    final url = Uri.parse(config['SUPABASE_URL'] as String);
    expect(url.scheme, 'https');
    expect(url.host, endsWith('.supabase.co'));

    final payload = (config['SUPABASE_ANON_KEY'] as String).split('.')[1];
    final claims = jsonDecode(
      utf8.decode(base64Url.decode(base64Url.normalize(payload))),
    ) as Map<String, dynamic>;
    expect(claims['role'], 'anon');
    expect(url.host, startsWith('${claims['ref']}.'));
  });

  final buildCommand = RegExp(r'flutter build (appbundle|web|apk)[^\n`]*--release[^\n`]*');
  for (final file in [
    '.github/workflows/deploy-pages.yml',
    'scripts/build_release.ps1',
    '.claude/skills/release-prep/SKILL.md',
    'AGENTS.md',
  ]) {
    test('$file: every release build passes the public config', () {
      final commands = buildCommand
          .allMatches(File(file).readAsStringSync())
          .map((m) => m.group(0)!)
          .toList();
      expect(commands, isNotEmpty);
      expect(commands, everyElement(contains(flag)));
    });
  }

  test('launch configurations never compile the admin credentials file', () {
    final launch = File('.vscode/launch.json').readAsStringSync();
    expect(launch, isNot(contains('=credentials.json')));
    expect(launch, contains(flag));
  });
}
