import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Every action a workflow runs is pinned to a commit, and no workflow asks
/// for more than read access.
///
/// **Added 2026-09-28.** `subosito/flutter-action@v2` was a tag its owner —
/// or anyone who took over the account — can repoint, the pattern of the 2025
/// `tj-actions` compromise, where tags were moved to code that dumped CI
/// memory. The token here was already read-only by the repository's default,
/// but reading is the risk: every job checks out this private repository, and
/// a hijacked action can send it anywhere. A commit SHA cannot be moved.
///
/// A test rather than a habit, because the failure is silent: `@v3` works
/// perfectly, right up to the day it does something else.
void main() {
  final workflows = Directory('.github/workflows')
      .listSync()
      .whereType<File>()
      .where((f) => f.path.endsWith('.yml') || f.path.endsWith('.yaml'))
      .toList();

  test('there are workflows to check', () {
    expect(workflows, isNotEmpty);
  });

  for (final file in workflows) {
    final name = file.uri.pathSegments.last;
    final text = file.readAsStringSync();

    test('$name pins every action to a full commit', () {
      final uses = RegExp(r'^\s*(?:-\s*)?uses:\s*(\S+)', multiLine: true)
          .allMatches(text)
          .map((m) => m.group(1)!)
          .toList();
      expect(uses, isNotEmpty);
      for (final ref in uses) {
        expect(ref, matches(RegExp(r'^[\w.-]+/[\w.-]+(/[\w./-]+)?@[0-9a-f]{40}$')),
            reason: '$ref is not pinned to a commit');
      }
    });

    test('$name asks for read access and nothing more', () {
      expect(text, matches(RegExp(r'^permissions:\s*\n\s+contents:\s*read\s*$',
          multiLine: true)));
      expect(text, isNot(contains(': write')));
    });
  }
}
