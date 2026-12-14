import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final raw = jsonDecode(
    File('assets/data/game_data.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  final cases = (raw['cases'] as List)
      .cast<Map<String, dynamic>>()
      .where((c) => c['packId'] == 'after_hours')
      .toList();

  test('After Hours has 25 cases with CASE-101 through CASE-125', () {
    expect(cases.length, 25);
    expect(cases.first['id'], 'CASE-101');
    expect(cases.last['id'], 'CASE-125');
  });

  test('After Hours master inboxes use 4/6/5/5 content composition', () {
    for (final c in cases) {
      final emails = (c['emails'] as List).cast<Map<String, dynamic>>();
      int roleCount(String role) =>
          emails.where((e) => e['clueRole'] == role).length;

      expect(roleCount('strong'), 4, reason: c['id'] as String);
      expect(roleCount('supporting'), 6, reason: c['id'] as String);
      expect(roleCount('context'), 10, reason: c['id'] as String);
      expect(roleCount('red_herring'), 10, reason: c['id'] as String);
    }
  });

  test('After Hours subjects and bodies do not state canonical answer outright', () {
    for (final c in cases) {
      final answer = (c['occupation'] as String).toLowerCase();
      final emails = (c['emails'] as List).cast<Map<String, dynamic>>();

      for (final e in emails) {
        final searchable =
            '${e['subject']} ${e['body']}'.toLowerCase();
        expect(
          searchable.contains(answer),
          isFalse,
          reason: '${c['id']} leaks "$answer" in ${e['subject']}',
        );
      }
    }
  });
}
