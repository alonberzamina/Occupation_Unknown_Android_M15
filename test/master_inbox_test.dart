import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:occupation_unknown/main.dart';
import 'package:occupation_unknown/models.dart';

void main() {
  final raw = jsonDecode(
    File('assets/data/game_data.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  final data = GameData.fromJson(raw);

  test('every generated investigation contains exactly 8 unique emails from 30', () {
    for (final caseItem in data.cases) {
      expect(caseItem.emails.length, 30, reason: caseItem.id);
      for (var run = 0; run < 20; run++) {
        final order = buildInvestigationEmailOrder(caseItem);
        expect(order.length, 8, reason: caseItem.id);
        expect(order.toSet().length, 8, reason: caseItem.id);
        expect(order.every((i) => i >= 0 && i < 30), isTrue);
      }
    }
  });

  test('difficulty recipes produce balanced clue roles', () {
    for (final caseItem in data.cases) {
      final order = buildInvestigationEmailOrder(caseItem);
      final roles = order.map((i) => caseItem.emails[i].clueRole).toList();

      switch (caseItem.difficulty.toLowerCase()) {
        case 'easy':
          expect(roles.where((r) => r == 'strong').length, 2);
          expect(roles.where((r) => r == 'supporting').length, 3);
          expect(roles.where((r) => r == 'context').length, 2);
          expect(roles.where((r) => r == 'red_herring').length, 1);
        case 'hard':
          expect(roles.where((r) => r == 'strong').length, 1);
          expect(roles.where((r) => r == 'supporting').length, 2);
          expect(roles.where((r) => r == 'context').length, 2);
          expect(roles.where((r) => r == 'red_herring').length, 3);
        default:
          expect(roles.where((r) => r == 'strong').length, 1);
          expect(roles.where((r) => r == 'supporting').length, 3);
          expect(roles.where((r) => r == 'context').length, 2);
          expect(roles.where((r) => r == 'red_herring').length, 2);
      }
    }
  });

  test('unseen-first prefers fresh evidence within every clue role', () {
    for (final caseItem in data.cases) {
      final first = buildInvestigationEmailOrder(caseItem);
      final second = buildInvestigationEmailOrder(
        caseItem,
        seenEmails: first,
      );

      // With the 30-message pools there is enough role capacity for a second
      // balanced draw to avoid the first eight entirely.
      expect(
        first.toSet().intersection(second.toSet()),
        isEmpty,
        reason: caseItem.id,
      );
    }
  });
}
