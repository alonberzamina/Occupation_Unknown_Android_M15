import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:occupation_unknown/game_store.dart';
import 'package:occupation_unknown/main.dart';
import 'package:occupation_unknown/models.dart';

Future<OccupationUnknownApp> buildApp() async {
  final json = jsonDecode(
    File('assets/data/game_data.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  final data = GameData.fromJson(json);
  final store = await GameStore.create();
  return OccupationUnknownApp(data: data, store: store);
}

void main() {
  testWidgets('first launch opens How to Play', (tester) async {
    SharedPreferences.setMockInitialValues({});

    await tester.pumpWidget(await buildApp());
    await tester.pumpAndSettle();

    expect(find.text('How to Play'), findsOneWidget);
    expect(find.text('Read the Inbox'), findsOneWidget);
    expect(find.text('NEXT'), findsOneWidget);
  });

  testWidgets('returning player home screen loads', (tester) async {
    SharedPreferences.setMockInitialValues({
      'ou_intro_seen_m8': true,
    });

    await tester.pumpWidget(await buildApp());
    await tester.pumpAndSettle();

    expect(find.text('OCCUPATION'), findsOneWidget);
    expect(find.text('UNKNOWN'), findsOneWidget);
    expect(find.text('SOLVE CASE'), findsOneWidget);
    expect(find.text('Detective Intern'), findsOneWidget);
    expect(find.textContaining('0 cases solved'), findsOneWidget);
  });
}
