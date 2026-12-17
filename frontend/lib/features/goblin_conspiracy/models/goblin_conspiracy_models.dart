class GoblinPuzzleNodeModel {
  final String id;
  final int column; // 0 = operative, 1 = evidence, 2 = target
  final String label;
  final String sublabel;
  final String tag;

  const GoblinPuzzleNodeModel({
    required this.id,
    required this.column,
    required this.label,
    this.sublabel = '',
    this.tag = '',
  });

  factory GoblinPuzzleNodeModel.fromJson(Map<String, dynamic> json) {
    return GoblinPuzzleNodeModel(
      id: (json['id'] as String?) ?? '',
      column: ((json['column'] as num?)?.toInt() ?? 0).clamp(0, 2),
      label: (json['label'] as String?) ?? '',
      sublabel: (json['sublabel'] as String?) ?? '',
      tag: (json['tag'] as String?) ?? '',
    );
  }
}

class GoblinPuzzleLinkModel {
  final String fromId;
  final String toId;

  const GoblinPuzzleLinkModel({
    required this.fromId,
    required this.toId,
  });

  /// Order-independent key so connecting either direction matches cleanly.
  String get canonicalKey {
    return fromId.compareTo(toId) <= 0 ? '$fromId::$toId' : '$toId::$fromId';
  }

  factory GoblinPuzzleLinkModel.fromJson(Map<String, dynamic> json) {
    return GoblinPuzzleLinkModel(
      fromId: (json['from_id'] as String?) ?? '',
      toId: (json['to_id'] as String?) ?? '',
    );
  }
}

class GoblinConspiracyCaseModel {
  final int id;
  final String slug;
  final String caseNumber;
  final String title;
  final String codename;
  final String category;
  final String briefing;
  final String confessionEpilogue;
  final String difficulty;
  final int timeLimitSeconds;
  final List<GoblinPuzzleNodeModel> nodes;
  final List<GoblinPuzzleLinkModel> links;
  final List<String> distractorHints;
  final bool isDaily;
  final int priority;
  final bool isActive;
  final int? viewerBestScore;
  final int? viewerBestTimeSeconds;
  final int? viewerMaxCombo;
  final int viewerSolvesCount;

  const GoblinConspiracyCaseModel({
    required this.id,
    required this.slug,
    required this.caseNumber,
    required this.title,
    required this.codename,
    this.category = 'budget_heist',
    required this.briefing,
    required this.confessionEpilogue,
    this.difficulty = 'recruit',
    this.timeLimitSeconds = 90,
    this.nodes = const [],
    this.links = const [],
    this.distractorHints = const [],
    this.isDaily = false,
    this.priority = 10,
    this.isActive = true,
    this.viewerBestScore,
    this.viewerBestTimeSeconds,
    this.viewerMaxCombo,
    this.viewerSolvesCount = 0,
  });

  bool get isSolved => viewerSolvesCount > 0;

  factory GoblinConspiracyCaseModel.fromJson(Map<String, dynamic> json) {
    final rawNodes = json['nodes'];
    final rawLinks = json['links'];
    final rawHints = json['distractor_hints'];
    return GoblinConspiracyCaseModel(
      id: (json['id'] as num?)?.toInt() ?? 0,
      slug: (json['slug'] as String?) ?? '',
      caseNumber: (json['case_number'] as String?) ?? 'CASE',
      title: (json['title'] as String?) ?? '',
      codename: (json['codename'] as String?) ?? '',
      category: (json['category'] as String?) ?? 'budget_heist',
      briefing: (json['briefing'] as String?) ?? '',
      confessionEpilogue: (json['confession_epilogue'] as String?) ?? '',
      difficulty: (json['difficulty'] as String?) ?? 'recruit',
      timeLimitSeconds: (json['time_limit_seconds'] as num?)?.toInt() ?? 90,
      nodes: rawNodes is List
          ? rawNodes
              .whereType<Map>()
              .map((m) => GoblinPuzzleNodeModel.fromJson(Map<String, dynamic>.from(m)))
              .toList(growable: false)
          : const [],
      links: rawLinks is List
          ? rawLinks
              .whereType<Map>()
              .map((m) => GoblinPuzzleLinkModel.fromJson(Map<String, dynamic>.from(m)))
              .toList(growable: false)
          : const [],
      distractorHints: rawHints is List
          ? rawHints.map((e) => e.toString()).toList(growable: false)
          : const [],
      isDaily: json['is_daily'] == true,
      priority: (json['priority'] as num?)?.toInt() ?? 10,
      isActive: json['is_active'] != false,
      viewerBestScore: (json['viewer_best_score'] as num?)?.toInt(),
      viewerBestTimeSeconds: (json['viewer_best_time_seconds'] as num?)?.toInt(),
      viewerMaxCombo: (json['viewer_max_combo'] as num?)?.toInt(),
      viewerSolvesCount: (json['viewer_solves_count'] as num?)?.toInt() ?? 0,
    );
  }
}

