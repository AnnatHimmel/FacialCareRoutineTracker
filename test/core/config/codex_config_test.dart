import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../../scripts/sync_codex_config.dart';

/// MOD-DEC-TOOL-001: Claude Code and Codex share one set of instructions.
/// Codex's own folders hold only generated pointers to the `.claude/` files.
void main() {
  String read(String path) =>
      File(path).readAsStringSync().replaceAll('\r\n', '\n');

  test('CLAUDE.md only imports AGENTS.md', () {
    final lines = read('CLAUDE.md').trim().split('\n');
    expect(lines, contains('@AGENTS.md'));
    expect(lines.length, lessThan(10));
  });

  test('Codex pointers match the .claude sources '
      '(fix: dart scripts/sync_codex_config.dart)', () {
    final expected = buildCodexFiles(Directory.current);
    expect(existingCodexFiles(Directory.current), expected.keys.toSet());
    for (final entry in expected.entries) {
      expect(read(entry.key), entry.value, reason: entry.key);
    }
  });

  test('every skill, command and agent is pointed to, never copied', () {
    final files = buildCodexFiles(Directory.current);
    final sources = {
      for (final d in Directory('.claude/skills').listSync())
        '.claude/skills/${d.uri.pathSegments.lastWhere((s) => s.isNotEmpty)}/SKILL.md',
      for (final dir in ['commands', 'agents'])
        for (final f in Directory('.claude/$dir').listSync())
          '.claude/$dir/${f.uri.pathSegments.last}',
    };
    expect(files, hasLength(sources.length));
    for (final source in sources) {
      expect(
        files.values.where((text) => text.contains('`$source`')),
        hasLength(1),
        reason: source,
      );
    }
    for (final entry in files.entries) {
      expect(entry.value.split('\n').length, lessThan(15), reason: entry.key);
    }
  });
}
