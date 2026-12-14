class EmailItem {
  final String subject;
  final String from;
  final int cost;
  final String body;
  final String clueRole;
  final String subjectStrength;

  EmailItem({
    required this.subject,
    required this.from,
    required this.cost,
    required this.body,
    this.clueRole = 'context',
    this.subjectStrength = 'weak',
  });

  factory EmailItem.fromJson(Map<String, dynamic> j) => EmailItem(
        subject: j['subject'],
        from: j['from'],
        cost: j['cost'],
        body: j['body'],
        clueRole: j['clueRole'] ?? 'context',
        subjectStrength: j['subjectStrength'] ?? 'weak',
      );
}

class CaseItem {
  final String id, alias, occupation, difficulty, packId;
  final List<EmailItem> emails;

  CaseItem({
    required this.id,
    required this.alias,
    required this.occupation,
    required this.difficulty,
    required this.packId,
    required this.emails,
  });

  factory CaseItem.fromJson(Map<String, dynamic> j) => CaseItem(
        id: j['id'],
        alias: j['alias'],
        occupation: j['occupation'],
        difficulty: j['difficulty'],
        packId: j['packId'] ?? 'starter_archive',
        emails: (j['emails'] as List)
            .map((e) => EmailItem.fromJson(e))
            .toList(),
      );
}

class PackItem {
  final String id;
  final String name;
  final String description;
  final bool included;
  final int sortOrder;

  PackItem({
    required this.id,
    required this.name,
    required this.description,
    required this.included,
    required this.sortOrder,
  });

  factory PackItem.fromJson(Map<String, dynamic> j) => PackItem(
        id: j['id'],
        name: j['name'],
        description: j['description'] ?? '',
        included: j['included'] ?? false,
        sortOrder: j['sortOrder'] ?? 0,
      );
}

class OccupationItem {
  final String name;
  final List<String> accepted;

  OccupationItem({required this.name, required this.accepted});

  factory OccupationItem.fromJson(Map<String, dynamic> j) => OccupationItem(
        name: j['name'],
        accepted: List<String>.from(j['accepted']),
      );
}

class GameData {
  final List<PackItem> packs;
  final List<CaseItem> cases;
  final List<OccupationItem> occupations;

  GameData(this.packs, this.cases, this.occupations);

  factory GameData.fromJson(Map<String, dynamic> j) => GameData(
        (j['packs'] as List? ?? const [])
            .map((e) => PackItem.fromJson(e))
            .toList(),
        (j['cases'] as List).map((e) => CaseItem.fromJson(e)).toList(),
        (j['occupations'] as List)
            .map((e) => OccupationItem.fromJson(e))
            .toList(),
      );

  PackItem? packById(String id) {
    for (final pack in packs) {
      if (pack.id == id) return pack;
    }
    return null;
  }
}