class GoblinConspiracyStoryModel {
  final int id;
  final String issueNumber;
  final String title;
  final String department;
  final String clearanceLevel;
  final String summary;
  final String body;
  final String? redactedSecret;
  final int credibleVotes;
  final int tinfoilVotes;
  final String? viewerVote;
  final int priority;

  const GoblinConspiracyStoryModel({
    required this.id,
    required this.issueNumber,
    required this.title,
    required this.department,
    required this.clearanceLevel,
    required this.summary,
    required this.body,
    this.redactedSecret,
    this.credibleVotes = 0,
    this.tinfoilVotes = 0,
    this.viewerVote,
    this.priority = 10,
  });

  GoblinConspiracyStoryModel copyWithVote({
    required int credibleVotes,
    required int tinfoilVotes,
    required String? viewerVote,
  }) {
    return GoblinConspiracyStoryModel(
      id: id,
      issueNumber: issueNumber,
      title: title,
      department: department,
      clearanceLevel: clearanceLevel,
      summary: summary,
      body: body,
      redactedSecret: redactedSecret,
      credibleVotes: credibleVotes,
      tinfoilVotes: tinfoilVotes,
      viewerVote: viewerVote,
      priority: priority,
    );
  }

  factory GoblinConspiracyStoryModel.fromJson(Map<String, dynamic> json) {
    return GoblinConspiracyStoryModel(
      id: (json['id'] as num?)?.toInt() ?? 0,
      issueNumber: (json['issue_number'] as String?) ?? 'MEMO',
      title: (json['title'] as String?) ?? '',
      department: (json['department'] as String?) ?? '',
      clearanceLevel: (json['clearance_level'] as String?) ?? 'CLASSIFIED',
      summary: (json['summary'] as String?) ?? '',
      body: (json['body'] as String?) ?? '',
      redactedSecret: json['redacted_secret'] as String?,
      credibleVotes: (json['credible_votes'] as num?)?.toInt() ?? 0,
      tinfoilVotes: (json['tinfoil_votes'] as num?)?.toInt() ?? 0,
      viewerVote: json['viewer_vote'] as String?,
      priority: (json['priority'] as num?)?.toInt() ?? 10,
    );
  }
}

class GoblinPersonalStatsModel {
  final int casesSolved;
  final int totalBestScore;
  final int highestCombo;
  final bool dailySolved;

  const GoblinPersonalStatsModel({
    this.casesSolved = 0,
    this.totalBestScore = 0,
    this.highestCombo = 0,
    this.dailySolved = false,
  });

  factory GoblinPersonalStatsModel.fromJson(Map<String, dynamic> json) {
    return GoblinPersonalStatsModel(
      casesSolved: (json['cases_solved'] as num?)?.toInt() ?? 0,
      totalBestScore: (json['total_best_score'] as num?)?.toInt() ?? 0,
      highestCombo: (json['highest_combo'] as num?)?.toInt() ?? 0,
      dailySolved: json['daily_solved'] == true,
    );
  }
}

class GoblinConspiracyPublicData {
  final Map<String, bool> sectionsEnabled;
  final GoblinConspiracyCaseModel? dailyCase;
  final List<GoblinConspiracyCaseModel> cases;
  final List<GoblinConspiracyStoryModel> stories;
  final GoblinPersonalStatsModel personalStats;

  const GoblinConspiracyPublicData({
    this.sectionsEnabled = const {},
    this.dailyCase,
    this.cases = const [],
    this.stories = const [],
    this.personalStats = const GoblinPersonalStatsModel(),
  });

  bool sectionEnabled(String key) => sectionsEnabled[key] ?? true;

  factory GoblinConspiracyPublicData.fromJson(Map<String, dynamic> json) {
    final rawSections = json['sections_enabled'];
    final sections = <String, bool>{};
    if (rawSections is Map) {
      for (final entry in rawSections.entries) {
        if (entry.value is bool) {
          sections[entry.key.toString()] = entry.value as bool;
        }
      }
    }
    final rawCases = json['cases'];
    final rawStories = json['stories'];
    return GoblinConspiracyPublicData(
      sectionsEnabled: sections,
      dailyCase: json['daily_case'] is Map
          ? GoblinConspiracyCaseModel.fromJson(
              Map<String, dynamic>.from(json['daily_case'] as Map),
            )
          : null,
      cases: rawCases is List
          ? rawCases
              .whereType<Map>()
              .map((m) => GoblinConspiracyCaseModel.fromJson(Map<String, dynamic>.from(m)))
              .toList(growable: false)
          : const [],
      stories: rawStories is List
          ? rawStories
              .whereType<Map>()
              .map((m) => GoblinConspiracyStoryModel.fromJson(Map<String, dynamic>.from(m)))
              .toList(growable: false)
          : const [],
      personalStats: json['personal_stats'] is Map
          ? GoblinPersonalStatsModel.fromJson(
              Map<String, dynamic>.from(json['personal_stats'] as Map),
            )
          : const GoblinPersonalStatsModel(),
    );
  }
}
