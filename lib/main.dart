import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'game_store.dart';
import 'models.dart';

enum CaseDifficultyPreference { mixed, easy, normal, hard }

String caseModeLabel(String mode) =>
    mode == 'budget' ? 'Budget' : 'Quick';

String difficultyLaneLabel(String lane) {
  if (lane.isEmpty) return 'Mixed';
  return '${lane[0].toUpperCase()}${lane.substring(1)}';
}

int starRatingForEfficiency(int efficiency) {
  if (efficiency >= 90) return 5;
  if (efficiency >= 75) return 4;
  if (efficiency >= 60) return 3;
  if (efficiency >= 40) return 2;
  if (efficiency > 0) return 1;
  return 0;
}

String starText(int stars) =>
    '${'★' * stars}${'☆' * (5 - stars)}';

List<int> buildInvestigationEmailOrder(
  CaseItem caseItem, {
  Iterable<int> seenEmails = const <int>[],
}) {
  final random = Random();
  final seen = seenEmails.toSet();

  List<int> indexesFor(String role) {
    final indexes = <int>[];
    for (var i = 0; i < caseItem.emails.length; i++) {
      if (caseItem.emails[i].clueRole == role) indexes.add(i);
    }

    // Unseen-first: randomize within each bucket, then put unseen master
    // messages ahead of previously encountered ones.
    indexes.shuffle(random);
    indexes.sort((a, b) {
      final aSeen = seen.contains(a) ? 1 : 0;
      final bSeen = seen.contains(b) ? 1 : 0;
      return aSeen.compareTo(bSeen);
    });
    return indexes;
  }

  final difficulty = caseItem.difficulty.toLowerCase();
  final recipe = switch (difficulty) {
    'easy' => {
        'strong': 2,
        'supporting': 3,
        'context': 2,
        'red_herring': 1,
      },
    'hard' => {
        'strong': 1,
        'supporting': 2,
        'context': 2,
        'red_herring': 3,
      },
    _ => {
        'strong': 1,
        'supporting': 3,
        'context': 2,
        'red_herring': 2,
      },
  };

  final selected = <int>[];
  for (final entry in recipe.entries) {
    final candidates = indexesFor(entry.key);
    selected.addAll(candidates.take(entry.value));
  }

  if (selected.length < 8) {
    final remaining = List<int>.generate(caseItem.emails.length, (i) => i)
      ..removeWhere(selected.contains)
      ..shuffle(random);
    remaining.sort((a, b) {
      final aSeen = seen.contains(a) ? 1 : 0;
      final bSeen = seen.contains(b) ? 1 : 0;
      return aSeen.compareTo(bSeen);
    });
    selected.addAll(remaining.take(8 - selected.length));
  }

  selected.shuffle(random);
  return selected.take(8).toList();
}

String detectiveRankForSolved(int count) {
  if (count >= 900) return 'Chief Investigator';
  if (count >= 650) return 'Master Detective';
  if (count >= 400) return 'Lead Detective';
  if (count >= 200) return 'Senior Detective';
  if (count >= 75) return 'Detective';
  if (count >= 15) return 'Junior Detective';
  return 'Detective Intern';
}


Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final raw = await rootBundle.loadString('assets/data/game_data.json');
  final data = GameData.fromJson(jsonDecode(raw));
  final store = await GameStore.create();
  runApp(OccupationUnknownApp(data: data, store: store));
}

class OccupationUnknownApp extends StatefulWidget {
  final GameData data;
  final GameStore store;

  const OccupationUnknownApp({
    super.key,
    required this.data,
    required this.store,
  });

  @override
  State<OccupationUnknownApp> createState() => _OccupationUnknownAppState();
}

class _OccupationUnknownAppState extends State<OccupationUnknownApp> {
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  final GlobalKey<ScaffoldMessengerState> _scaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();

  late Map<String, CaseProgress> progress;
  late GameMode mode;
  late CaseDifficultyPreference difficultyPreference;
  late String selectedPackId;
  int careerScore = 0;
  int failedAttempts = 0;
  int tab = 0;

