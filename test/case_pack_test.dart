import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:occupation_unknown/models.dart';

void main() {
  final raw = jsonDecode(
    File('assets/data/game_data.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  final data = GameData.fromJson(raw);

  test('Starter Archive and After Hours are installed packs', () {
    expect(data.packs.length, 2);

    final starter = data.packById('starter_archive');
    final afterHours = data.packById('after_hours');

    expect(starter, isNotNull);
    expect(starter!.name, 'Starter Archive');
    expect(starter.included, isTrue);

    expect(afterHours, isNotNull);
    expect(afterHours!.name, 'After Hours');
    expect(afterHours.included, isTrue);
  });

  test('pack case counts are derived from content', () {
    final starterCases =
        data.cases.where((c) => c.packId == 'starter_archive').toList();
    final afterHoursCases =
        data.cases.where((c) => c.packId == 'after_hours').toList();

    expect(starterCases.length, 100);
    expect(afterHoursCases.length, 25);
    expect(data.cases.length, 125);
  });

  test('After Hours uses the approved difficulty mix', () {
    final afterHours =
        data.cases.where((c) => c.packId == 'after_hours').toList();

    expect(afterHours.where((c) => c.difficulty == 'Easy').length, 10);
    expect(afterHours.where((c) => c.difficulty == 'Normal').length, 9);
    expect(afterHours.where((c) => c.difficulty == 'Hard').length, 6);
  });
}
