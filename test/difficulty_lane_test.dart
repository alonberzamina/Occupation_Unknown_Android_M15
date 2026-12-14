import 'package:flutter_test/flutter_test.dart';
import 'package:occupation_unknown/game_store.dart';

void main() {
  test('active case preserves the configuration it started with', () {
    final original = CaseProgress(
      status: 'inProgress',
      mode: 'quick',
      lane: 'normal',
      score: 1200,
      wrong: 1,
      opened: [2, 4],
      emailOrder: [4, 2, 1, 0, 3],
      seenEmails: [4, 2, 1, 0, 3, 7, 8],
    );

    final restored = CaseProgress.fromJson(original.toJson());

    expect(restored.status, 'inProgress');
    expect(restored.mode, 'quick');
    expect(restored.lane, 'normal');
    expect(restored.score, 1200);
    expect(restored.wrong, 1);
    expect(restored.opened, [2, 4]);
    expect(restored.emailOrder, [4, 2, 1, 0, 3]);
    expect(restored.seenEmails, [4, 2, 1, 0, 3, 7, 8]);
  });

  test('legacy case configuration still loads safely', () {
    final restored = CaseProgress.fromJson({
      'status': 'inProgress',
      'mode': 'budget',
      'score': 900,
      'wrong': 0,
      'opened': <int>[],
      'emailOrder': <int>[],
    });

    expect(restored.mode, 'budget');
    expect(restored.lane, '');
  });
}