  @override
  void initState() {
    super.initState();
    progress = widget.store.loadProgress();
    mode = widget.store.mode;
    difficultyPreference = _difficultyFromStore(widget.store.difficulty);
    selectedPackId = widget.store.selectedPackId;
    if (selectedPackId != 'all_installed' &&
        widget.data.packById(selectedPackId) == null) {
      selectedPackId = widget.data.packs.isNotEmpty
          ? widget.data.packs.first.id
          : 'all_installed';
    }
    careerScore = widget.store.careerScore;
    failedAttempts = widget.store.failedAttempts;
    if (failedAttempts == 0) {
      final legacyUnsolved =
          progress.values.where((p) => p.status == 'unsolved').length;
      if (legacyUnsolved > 0) {
        failedAttempts = legacyUnsolved;
        widget.store.setFailedAttempts(failedAttempts);
      }
    }
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await migrateDifficultyLanesToSingleActive();
      if (!mounted) return;
      setState(() {});
      if (!widget.store.introSeen) {
        widget.store.setIntroSeen(true);
        _openHowToPlay();
      }
    });
  }

  int get solved => progress.values.where((p) => p.status == 'solved').length;
  int get unsolved => progress.values.where((p) => p.status == 'unsolved').length;
  int get investigations => solved + failedAttempts;

  String? get inProgressId {
    for (final e in progress.entries) {
      if (e.value.status == 'inProgress') return e.key;
    }
    return null;
  }

  bool get hasActiveCase => inProgressId != null;

  CaseItem? get activeCase =>
      inProgressId == null ? null : findCase(inProgressId!);

  CaseProgress? get activeCaseProgress =>
      inProgressId == null ? null : progress[inProgressId!];

  String get activeDifficultyLabel {
    final c = activeCase;
    if (c == null) return '';
    final lane = activeCaseProgress?.lane ?? '';
    if (lane == 'mixed') return 'Mixed';
    return c.difficulty;
  }

  String get activeModeLabel =>
      activeCaseProgress?.mode == 'budget' ? 'Budget' : 'Quick';

  String packNameFor(String packId) {
    if (packId == 'all_installed') return 'All Installed Packs';
    return widget.data.packById(packId)?.name ?? 'Unknown Pack';
  }

  String get selectedPackName => packNameFor(selectedPackId);

  String get activePackName {
    final c = activeCase;
    return c == null ? '' : packNameFor(c.packId);
  }

  bool caseMatchesPack(CaseItem c, [String? packId]) {
    final selected = packId ?? selectedPackId;
    return selected == 'all_installed' || c.packId == selected;
  }

  Future<void> migrateDifficultyLanesToSingleActive() async {
    final activeEntries = progress.entries
        .where((e) => e.value.status == 'inProgress')
        .toList();
    if (activeEntries.length <= 1) return;

    // Prefer the active investigation matching the currently selected
    // difficulty, then keep the first remaining active case.
    MapEntry<String, CaseProgress>? keep;
    for (final entry in activeEntries) {
      if (entry.value.lane == difficultyPreference.name) {
        keep = entry;
        break;
      }
    }
    keep ??= activeEntries.first;

    for (final entry in activeEntries) {
      if (entry.key == keep.key) continue;
      entry.value
        ..status = 'unsolved'
        ..score = 0
        ..wrong = 0
        ..opened = []
        ..emailOrder = [];
    }
    await persist();
  }

  String get rank => detectiveRankForSolved(solved);

  int get nextRankSolved {
    if (solved < 15) return 15;
    if (solved < 75) return 75;
    if (solved < 200) return 200;
    if (solved < 400) return 400;
    if (solved < 650) return 650;
    if (solved < 900) return 900;
    return 900;
  }

  int get currentRankFloor {
    if (solved < 15) return 0;
    if (solved < 75) return 15;
    if (solved < 200) return 75;
    if (solved < 400) return 200;
    if (solved < 650) return 400;
    if (solved < 900) return 650;
    return 900;
  }

  double get rankProgress {
    if (solved >= 900) return 1;
    final span = nextRankSolved - currentRankFloor;
    if (span <= 0) return 1;
    return ((solved - currentRankFloor) / span).clamp(0.0, 1.0).toDouble();
  }

  Future<void> setMode(GameMode m) async {
    if (m == mode) return;
    setState(() => mode = m);
    await widget.store.setMode(m);
    if (hasActiveCase) {
      _scaffoldMessengerKey.currentState
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text(
              'Game Mode saved for next case. Current case remains $activeDifficultyLabel • $activeModeLabel.',
            ),
          ),
        );
    }
  }

  CaseDifficultyPreference _difficultyFromStore(String value) {
    switch (value) {
      case 'easy':
        return CaseDifficultyPreference.easy;
      case 'normal':
        return CaseDifficultyPreference.normal;
      case 'hard':
        return CaseDifficultyPreference.hard;
      default:
        return CaseDifficultyPreference.mixed;
    }
  }

  Future<void> setPack(String packId) async {
    if (packId == selectedPackId) return;
    setState(() => selectedPackId = packId);
    await widget.store.setSelectedPackId(packId);
    if (hasActiveCase) {
      _scaffoldMessengerKey.currentState
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text(
              'Case Pack saved for next case. Current case remains $activePackName • $activeDifficultyLabel • $activeModeLabel.',
            ),
          ),
        );
    }
  }

  Future<void> setDifficulty(CaseDifficultyPreference value) async {
    if (value == difficultyPreference) return;
    setState(() => difficultyPreference = value);
    await widget.store.setDifficulty(value.name);
    if (hasActiveCase) {
      _scaffoldMessengerKey.currentState
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text(
              'Difficulty saved for next case. Current case remains $activeDifficultyLabel • $activeModeLabel.',
            ),
          ),
        );
    }
  }

  Future<void> persist() async => widget.store.saveProgress(progress);

  Future<void> adjustCareerScore(int amount) async {
    setState(() => careerScore = max(0, careerScore + amount));
    await widget.store.setCareerScore(careerScore);
  }

  Future<void> recordFailedAttempt() async {
    setState(() => failedAttempts += 1);
    await widget.store.setFailedAttempts(failedAttempts);
  }

  Future<void> _openHowToPlay() async {
    final navigator = _navigatorKey.currentState;
    if (navigator == null) return;
    await navigator.push(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => const HowToPlayScreen(),
      ),
    );
  }

  CaseItem? findCase(String id) {
    for (final c in widget.data.cases) {
      if (c.id == id) return c;
    }
    return null;
  }

  bool caseMatchesPreference(CaseItem c, [CaseDifficultyPreference? pref]) {
    final selected = pref ?? difficultyPreference;
    switch (selected) {
      case CaseDifficultyPreference.easy:
        return c.difficulty.toLowerCase() == 'easy';
      case CaseDifficultyPreference.normal:
        return c.difficulty.toLowerCase() == 'normal';
      case CaseDifficultyPreference.hard:
        return c.difficulty.toLowerCase() == 'hard';
      case CaseDifficultyPreference.mixed:
        return true;
    }
  }

  Future<void> showDifficultyCompleteOptions() async {
    final context = _navigatorKey.currentContext;
    if (context == null) return;
    final label = difficultyPreference == CaseDifficultyPreference.mixed
        ? 'All difficulties'
        : '${difficultyPreference.name[0].toUpperCase()}${difficultyPreference.name.substring(1)}';
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '$selectedPackName • $label solved',
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 8),
              const Text(
                'There are no new or unsolved investigations left for this difficulty.',
              ),
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: () {
                  Navigator.pop(sheetContext);
                  setState(() => tab = 1);
                },
                icon: const Icon(Icons.folder_open),
                label: const Text('VIEW CASE ARCHIVE'),
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: () => Navigator.pop(sheetContext),
                child: const Text('CHOOSE ANOTHER DIFFICULTY'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  bool matchesDifficulty(CaseItem c) => caseMatchesPreference(c);

  CaseItem? randomFresh([String? lane, String? packId]) {
    final preference =
        lane == null ? difficultyPreference : _difficultyFromStore(lane);
    final selectedPack = packId ?? selectedPackId;
    final newCases = widget.data.cases
        .where((c) =>
            (!progress.containsKey(c.id) || progress[c.id]!.status == 'new') &&
            caseMatchesPreference(c, preference) &&
            caseMatchesPack(c, selectedPack))
        .toList();
    if (newCases.isNotEmpty) {
      return newCases[Random().nextInt(newCases.length)];
    }

    final unsolvedCases = widget.data.cases
        .where((c) =>
            progress[c.id]?.status == 'unsolved' &&
            caseMatchesPreference(c, preference) &&
            caseMatchesPack(c, selectedPack))
        .toList();
    if (unsolvedCases.isNotEmpty) {
      return unsolvedCases[Random().nextInt(unsolvedCases.length)];
    }
    return null;
  }

  bool get selectedDifficultyComplete {
    final hasAssignable = widget.data.cases.any((c) {
      final status = progress[c.id]?.status ?? 'new';
      return (status == 'new' || status == 'unsolved') &&
          matchesDifficulty(c) &&
          caseMatchesPack(c);
    });
    final hasAnySolved = widget.data.cases.any((c) =>
        progress[c.id]?.status == 'solved' &&
        matchesDifficulty(c) &&
        caseMatchesPack(c));
    return !hasAssignable && hasAnySolved;
  }

  int startingScoreFor(CaseItem c) {
    switch (c.difficulty.toLowerCase()) {
      case 'hard':
        return 3000;
      case 'normal':
        return 1500;
      default:
        return 1000;
    }
  }

  bool get hardRiskOptedIn =>
      difficultyPreference == CaseDifficultyPreference.hard;

  Future<void> play() async {
    final active = inProgressId;
    if (active != null) {
      final c = findCase(active);
      if (c != null) {
        final caseProgress = progress[active]!;
        if (caseProgress.emailOrder.isEmpty) {
          caseProgress.emailOrder = buildInvestigationEmailOrder(
            c,
            seenEmails: caseProgress.seenEmails,
          );
          caseProgress.seenEmails.addAll(
            caseProgress.emailOrder.where(
              (i) => !caseProgress.seenEmails.contains(i),
            ),
          );
          await persist();
        }
        if (!mounted) return;
        final navigator = _navigatorKey.currentState;
        if (navigator == null) return;
        await navigator.push(
          MaterialPageRoute(
            builder: (_) => InvestigationScreen(
              caseItem: c,
              data: widget.data,
              store: widget.store,
              progress: caseProgress,
              solvedBeforeCase: solved,
              nextMode: mode.name,
              nextDifficultyLane: difficultyPreference.name,
              nextPackId: selectedPackId,
              onSave: (id, p) async {
                progress[id] = p;
                await persist();
                if (mounted) setState(() {});
              },
              onSolved: () async {},
              onCareerScore: adjustCareerScore,
              onFailedAttempt: recordFailedAttempt,
              hardRisk:
                  caseProgress.lane == 'hard' &&
                  c.difficulty.toLowerCase() == 'hard',
              startingScoreFor: startingScoreFor,
              nextFresh: (lane, packId) => randomFresh(lane, packId),
            ),
          ),
        );
        if (mounted) setState(() {});
        return;
      }
    }

    final c = randomFresh();
    if (c == null) {
      await showDifficultyCompleteOptions();
      return;
    }

    final previous = progress[c.id];
    final previouslySeen = previous?.seenEmails ?? const <int>[];
    final selectedEmails = buildInvestigationEmailOrder(
      c,
      seenEmails: previouslySeen,
    );
    final caseProgress = CaseProgress(
      status: 'inProgress',
      mode: mode.name,
      lane: difficultyPreference.name,
      score: startingScoreFor(c),
      wrong: 0,
      opened: [],
      emailOrder: selectedEmails,
      seenEmails: [...previouslySeen],
    );
    caseProgress.seenEmails.addAll(
      selectedEmails.where((i) => !caseProgress.seenEmails.contains(i)),
    );
    progress[c.id] = caseProgress;
    await persist();

    if (!mounted) return;
    final navigator = _navigatorKey.currentState;
    if (navigator == null) return;
    await navigator.push(
      MaterialPageRoute(
        builder: (_) => InvestigationScreen(
          caseItem: c,
          data: widget.data,
          store: widget.store,
          progress: caseProgress,
          solvedBeforeCase: solved,
          nextMode: mode.name,
          nextDifficultyLane: difficultyPreference.name,
          nextPackId: selectedPackId,
          onSave: (id, p) async {
            progress[id] = p;
            await persist();
            if (mounted) setState(() {});
          },
          onSolved: () async {},
          onCareerScore: adjustCareerScore,
          onFailedAttempt: recordFailedAttempt,
          hardRisk: hardRiskOptedIn && c.difficulty.toLowerCase() == 'hard',
          startingScoreFor: startingScoreFor,
          nextFresh: (lane, packId) => randomFresh(lane, packId),
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final theme = ThemeData(
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xFF5265A9),
        brightness: Brightness.light,
      ),
      useMaterial3: true,
      scaffoldBackgroundColor: const Color(0xFFF6F7FB),
      cardTheme: const CardThemeData(
        elevation: 0,
        margin: EdgeInsets.zero,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide.none,
        ),
      ),
    );

    return MaterialApp(
      navigatorKey: _navigatorKey,
      scaffoldMessengerKey: _scaffoldMessengerKey,
      debugShowCheckedModeBanner: false,
      title: 'Occupation Unknown',
      theme: theme,
      home: Scaffold(
        body: SafeArea(
          child: IndexedStack(
            index: tab,
            children: [
              HomeTab(
                rank: rank,
                careerScore: careerScore,
                solved: solved,
                active: hasActiveCase,
                activeDifficulty: activeDifficultyLabel,
                activeMode: activeModeLabel,
                activePack: activePackName,
                selectedPackName: selectedPackName,
                selectedDifficultyComplete: selectedDifficultyComplete,
                mode: mode,
                onMode: setMode,
                difficultyPreference: difficultyPreference,
                onDifficulty: setDifficulty,
                onPlay: play,
                onViewArchive: () => setState(() => tab = 1),
                onHowToPlay: _openHowToPlay,
              ),
              CasesTab(
                data: widget.data,
                progress: progress,
                failedAttempts: failedAttempts,
                onReview: (c) => _navigatorKey.currentState?.push(
                  MaterialPageRoute(
                    builder: (_) => ArchiveReviewScreen(
                      caseItem: c,
                      progress: progress[c.id]!,
                    ),
                  ),
                ),
              ),
              PacksTab(
                data: widget.data,
                progress: progress,
                selectedPackId: selectedPackId,
                active: hasActiveCase,
                onSelectPack: setPack,
              ),
              ProfileTab(
                rank: rank,
                careerScore: careerScore,
                solved: solved,
                failedAttempts: failedAttempts,
                progress: progress,
                rankProgress: rankProgress,
                nextRankSolved: nextRankSolved,
              ),
            ],
          ),
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: tab,
          onDestinationSelected: (i) => setState(() => tab = i),
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.home_outlined),
              selectedIcon: Icon(Icons.home),
              label: 'Home',
            ),
            NavigationDestination(
              icon: Icon(Icons.folder_outlined),
              selectedIcon: Icon(Icons.folder),
              label: 'Cases',
            ),
            NavigationDestination(
              icon: Icon(Icons.inventory_2_outlined),
              selectedIcon: Icon(Icons.inventory_2),
              label: 'Packs',
            ),
            NavigationDestination(
              icon: Icon(Icons.person_outline),
              selectedIcon: Icon(Icons.person),
              label: 'Profile',
            ),
          ],
        ),
      ),
    );
  }
}

