import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

enum GameMode { quick, budget }

class CaseProgress {
  String status; // new, inProgress, unsolved, solved
  String mode;
  String lane; // mixed, easy, normal, hard for an active investigation
  int score;
  int wrong;
  List<int> opened;
  List<int> emailOrder;
  List<int> seenEmails; // master-email indexes encountered across failed attempts

  CaseProgress({
    this.status = 'new',
    this.mode = 'quick',
    this.lane = '',
    this.score = 1000,
    this.wrong = 0,
    List<int>? opened,
    List<int>? emailOrder,
    List<int>? seenEmails,
  })  : opened = opened ?? [],
        emailOrder = emailOrder ?? [],
        seenEmails = seenEmails ?? [];

  factory CaseProgress.fromJson(Map<String, dynamic> j) {
    var status = (j['status'] ?? 'new').toString();
    if (status == 'in_progress') status = 'inProgress';
    // Migration from earlier builds: old failed cases become unsolved.
    if (status == 'failed') status = 'unsolved';
    return CaseProgress(
      status: status,
      mode: j['mode'] ?? 'quick',
      lane: j['lane'] ?? '',
      score: j['score'] ?? 1000,
      wrong: j['wrong'] ?? 0,
      opened: List<int>.from(j['opened'] ?? []),
      emailOrder: List<int>.from(j['emailOrder'] ?? []),
      seenEmails: List<int>.from(j['seenEmails'] ?? j['emailOrder'] ?? []),
    );
  }

  Map<String, dynamic> toJson() => {
        'status': status,
        'mode': mode,
        'lane': lane,
        'score': score,
        'wrong': wrong,
        'opened': opened,
        'emailOrder': emailOrder,
        'seenEmails': seenEmails,
      };
}

class GameStore {
  static const _progressKey = 'ou_progress_m3',      _modeKey = 'ou_mode_m3',
      _difficultyKey = 'ou_difficulty_m3',
      _packKey = 'ou_pack_m13',
      _careerScoreKey = 'ou_career_score_m4',
      _failedAttemptsKey = 'ou_failed_attempts_m6',
      _introSeenKey = 'ou_intro_seen_m8',
      _quickTipSeenKey = 'ou_quick_tip_seen_m8',
      _budgetTipSeenKey = 'ou_budget_tip_seen_m8';

  final SharedPreferences prefs;
  GameStore(this.prefs);

  static Future<GameStore> create() async =>
      GameStore(await SharedPreferences.getInstance());

  GameMode get mode => (prefs.getString(_modeKey) ?? 'quick') == 'budget'
      ? GameMode.budget
      : GameMode.quick;
  Future<void> setMode(GameMode m) =>
      prefs.setString(_modeKey, m == GameMode.quick ? 'quick' : 'budget');

  String get difficulty => prefs.getString(_difficultyKey) ?? 'mixed';
  Future<void> setDifficulty(String value) =>
      prefs.setString(_difficultyKey, value);

  String get selectedPackId => prefs.getString(_packKey) ?? 'starter_archive';
  Future<void> setSelectedPackId(String value) =>
      prefs.setString(_packKey, value);

  int get careerScore => prefs.getInt(_careerScoreKey) ?? 0;
  Future<void> setCareerScore(int value) =>
      prefs.setInt(_careerScoreKey, value);

  int get failedAttempts => prefs.getInt(_failedAttemptsKey) ?? 0;
  Future<void> setFailedAttempts(int value) =>
      prefs.setInt(_failedAttemptsKey, value);

  bool get introSeen => prefs.getBool(_introSeenKey) ?? false;
  Future<void> setIntroSeen(bool value) =>
      prefs.setBool(_introSeenKey, value);

  bool get quickTipSeen => prefs.getBool(_quickTipSeenKey) ?? false;
  Future<void> setQuickTipSeen(bool value) =>
      prefs.setBool(_quickTipSeenKey, value);

  bool get budgetTipSeen => prefs.getBool(_budgetTipSeenKey) ?? false;
  Future<void> setBudgetTipSeen(bool value) =>
      prefs.setBool(_budgetTipSeenKey, value);

  Map<String, CaseProgress> loadProgress() {
    final raw = prefs.getString(_progressKey);
    if (raw == null) return {};
    try {
      final m = jsonDecode(raw) as Map<String, dynamic>;
      return m.map((k, v) => MapEntry(k, CaseProgress.fromJson(v)));
    } catch (_) {
      return {};
    }
  }

  Future<void> saveProgress(Map<String, CaseProgress> p) => prefs.setString(
      _progressKey, jsonEncode(p.map((k, v) => MapEntry(k, v.toJson()))));

}
