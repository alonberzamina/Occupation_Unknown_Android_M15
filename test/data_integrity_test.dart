import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('M14 has 125 cases and 3750 master emails', () {
    final json = jsonDecode(
      File('assets/data/game_data.json').readAsStringSync(),
    ) as Map<String, dynamic>;

    final packs = json['packs'] as List<dynamic>;
    final cases = json['cases'] as List<dynamic>;
    final occupations = json['occupations'] as List<dynamic>;

    expect(packs.length, 2);
    expect(
      packs.map((p) => (p as Map<String, dynamic>)['id']).toSet(),
      {'starter_archive', 'after_hours'},
    );

    expect(cases.length, 125);

    final emailCount = cases.fold<int>(
      0,
      (total, item) =>
          total + ((item as Map<String, dynamic>)['emails'] as List).length,
    );
    expect(emailCount, 3750);

    final starterCases = cases
        .where((item) =>
            (item as Map<String, dynamic>)['packId'] == 'starter_archive')
        .toList();
    final afterHoursCases = cases
        .where((item) =>
            (item as Map<String, dynamic>)['packId'] == 'after_hours')
        .toList();

    expect(starterCases.length, 100);
    expect(afterHoursCases.length, 25);

    expect(
      starterCases.where((item) =>
          (item as Map<String, dynamic>)['difficulty'] == 'Easy').length,
      50,
    );
    expect(
      starterCases.where((item) =>
          (item as Map<String, dynamic>)['difficulty'] == 'Normal').length,
      30,
    );
    expect(
      starterCases.where((item) =>
          (item as Map<String, dynamic>)['difficulty'] == 'Hard').length,
      20,
    );

    expect(
      afterHoursCases.where((item) =>
          (item as Map<String, dynamic>)['difficulty'] == 'Easy').length,
      10,
    );
    expect(
      afterHoursCases.where((item) =>
          (item as Map<String, dynamic>)['difficulty'] == 'Normal').length,
      9,
    );
    expect(
      afterHoursCases.where((item) =>
          (item as Map<String, dynamic>)['difficulty'] == 'Hard').length,
      6,
    );

    final ids = <String>{};
    final occupationNames = occupations
        .map((item) => (item as Map<String, dynamic>)['name'] as String)
        .toSet();

    for (final rawCase in cases) {
      final caseItem = rawCase as Map<String, dynamic>;
      final id = caseItem['id'] as String;
      final emails = caseItem['emails'] as List<dynamic>;
      final occupation = caseItem['occupation'] as String;
      final packId = caseItem['packId'] as String;

      expect(ids.add(id), isTrue, reason: 'Duplicate case id: $id');
      expect(
        {'starter_archive', 'after_hours'}.contains(packId),
        isTrue,
        reason: '$id pack ownership',
      );
      expect(emails.length, 30, reason: '$id should have 30 master emails');
      expect(occupationNames.contains(occupation), isTrue);

      final roles = <String, int>{
        'strong': 0,
        'supporting': 0,
        'context': 0,
        'red_herring': 0,
      };

      for (final rawEmail in emails) {
        final email = rawEmail as Map<String, dynamic>;
        expect(email['subject'], isA<String>());
        expect(email['from'], isA<String>());
        expect(email['body'], isA<String>());
        expect(email['cost'], isA<int>());
        expect(roles.containsKey(email['clueRole']), isTrue);
        expect(
          ['weak', 'medium', 'strong'].contains(email['subjectStrength']),
          isTrue,
        );
        roles[email['clueRole'] as String] =
            roles[email['clueRole'] as String]! + 1;
      }

      // Every master inbox must have enough role capacity for two
      // completely non-overlapping balanced attempts.
      switch (caseItem['difficulty']) {
        case 'Easy':
          expect(roles['strong']!, greaterThanOrEqualTo(4));
          expect(roles['supporting']!, greaterThanOrEqualTo(6));
          expect(roles['context']!, greaterThanOrEqualTo(4));
          expect(roles['red_herring']!, greaterThanOrEqualTo(2));
        case 'Hard':
          expect(roles['strong']!, greaterThanOrEqualTo(2));
          expect(roles['supporting']!, greaterThanOrEqualTo(4));
          expect(roles['context']!, greaterThanOrEqualTo(4));
          expect(roles['red_herring']!, greaterThanOrEqualTo(6));
        default:
          expect(roles['strong']!, greaterThanOrEqualTo(2));
          expect(roles['supporting']!, greaterThanOrEqualTo(6));
          expect(roles['context']!, greaterThanOrEqualTo(4));
          expect(roles['red_herring']!, greaterThanOrEqualTo(4));
      }
    }
  });
}