class HowToPlayScreen extends StatefulWidget {
  const HowToPlayScreen({super.key});

  @override
  State<HowToPlayScreen> createState() => _HowToPlayScreenState();
}

class _HowToPlayScreenState extends State<HowToPlayScreen> {
  final PageController controller = PageController();
  int page = 0;

  static const pages = [
    (
      icon: Icons.inbox_outlined,
      title: 'Read the Inbox',
      body:
          'Subject lines are free clues. Open an email only when you need more information. The goal is to understand the person behind the inbox.',
    ),
    (
      icon: Icons.manage_search,
      title: 'Guess the Occupation',
      body:
          'When you think you know the answer, tap GUESS OCCUPATION and search for the job. You have three guesses. If all three are wrong, the occupation stays hidden and the case remains unsolved.',
    ),
    (
      icon: Icons.insights_outlined,
      title: 'Use Information Wisely',
      body:
          'Quick Deduction: fewer emails opened means a higher final score.\n\nInformation Budget: each unread email has an information cost. Spend less to score more.',
    ),
  ];

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final last = page == pages.length - 1;
    return Scaffold(
      appBar: AppBar(
        title: const Text('How to Play'),
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: PageView.builder(
                controller: controller,
                itemCount: pages.length,
                onPageChanged: (value) => setState(() => page = value),
                itemBuilder: (_, index) {
                  final item = pages[index];
                  return Padding(
                    padding: const EdgeInsets.fromLTRB(28, 36, 28, 20),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          width: 110,
                          height: 110,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color:
                                Theme.of(context).colorScheme.primaryContainer,
                          ),
                          child: Icon(
                            item.icon,
                            size: 58,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                        ),
                        const SizedBox(height: 30),
                        Text(
                          item.title,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          item.body,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 16,
                            height: 1.55,
                            color: Colors.grey.shade700,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(
                pages.length,
                (index) => AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  width: page == index ? 24 : 8,
                  height: 8,
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    color: page == index
                        ? Theme.of(context).colorScheme.primary
                        : Colors.grey.shade300,
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 22, 20, 24),
              child: SizedBox(
                width: double.infinity,
                height: 58,
                child: FilledButton(
                  onPressed: () {
                    if (last) {
                      Navigator.pop(context);
                    } else {
                      controller.nextPage(
                        duration: const Duration(milliseconds: 260),
                        curve: Curves.easeOut,
                      );
                    }
                  },
                  child: Text(
                    last ? 'START INVESTIGATING' : 'NEXT',
                    style: const TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 16,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class HomeTab extends StatelessWidget {
  final String rank;
  final int careerScore;
  final int solved;
  final bool active;
  final String activeDifficulty;
  final String activeMode;
  final String activePack;
  final String selectedPackName;
  final bool selectedDifficultyComplete;
  final GameMode mode;
  final ValueChanged<GameMode> onMode;
  final CaseDifficultyPreference difficultyPreference;
  final ValueChanged<CaseDifficultyPreference> onDifficulty;
  final VoidCallback onPlay;
  final VoidCallback onViewArchive;
  final VoidCallback onHowToPlay;

  const HomeTab({
    super.key,
    required this.rank,
    required this.careerScore,
    required this.solved,
    required this.active,
    required this.activeDifficulty,
    required this.activeMode,
    required this.activePack,
    required this.selectedPackName,
    required this.selectedDifficultyComplete,
    required this.mode,
    required this.onMode,
    required this.difficultyPreference,
    required this.onDifficulty,
    required this.onPlay,
    required this.onViewArchive,
    required this.onHowToPlay,
  });

  @override
  Widget build(BuildContext context) {
    final difficultyLabel = difficultyPreference.name[0].toUpperCase() +
        difficultyPreference.name.substring(1);

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 28),
      children: [
        Stack(
          alignment: Alignment.center,
          children: [
            const Column(
              children: [
                Text(
                  'OCCUPATION',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    letterSpacing: 3,
                    fontSize: 14,
                    color: Color(0xFF65708A),
                  ),
                ),
                Text(
                  'UNKNOWN',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1,
                    fontSize: 34,
                    color: Color(0xFF14213D),
                  ),
                ),
              ],
            ),
            Positioned(
              right: 0,
              child: IconButton(
                tooltip: 'How to Play',
                onPressed: onHowToPlay,
                icon: const Icon(Icons.help_outline),
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 26,
                  backgroundColor: Theme.of(context).colorScheme.primaryContainer,
                  child: const Icon(Icons.manage_search, size: 30),
                ),
                const SizedBox(width: 15),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        rank,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 18,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '$solved cases solved • $careerScore Career Score',
                        style: TextStyle(color: Colors.grey.shade700),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),
        SizedBox(
          height: 76,
          child: FilledButton.icon(
            onPressed: onPlay,
            icon: Icon(active ? Icons.play_arrow : Icons.search, size: 28),
            label: Text(
              active ? 'CONTINUE CASE' : 'SOLVE CASE',
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
            ),
            style: FilledButton.styleFrom(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Center(
          child: Text(
            active
                ? 'Current Case: $activePack • $activeDifficulty • $activeMode'
                : 'Start a new $selectedPackName • $difficultyLabel • ${mode == GameMode.quick ? 'Quick' : 'Budget'} investigation.',
            style: TextStyle(color: Colors.grey.shade700),
          ),
        ),
        const SizedBox(height: 26),
        Text(
          active ? 'NEXT CASE PACK' : 'CASE PACK',
          style: const TextStyle(
            fontWeight: FontWeight.w800,
            letterSpacing: 1,
            color: Color(0xFF65708A),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            const Icon(Icons.inventory_2_outlined, size: 19),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                selectedPackName,
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
            const Text(
              'Change in Packs',
              style: TextStyle(fontSize: 12, color: Color(0xFF65708A)),
            ),
          ],
        ),
        const SizedBox(height: 24),
        Text(
          active ? 'NEXT CASE DIFFICULTY' : 'DIFFICULTY',
          style: const TextStyle(
            fontWeight: FontWeight.w800,
            letterSpacing: 1,
            color: Color(0xFF65708A),
          ),
        ),
        const SizedBox(height: 10),
        SegmentedButton<CaseDifficultyPreference>(
          segments: const [
            ButtonSegment(value: CaseDifficultyPreference.mixed, label: Text('Mixed')),
            ButtonSegment(value: CaseDifficultyPreference.easy, label: Text('Easy')),
            ButtonSegment(value: CaseDifficultyPreference.normal, label: Text('Normal')),
            ButtonSegment(value: CaseDifficultyPreference.hard, label: Text('Hard')),
          ],
          selected: {difficultyPreference},
          onSelectionChanged: (s) => onDifficulty(s.first),
          showSelectedIcon: false,
        ),
        const SizedBox(height: 9),
        if (selectedDifficultyComplete) ...[
          Row(
            children: [
              Icon(Icons.check_circle, size: 18, color: Colors.green.shade700),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  '${difficultyPreference == CaseDifficultyPreference.mixed ? selectedPackName : '$selectedPackName • $difficultyLabel'} fresh cases completed.',
                  style: TextStyle(
                    color: Colors.green.shade800,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: onViewArchive,
              icon: const Icon(Icons.folder_open),
              label: Text(
                difficultyPreference == CaseDifficultyPreference.mixed
                    ? 'VIEW CASE ARCHIVE'
                    : 'VIEW $difficultyLabel CASES',
              ),
            ),
          ),
        ] else
          Text(
            difficultyPreference == CaseDifficultyPreference.mixed
                ? 'Mixed: all difficulties, with no Hard failure penalty.'
                : difficultyPreference == CaseDifficultyPreference.hard
                    ? 'Hard: 3,000 starting points • highest Career Score potential • failure −300 Career Score.'
                    : difficultyPreference == CaseDifficultyPreference.normal
                        ? 'Normal: 1,500 starting points • higher Career Score potential • no failure penalty.'
                        : 'Easy: 1,000 starting points • no Career Score penalty.',
            style: TextStyle(color: Colors.grey.shade700),
          ),
        const SizedBox(height: 24),
        Text(
          active ? 'NEXT CASE GAME MODE' : 'GAME MODE',
          style: TextStyle(
            fontWeight: FontWeight.w800,
            letterSpacing: 1,
            color: Color(0xFF65708A),
          ),
        ),
        const SizedBox(height: 10),
        SegmentedButton<GameMode>(
          segments: const [
            ButtonSegment(
              value: GameMode.quick,
              icon: Icon(Icons.mark_email_unread_outlined),
              label: Text('Quick'),
            ),
            ButtonSegment(
              value: GameMode.budget,
              icon: Icon(Icons.savings_outlined),
              label: Text('Budget'),
            ),
          ],
          selected: {mode},
          onSelectionChanged: (s) => onMode(s.first),
          showSelectedIcon: false,
        ),
        const SizedBox(height: 9),
        Text(
          mode == GameMode.quick
              ? 'Open fewer emails for a better score.'
              : 'Spend fewer information points for a better score.',
          style: TextStyle(color: Colors.grey.shade700),
        ),
        if (active) ...[
          const SizedBox(height: 10),
          Text(
            'Selected Case Pack, Difficulty, and Game Mode will apply after the current case is finished.',
            style: TextStyle(
              color: Colors.orange.shade800,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
        const SizedBox(height: 24),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Row(
              children: [
                const Icon(Icons.shield_outlined),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Solved occupations are stored in the Case Archive for review.',
                    style: TextStyle(color: Colors.grey.shade800),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class InvestigationScreen extends StatefulWidget {
  final CaseItem caseItem;
  final GameData data;
  final GameStore store;
  final CaseProgress progress;
  final int solvedBeforeCase;
  final String nextMode;
  final String nextDifficultyLane;
  final String nextPackId;
  final Future<void> Function(String, CaseProgress) onSave;
  final Future<void> Function() onSolved;
  final Future<void> Function(int) onCareerScore;
  final Future<void> Function() onFailedAttempt;
  final bool hardRisk;
  final int Function(CaseItem) startingScoreFor;
  final CaseItem? Function(String lane, String packId) nextFresh;

  const InvestigationScreen({
    super.key,
    required this.caseItem,
    required this.data,
    required this.store,
    required this.progress,
    required this.solvedBeforeCase,
    required this.nextMode,
    required this.nextDifficultyLane,
    required this.nextPackId,
    required this.onSave,
    required this.onSolved,
    required this.onCareerScore,
    required this.onFailedAttempt,
    required this.hardRisk,
    required this.startingScoreFor,
    required this.nextFresh,
  });

  @override
  State<InvestigationScreen> createState() => _InvestigationScreenState();
}

class _InvestigationScreenState extends State<InvestigationScreen> {
  late CaseProgress p;
  int? selected;

  @override
  void initState() {
    super.initState();
    p = widget.progress;
    if (p.emailOrder.isEmpty) {
      p.emailOrder = buildInvestigationEmailOrder(
        widget.caseItem,
        seenEmails: p.seenEmails,
      );
      p.seenEmails.addAll(
        p.emailOrder.where((i) => !p.seenEmails.contains(i)),
      );
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _showModeTipIfNeeded());
  }

  Future<void> _showModeTipIfNeeded() async {
    if (!mounted) return;
    if (quick && !widget.store.quickTipSeen) {
      await widget.store.setQuickTipSeen(true);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          icon: const Icon(Icons.lightbulb_outline),
          title: const Text('Quick Deduction Tip'),
          content: const Text(
            'Start with the subject lines — they are free clues. Every new email you open lowers your final score potential, so open only what you need.',
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('GOT IT'),
            ),
          ],
        ),
      );
    } else if (!quick && !widget.store.budgetTipSeen) {
      await widget.store.setBudgetTipSeen(true);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          icon: const Icon(Icons.savings_outlined),
          title: const Text('Information Budget Tip'),
          content: const Text(
            'Each unread email shows its information cost. Spend carefully — the less information you buy, the higher your final score.',
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('GOT IT'),
            ),
          ],
        ),
      );
    }
  }

  bool get quick => p.mode == 'quick';

  Future<void> openMail(int i) async {
    if (!p.opened.contains(i)) {
      p.opened.add(i);
      if (!quick) {
        p.score = max(0, p.score - widget.caseItem.emails[i].cost);
      }
      await widget.onSave(widget.caseItem.id, p);
      if (quick && mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              behavior: SnackBarBehavior.floating,
              duration: const Duration(milliseconds: 1600),
              content: Text(
                'Score potential decreased • ${p.opened.length}/${p.emailOrder.length} emails opened',
              ),
            ),
          );
      }
    }
    if (mounted) setState(() => selected = i);
  }

  String normalize(String s) => s
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9 ]'), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  Future<void> guess() async {
    final result = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => GuessSheet(data: widget.data),
    );
    if (result == null) return;

    final occ = widget.data.occupations
        .firstWhere((o) => o.name == widget.caseItem.occupation);
    final g = normalize(result);
    final good =
        normalize(occ.name) == g || occ.accepted.map(normalize).contains(g);

    if (good) {
      if (quick) {
        final start = widget.startingScoreFor(widget.caseItem);
        final emailCount = max(1, p.emailOrder.length);
        final openedCount = p.opened.length;
        p.score = max(
          0,
          (start * (emailCount - openedCount) / emailCount).round(),
        );
      }
      p.status = 'solved';
      await widget.onSave(widget.caseItem.id, p);
      await widget.onSolved();
      await widget.onCareerScore(p.score);

      if (!mounted) return;
      await Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => ResultScreen(
            caseItem: widget.caseItem,
            progress: p,
            solvedCount: widget.solvedBeforeCase + 1,
            nextMode: widget.nextMode,
            nextDifficultyLane: widget.nextDifficultyLane,
            nextPackId: widget.nextPackId,
            data: widget.data,
            store: widget.store,
            onSave: widget.onSave,
            onSolved: widget.onSolved,
            onCareerScore: widget.onCareerScore,
            onFailedAttempt: widget.onFailedAttempt,
            hardRisk: widget.hardRisk,
            startingScoreFor: widget.startingScoreFor,            nextFresh: widget.nextFresh,
          ),
        ),
      );
      return;
    }

    p.wrong++;
    p.score = max(0, p.score - 200);

    if (p.wrong >= 3) {
      p.status = 'unsolved';
      p.score = 0;
      p.opened = [];
      p.emailOrder = [];
      if (widget.hardRisk) {
        await widget.onCareerScore(-300);
      }
      await widget.onFailedAttempt();
      await widget.onSave(widget.caseItem.id, p);

      if (!mounted) return;
      await Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => FailedCaseScreen(
            caseItem: widget.caseItem,
            progress: p,
            solvedCount: widget.solvedBeforeCase,
            nextMode: widget.nextMode,
            nextDifficultyLane: widget.nextDifficultyLane,
            nextPackId: widget.nextPackId,
            data: widget.data,
            store: widget.store,
            onSave: widget.onSave,
            onSolved: widget.onSolved,
            onCareerScore: widget.onCareerScore,
            onFailedAttempt: widget.onFailedAttempt,
            hardRisk: widget.hardRisk,
            startingScoreFor: widget.startingScoreFor,            nextFresh: widget.nextFresh,
          ),
        ),
      );
      return;
    }

    await widget.onSave(widget.caseItem.id, p);
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Row(
            children: [
              const Icon(Icons.close, color: Colors.white),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Incorrect • −200 points • ${3 - p.wrong} guesses left',
                ),
              ),
            ],
          ),
        ),
      );
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final mail = selected == null ? null : widget.caseItem.emails[selected!];
    return PopScope(
      canPop: mail == null,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && mail != null) {
          setState(() => selected = null);
        }
      },
      child: Scaffold(
      appBar: AppBar(
        leading: mail == null
            ? null
            : IconButton(
                tooltip: 'Back to Inbox',
                icon: const Icon(Icons.arrow_back),
                onPressed: () => setState(() => selected = null),
              ),
        titleSpacing: 16,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              mail == null ? 'Inbox' : 'Message',
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
            ),
            Text(
              '${widget.caseItem.id} • ${widget.caseItem.difficulty} • ${quick ? 'Quick' : 'Budget'}',
              style: const TextStyle(fontSize: 11.5),
            ),
          ],
        ),
        actions: [
          Container(
            margin: const EdgeInsets.only(right: 12),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.primaryContainer,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Center(
              child: Text(
                quick
                    ? '${p.opened.length}/${p.emailOrder.length} opened'
                    : '${p.score} pts',
                style: const TextStyle(fontWeight: FontWeight.w900),
              ),
            ),
          ),
        ],
      ),
      body: mail == null ? _buildInbox(context) : _buildMessage(context, mail),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: SizedBox(
          height: 58,
          child: FilledButton.icon(
            onPressed: guess,
            icon: const Icon(Icons.search),
            label: Text(
              'GUESS OCCUPATION  •  ${3 - p.wrong} LEFT',
              style: const TextStyle(fontWeight: FontWeight.w900),
            ),
          ),
        ),
      ),
      ),
    );
  }

  Widget _buildInbox(BuildContext context) {
    return Column(
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          color: Colors.white,
          child: Row(
            children: [
              Icon(Icons.inbox_outlined, color: Theme.of(context).colorScheme.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  quick
                      ? '${p.opened.length} / ${p.emailOrder.length} opened • fewer opened = higher score'
                      : '${p.emailOrder.length} messages • subject lines are free',
                  style: TextStyle(color: Colors.grey.shade700),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.separated(
            itemCount: p.emailOrder.length,
            separatorBuilder: (_, _) => const Divider(height: 1),
            itemBuilder: (_, position) {
              final i = p.emailOrder[position];
              final e = widget.caseItem.emails[i];
              final opened = p.opened.contains(i);
              return Material(
                color: opened ? const Color(0xFFF8F8FA) : Colors.white,
                child: InkWell(
                  onTap: () => openMail(i),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          margin: const EdgeInsets.only(top: 7),
                          width: 9,
                          height: 9,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: opened
                                ? Colors.transparent
                                : Theme.of(context).colorScheme.primary,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                e.from,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontWeight: opened ? FontWeight.w500 : FontWeight.w800,
                                  fontSize: 15,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                e.subject,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontWeight: opened ? FontWeight.w500 : FontWeight.w700,
                                  color: const Color(0xFF222733),
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                opened
                                    ? 'Opened • tap to reread free'
                                    : quick
                                        ? 'Unread message'
                                        : 'Unread • information cost shown at right',
                                style: TextStyle(
                                  color: Colors.grey.shade600,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (!quick) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: opened
                                  ? Colors.grey.shade100
                                  : Theme.of(context).colorScheme.secondaryContainer,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Text(
                              opened ? 'READ' : '${e.cost}',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w900,
                                color: opened
                                    ? Colors.grey.shade600
                                    : Theme.of(context).colorScheme.onSecondaryContainer,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildMessage(BuildContext context, EmailItem mail) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(18, 10, 18, 24),
      child: Card(
        color: Colors.white,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                mail.subject,
                style: Theme.of(context)
                    .textTheme
                    .headlineSmall
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 18),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(
                    radius: 22,
                    child: Text(
                      mail.from.isNotEmpty ? mail.from[0].toUpperCase() : '?',
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          mail.from,
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 15.5,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'to ${widget.caseItem.alias}',
                          style: TextStyle(color: Colors.grey.shade600),
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.more_vert, color: Colors.grey.shade500),
                ],
              ),
              const Divider(height: 34),
              SelectableText(
                mail.body,
                style: const TextStyle(fontSize: 16, height: 1.58),
              ),

            ],
          ),
        ),
      ),
    );
  }
}

class GuessSheet extends StatefulWidget {
  final GameData data;

  const GuessSheet({super.key, required this.data});

  @override
  State<GuessSheet> createState() => _GuessSheetState();
}

class _GuessSheetState extends State<GuessSheet> {
  final controller = TextEditingController();
  List<OccupationItem> hits = [];

  void search(String q) {
    q = q.trim().toLowerCase();
    setState(() {
      hits = q.isEmpty
          ? []
          : widget.data.occupations
              .where(
                (o) =>
                    o.name.toLowerCase().contains(q) ||
                    o.accepted.any((a) => a.toLowerCase().contains(q)),
              )
              .take(8)
              .toList();
    });
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        8,
        20,
        MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'What do they do for a living?',
            style: TextStyle(fontWeight: FontWeight.w900, fontSize: 22),
          ),
          const SizedBox(height: 5),
          Text(
            'Search the occupation dictionary. The suggestions do not reveal which answer is correct.',
            style: TextStyle(color: Colors.grey.shade600),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: controller,
            autofocus: true,
            onChanged: search,
            onSubmitted: (v) {
              if (v.trim().isNotEmpty) Navigator.pop(context, v.trim());
            },
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search),
              hintText: 'Type an occupation...',
            ),
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 280),
            child: ListView(
              shrinkWrap: true,
              children: hits
                  .map(
                    (o) => ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.work_outline),
                      title: Text(o.name),
                      onTap: () => Navigator.pop(context, o.name),
                    ),
                  )
                  .toList(),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: FilledButton(
              onPressed: () {
                final value = controller.text.trim();
                if (value.isNotEmpty) Navigator.pop(context, value);
              },
              child: const Text('SUBMIT GUESS'),
            ),
          ),
        ],
      ),
    );
  }
}

