class TournamentCompetitorModel {
  final int animeId;
  final String title;
  final String? coverImage;
  final int seed;
  final int votes;

  const TournamentCompetitorModel({
    required this.animeId,
    required this.title,
    this.coverImage,
    required this.seed,
    this.votes = 0,
  });

  factory TournamentCompetitorModel.fromJson(Map<String, dynamic> json) {
    return TournamentCompetitorModel(
      animeId: json['anime_id'] as int,
      title: json['title'] as String? ?? 'Anime',
      coverImage: json['cover_image'] as String?,
      seed: json['seed'] as int? ?? 1,
      votes: json['votes'] as int? ?? 0,
    );
  }
}

class TournamentMatchupModel {
  final String id;
  final String roundName;
  final TournamentCompetitorModel competitor1;
  final TournamentCompetitorModel competitor2;
  final int? winnerAnimeId;
  final int? userVotedId;

  const TournamentMatchupModel({
    required this.id,
    required this.roundName,
    required this.competitor1,
    required this.competitor2,
    this.winnerAnimeId,
    this.userVotedId,
  });

  factory TournamentMatchupModel.fromJson(Map<String, dynamic> json) {
    return TournamentMatchupModel(
      id: json['id'] as String,
      roundName: json['round_name'] as String? ?? 'Matchup',
      competitor1: TournamentCompetitorModel.fromJson(json['competitor1'] as Map<String, dynamic>),
      competitor2: TournamentCompetitorModel.fromJson(json['competitor2'] as Map<String, dynamic>),
      winnerAnimeId: json['winner_anime_id'] as int?,
      userVotedId: json['user_voted_id'] as int?,
    );
  }
}

class SeasonalTournamentModel {
  final String id;
  final String title;
  final String season;
  final int year;
  final String status;
  final int totalVotes;
  final List<TournamentMatchupModel> matchups;

  const SeasonalTournamentModel({
    required this.id,
    required this.title,
    required this.season,
    required this.year,
    required this.status,
    required this.totalVotes,
    required this.matchups,
  });

  factory SeasonalTournamentModel.fromJson(Map<String, dynamic> json) {
    final rawMatchups = (json['matchups'] as List<dynamic>?) ?? [];
    return SeasonalTournamentModel(
      id: json['id'] as String,
      title: json['title'] as String? ?? 'Seasonal Tournament',
      season: json['season'] as String? ?? 'FALL',
      year: json['year'] as int? ?? 2024,
      status: json['status'] as String? ?? 'active',
      totalVotes: json['total_votes'] as int? ?? 0,
      matchups: rawMatchups.map((m) => TournamentMatchupModel.fromJson(m as Map<String, dynamic>)).toList(),
    );
  }
}
