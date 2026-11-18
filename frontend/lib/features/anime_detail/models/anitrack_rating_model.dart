class AniTrackRatingModel {
  final int animeId;
  final double? anitrackRating;
  final int totalRatings;
  final int? userRating;

  const AniTrackRatingModel({
    required this.animeId,
    this.anitrackRating,
    this.totalRatings = 0,
    this.userRating,
  });

  bool get hasUserRated => userRating != null && userRating! > 0;
  bool get hasCommunityRatings => totalRatings > 0 && anitrackRating != null;

  AniTrackRatingModel copyWith({
    int? animeId,
    double? anitrackRating,
    int? totalRatings,
    int? userRating,
    bool clearUserRating = false,
  }) {
    return AniTrackRatingModel(
      animeId: animeId ?? this.animeId,
      anitrackRating: anitrackRating ?? this.anitrackRating,
      totalRatings: totalRatings ?? this.totalRatings,
      userRating: clearUserRating ? null : (userRating ?? this.userRating),
    );
  }

  factory AniTrackRatingModel.fromJson(Map<String, dynamic> json) {
    return AniTrackRatingModel(
      animeId: json['anime_id'] as int? ?? 0,
      anitrackRating: (json['anitrack_rating'] as num?)?.toDouble(),
      totalRatings: json['total_ratings'] as int? ?? 0,
      userRating: json['user_rating'] as int?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'anime_id': animeId,
      'anitrack_rating': anitrackRating,
      'total_ratings': totalRatings,
      'user_rating': userRating,
    };
  }
}