class ResultScreen extends StatelessWidget {
  final CaseItem caseItem;
  final CaseProgress progress;
  final int solvedCount;
  final String nextMode;
  final String nextDifficultyLane;
  final String nextPackId;
  final GameData data;
  final GameStore store;
  final Future<void> Function(String, CaseProgress) onSave;
  final Future<void> Function() onSolved;
  final Future<void> Function(int) onCareerScore;
  final Future<void> Function() onFailedAttempt;
  final bool hardRisk;
  final int Function(CaseItem) startingScoreFor;
  final CaseItem? Function(String lane, String packId) nextFresh;

  const ResultScreen({
    super.key,
    required this.caseItem,
    required this.progress,
    required this.solvedCount,
    required this.nextMode,
    required this.nextDifficultyLane,
    required this.nextPackId,
    required this.data,
    required this.store,
    required this.onSave,
    required this.onSolved,
    required this.onCareerScore,
    required this.onFailedAttempt,
    required this.hardRisk,
    required this.startingScoreFor,
    required this.nextFresh,
  });

  @override
  Widget build(BuildContext context) {
    final currentPackName =
        data.packById(caseItem.packId)?.name ?? caseItem.packId;
    final previousRank = detectiveRankForSolved(max(0, solvedCount - 1));
    final currentRank = detectiveRankForSolved(solvedCount);
    final promoted = previousRank != currentRank;
    final efficiency =
        (progress.score / startingScoreFor(caseItem) * 100).round();
    final stars = starRatingForEfficiency(efficiency);
    final nextDifficulty = difficultyLaneLabel(nextDifficultyLane);
    final nextModeLabel = caseModeLabel(nextMode);
    final nextPackName = nextPackId == 'all_installed'
        ? 'All Installed Packs'
        : (data.packById(nextPackId)?.name ?? 'Unknown Pack');

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 92,
                height: 92,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Theme.of(context).colorScheme.primaryContainer,
                ),
                child: Icon(
                  Icons.verified,
                  size: 58,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
              const SizedBox(height: 20),
              const Text(
                'CASE SOLVED',
                style: TextStyle(
                  fontWeight: FontWeight.w900,
                  letterSpacing: 2,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                caseItem.occupation,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '$currentPackName • ${caseItem.id} • ${caseItem.difficulty} • ${caseModeLabel(progress.mode)}',
                style: TextStyle(color: Colors.grey.shade600),
              ),
              if (promoted) ...[
                const SizedBox(height: 18),
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.military_tech, size: 34),
                    title: const Text(
                      'PROMOTION',
                      style: TextStyle(fontWeight: FontWeight.w900),
                    ),
                    subtitle: Text(
                      '$currentRank • $solvedCount cases solved',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 28),
              _StarRating(stars: stars),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _Metric('Emails', '${progress.opened.length}'),
                  ),
                  const SizedBox(width: 10),
                  Expanded(child: _Metric('Career', '+${progress.score}')),
                ],
              ),
              const SizedBox(height: 12),
              _Metric('Information Efficiency', '$efficiency%'),
              const SizedBox(height: 28),
              const Text(
                'NEXT CASE',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.3,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                nextPackName,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '$nextDifficulty • $nextModeLabel',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                'Your selected next-case settings',
                style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                height: 62,
                child: FilledButton.icon(
                  onPressed: () async {
                    final next = nextFresh(nextDifficultyLane, nextPackId);
                    if (next == null) {
                      if (context.mounted) Navigator.pop(context);
                      return;
                    }
                    final prior = store.loadProgress()[next.id];
                    final previouslySeen =
                        prior?.seenEmails ?? const <int>[];
                    final selectedEmails = buildInvestigationEmailOrder(
                      next,
                      seenEmails: previouslySeen,
                    );
                    final np = CaseProgress(
                      status: 'inProgress',
                      mode: nextMode,
                      lane: nextDifficultyLane,
                      score: startingScoreFor(next),
                      wrong: 0,
                      opened: [],
                      emailOrder: selectedEmails,
                      seenEmails: [...previouslySeen],
                    );
                    np.seenEmails.addAll(
                      selectedEmails.where(
                        (i) => !np.seenEmails.contains(i),
                      ),
                    );
                    await onSave(next.id, np);
                    if (!context.mounted) return;
                    Navigator.pushReplacement(
                      context,
                      MaterialPageRoute(
                        builder: (_) => InvestigationScreen(
                          caseItem: next,
                          data: data,
                          store: store,
                          progress: np,
                          solvedBeforeCase: solvedCount,
                          nextMode: nextMode,
                          nextDifficultyLane: nextDifficultyLane,
                          nextPackId: nextPackId,
                          onSave: onSave,
                          onSolved: onSolved,
                          onCareerScore: onCareerScore,
                          onFailedAttempt: onFailedAttempt,
                          hardRisk:
                              nextDifficultyLane == 'hard' &&
                              next.difficulty.toLowerCase() == 'hard',
                          startingScoreFor: startingScoreFor,
                          nextFresh: nextFresh,
                        ),
                      ),
                    );
                  },
                  icon: const Icon(Icons.skip_next),
                  label: const Text(
                    'NEXT CASE',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Back to Home'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class FailedCaseScreen extends StatelessWidget {
  final CaseItem caseItem;
  final CaseProgress progress;
  final int solvedCount;
  final String nextMode;
  final String nextDifficultyLane;
  final String nextPackId;
  final GameData data;
  final GameStore store;
  final Future<void> Function(String, CaseProgress) onSave;
  final Future<void> Function() onSolved;
  final Future<void> Function(int) onCareerScore;
  final Future<void> Function() onFailedAttempt;
  final bool hardRisk;
  final int Function(CaseItem) startingScoreFor;
  final CaseItem? Function(String lane, String packId) nextFresh;

  const FailedCaseScreen({
    super.key,
    required this.caseItem,
    required this.progress,
    required this.solvedCount,
    required this.nextMode,
    required this.nextDifficultyLane,
    required this.nextPackId,
    required this.data,
    required this.store,
    required this.onSave,
    required this.onSolved,
    required this.onCareerScore,
    required this.onFailedAttempt,
    required this.hardRisk,
    required this.startingScoreFor,
    required this.nextFresh,
  });

  @override
  Widget build(BuildContext context) {
    final currentPackName =
        data.packById(caseItem.packId)?.name ?? caseItem.packId;
    final nextDifficulty = difficultyLaneLabel(nextDifficultyLane);
    final nextModeLabel = caseModeLabel(nextMode);
    final nextPackName = nextPackId == 'all_installed'
        ? 'All Installed Packs'
        : (data.packById(nextPackId)?.name ?? 'Unknown Pack');

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.help_outline,
                size: 82,
                color: Colors.orange.shade600,
              ),
              const SizedBox(height: 18),
              const Text(
                'CASE UNSOLVED',
                style: TextStyle(
                  fontWeight: FontWeight.w900,
                  letterSpacing: 2,
                ),
              ),
              const SizedBox(height: 10),
              const Text(
                'OCCUPATION UNKNOWN',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 29,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '$currentPackName • ${caseItem.id} • ${caseItem.difficulty} • ${caseModeLabel(progress.mode)}',
                style: TextStyle(color: Colors.grey.shade600),
              ),
              const SizedBox(height: 12),
              Text(
                hardRisk
                    ? 'Three incorrect guesses. The occupation remains hidden. Final Score is 0 and 300 Career Score is deducted.'
                    : 'Three incorrect guesses. The occupation remains hidden and this investigation may be reassigned later.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.grey.shade700,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 28),
              const _StarRating(stars: 0),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _Metric('Emails', '${progress.opened.length}'),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(child: _Metric('Career', '+0')),
                ],
              ),
              const SizedBox(height: 28),
              const Text(
                'NEXT CASE',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.3,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                nextPackName,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '$nextDifficulty • $nextModeLabel',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                'Your selected next-case settings',
                style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                height: 60,
                child: FilledButton.icon(
                  onPressed: () async {
                    final next = nextFresh(nextDifficultyLane, nextPackId);
                    if (next == null) {
                      if (context.mounted) Navigator.pop(context);
                      return;
                    }
                    final prior = store.loadProgress()[next.id];
                    final previouslySeen =
                        prior?.seenEmails ?? const <int>[];
                    final selectedEmails = buildInvestigationEmailOrder(
                      next,
                      seenEmails: previouslySeen,
                    );
                    final np = CaseProgress(
                      status: 'inProgress',
                      mode: nextMode,
                      lane: nextDifficultyLane,
                      score: startingScoreFor(next),
                      wrong: 0,
                      opened: [],
                      emailOrder: selectedEmails,
                      seenEmails: [...previouslySeen],
                    );
                    np.seenEmails.addAll(
                      selectedEmails.where(
                        (i) => !np.seenEmails.contains(i),
                      ),
                    );
                    await onSave(next.id, np);
                    if (!context.mounted) return;
                    Navigator.pushReplacement(
                      context,
                      MaterialPageRoute(
                        builder: (_) => InvestigationScreen(
                          caseItem: next,
                          data: data,
                          store: store,
                          progress: np,
                          solvedBeforeCase: solvedCount,
                          nextMode: nextMode,
                          nextDifficultyLane: nextDifficultyLane,
                          nextPackId: nextPackId,
                          onSave: onSave,
                          onSolved: onSolved,
                          onCareerScore: onCareerScore,
                          onFailedAttempt: onFailedAttempt,
                          hardRisk:
                              nextDifficultyLane == 'hard' &&
                              next.difficulty.toLowerCase() == 'hard',
                          startingScoreFor: startingScoreFor,
                          nextFresh: nextFresh,
                        ),
                      ),
                    );
                  },
                  icon: const Icon(Icons.skip_next),
                  label: const Text(
                    'NEXT CASE',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Back to Home'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StarRating extends StatelessWidget {
  final int stars;

  const _StarRating({required this.stars});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        child: Column(
          children: [
            Text(
              starText(stars),
              style: TextStyle(
                fontSize: 30,
                letterSpacing: 3,
                color: stars == 0 ? Colors.grey.shade500 : Colors.amber.shade700,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              stars == 1 ? '1 Star' : '$stars Stars',
              style: const TextStyle(fontWeight: FontWeight.w900),
            ),
          ],
        ),
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  final String label;
  final String value;

  const _Metric(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          Text(label, style: TextStyle(color: Colors.grey.shade600)),
          const SizedBox(height: 5),
          Text(
            value,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
          ),
        ],
      ),
    );
  }
}

class CasesTab extends StatelessWidget {
  final GameData data;
  final Map<String, CaseProgress> progress;
  final int failedAttempts;
  final ValueChanged<CaseItem> onReview;

  const CasesTab({
    super.key,
    required this.data,
    required this.progress,
    required this.failedAttempts,
    required this.onReview,
  });

  @override
  Widget build(BuildContext context) {
    final solvedCases = data.cases
        .where((c) => progress[c.id]?.status == 'solved')
        .toList();
    final totalAttempts = solvedCases.length + failedAttempts;
    final successRate = totalAttempts == 0
        ? 0
        : (solvedCases.length / totalAttempts * 100).round();

    return Scaffold(
      appBar: AppBar(title: const Text('Case Archive')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Expanded(
                      child: _Metric('Solved', '${solvedCases.length}'),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _Metric('Failed Attempts', '$failedAttempts'),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _Metric('Success', '$successRate%'),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: solvedCases.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.folder_open,
                            size: 52,
                            color: Colors.grey.shade400,
                          ),
                          const SizedBox(height: 12),
                          const Text(
                            'No solved cases yet',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 18,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            'Only occupations you successfully identify appear in the Archive.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Colors.grey.shade600),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                    itemCount: solvedCases.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (_, i) {
                      final c = solvedCases[i];
                      final p = progress[c.id]!;
                      return Card(
                        child: ListTile(
                          onTap: () => onReview(c),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 7,
                          ),
                          leading: CircleAvatar(
                            backgroundColor: Colors.green.shade50,
                            child: Icon(
                              Icons.check,
                              color: Colors.green.shade700,
                            ),
                          ),
                          title: Text(
                            c.occupation,
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          subtitle: Text(
                            '${c.difficulty} • ${p.mode == 'quick' ? 'Quick' : 'Budget'} • Score ${p.score}',
                          ),
                          trailing: const Icon(Icons.chevron_right),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class ArchiveReviewScreen extends StatelessWidget {
  final CaseItem caseItem;
  final CaseProgress progress;

  const ArchiveReviewScreen({
    super.key,
    required this.caseItem,
    required this.progress,
  });

  @override
  Widget build(BuildContext context) {
    final solved = progress.status == 'solved';
    return Scaffold(
      appBar: AppBar(title: Text(caseItem.id)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    solved ? 'SOLVED' : 'FAILED',
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      color: solved ? Colors.green.shade700 : Colors.red.shade700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    caseItem.occupation,
                    style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    'Final score ${progress.score} • ${progress.opened.length} emails opened',
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          ...(progress.emailOrder.isEmpty
                  ? List<int>.generate(min(8, caseItem.emails.length), (i) => i)
                  : progress.emailOrder)
              .map(
            (i) {
              final e = caseItem.emails[i];
              return Card(
                child: ExpansionTile(
                  title: Text(e.subject),
                  subtitle: Text(e.from),
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: SelectableText(e.body),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 30),
          const Center(
            child: Text('Solved case review only'),
          ),
        ],
      ),
    );
  }
}

class PacksTab extends StatelessWidget {
  final GameData data;
  final Map<String, CaseProgress> progress;
  final String selectedPackId;
  final bool active;
  final ValueChanged<String> onSelectPack;

  const PacksTab({
    super.key,
    required this.data,
    required this.progress,
    required this.selectedPackId,
    required this.active,
    required this.onSelectPack,
  });

  int solvedFor(String packId) => data.cases
      .where((c) => c.packId == packId && progress[c.id]?.status == 'solved')
      .length;

  int unsolvedFor(String packId) => data.cases
      .where((c) => c.packId == packId && progress[c.id]?.status == 'unsolved')
      .length;

  int freshFor(String packId) => data.cases
      .where((c) =>
          c.packId == packId &&
          (!progress.containsKey(c.id) || progress[c.id]!.status == 'new'))
      .length;

  bool activeFor(String packId) => data.cases.any(
        (c) => c.packId == packId && progress[c.id]?.status == 'inProgress',
      );

  @override
  Widget build(BuildContext context) {
    final installedCases = data.cases.length;
    final installedSolved =
        progress.values.where((p) => p.status == 'solved').length;

    return Scaffold(
      appBar: AppBar(title: const Text('Case Packs')),
      body: RadioGroup<String>(
        groupValue: selectedPackId,
        onChanged: (value) {
          if (value != null) onSelectPack(value);
        },
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
          Card(
            child: RadioListTile<String>(
              value: 'all_installed',
              title: const Text(
                'All Installed Packs',
                style: TextStyle(fontWeight: FontWeight.w900),
              ),
              subtitle: Text(
                '$installedSolved/$installedCases solved • mix cases from every installed pack',
              ),
              secondary: const Icon(Icons.all_inbox_outlined),
            ),
          ),
          const SizedBox(height: 12),
          ...data.packs.map((pack) {
            final caseCount =
                data.cases.where((c) => c.packId == pack.id).length;
            final solved = solvedFor(pack.id);
            final unsolved = unsolvedFor(pack.id);
            final fresh = freshFor(pack.id);
            final hasActive = activeFor(pack.id);
            final progressValue =
                caseCount == 0 ? 0.0 : solved / caseCount;

            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(8, 8, 8, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      RadioListTile<String>(
                        value: pack.id,
                        title: Text(
                          pack.name,
                          style: const TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        subtitle: Text(pack.description),
                        secondary: const Icon(Icons.inventory_2),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: LinearProgressIndicator(value: progressValue),
                      ),
                      const SizedBox(height: 8),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Text(
                          '$solved/$caseCount solved'
                          '${hasActive ? ' • 1 active' : ''}'
                          '${unsolved > 0 ? ' • $unsolved unsolved' : ''}'
                          ' • $fresh new',
                        ),
                      ),
                      const SizedBox(height: 10),
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 12),
                        child: Chip(label: Text('INSTALLED')),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
          const SizedBox(height: 4),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  Icon(
                    Icons.add_box_outlined,
                    size: 38,
                    color: Colors.grey.shade500,
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Expansion-ready',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'New Case Packs can now be added without changing rank, Career Score, or the core investigation engine.',
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
          if (active) ...[
            const SizedBox(height: 12),
            Text(
              'Changing Case Pack while an investigation is active applies to the next case.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.orange.shade800,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
          ],
        ),
      ),
    );
  }
}

class ProfileTab extends StatelessWidget {
  final String rank;
  final int careerScore;
  final int solved;
  final int failedAttempts;
  final Map<String, CaseProgress> progress;
  final double rankProgress;
  final int nextRankSolved;

  const ProfileTab({
    super.key,
    required this.rank,
    required this.careerScore,
    required this.solved,
    required this.failedAttempts,
    required this.progress,
    required this.rankProgress,
    required this.nextRankSolved,
  });

  @override
  Widget build(BuildContext context) {
    final solvedRuns =
        progress.values.where((p) => p.status == 'solved').toList();
    final totalAttempts = solved + failedAttempts;
    final accuracy =
        totalAttempts == 0 ? 0 : (solved / totalAttempts * 100).round();
    final avgEmails = solvedRuns.isEmpty
        ? '0.0'
        : (solvedRuns.fold<int>(0, (sum, p) => sum + p.opened.length) /
                solvedRuns.length)
            .toStringAsFixed(1);

    return Scaffold(
      appBar: AppBar(title: const Text('Detective Profile')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Center(
            child: CircleAvatar(
              radius: 42,
              child: const Icon(Icons.manage_search, size: 46),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            rank,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900),
          ),
          Text('$solved Cases Solved • $careerScore Career Score', textAlign: TextAlign.center),
          const SizedBox(height: 14),
          LinearProgressIndicator(value: rankProgress),
          const SizedBox(height: 6),
          Text(
            solved >= 900 ? 'Top career rank reached' : '${nextRankSolved - solved} cases to next promotion',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
          ),
          const SizedBox(height: 24),
          Row(
            children: [
              Expanded(child: _Metric('Solved', '$solved')),
              const SizedBox(width: 10),
              Expanded(child: _Metric('Failed Attempts', '$failedAttempts')),
              const SizedBox(width: 10),
              Expanded(child: _Metric('Accuracy', '$accuracy%')),
            ],
          ),
          const SizedBox(height: 10),
          _Metric('Average Emails Opened', avgEmails),
          const SizedBox(height: 20),
          Card(
            child: ListTile(
              leading: const Icon(Icons.military_tech_outlined),
              title: const Text('Career progression'),
              subtitle: Text(
                solved >= 900
                    ? 'Chief Investigator achieved. Lifetime solved cases and Career Score continue to grow.'
                    : 'Rank is earned by solving unique cases. Every Easy, Normal, or Hard case counts as one solved investigation.',
              ),
            ),
          ),
        ],
      ),
    );
  }
}
