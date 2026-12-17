import 'package:anitrack/features/anime_detail/models/episode_note_model.dart';
import 'package:anitrack/shared/models/anime_model.dart';

class AnimeJourneyReceiptModel {
  final int animeId;
  final String animeTitle;
  final String? coverImage;
  final String userHandle;
  final int episodesWatched;
  final int? totalEpisodes;
  final double totalHoursSpent;
  final double? averageNoteRating;
  final int notesCount;
  final EpisodeNoteModel? favoriteEpisodeNote;
  final String? completedDate;
  final String receiptCode;

  const AnimeJourneyReceiptModel({
    required this.animeId,
    required this.animeTitle,
    this.coverImage,
    required this.userHandle,
    required this.episodesWatched,
    this.totalEpisodes,
    required this.totalHoursSpent,
    this.averageNoteRating,
    required this.notesCount,
    this.favoriteEpisodeNote,
    this.completedDate,
    required this.receiptCode,
  });

  factory AnimeJourneyReceiptModel.fromJson(Map<String, dynamic> json) {
    return AnimeJourneyReceiptModel(
      animeId: json['anime_id'] as int,
      animeTitle: json['anime_title'] as String? ?? 'Anime Journey',
      coverImage: resolveMediaUrl(json['cover_image']),
      userHandle: json['user_handle'] as String? ?? 'Otaku',
      episodesWatched: json['episodes_watched'] as int? ?? 0,
      totalEpisodes: json['total_episodes'] as int?,
      totalHoursSpent: (json['total_hours_spent'] as num?)?.toDouble() ?? 0.0,
      averageNoteRating: (json['average_note_rating'] as num?)?.toDouble(),
      notesCount: json['notes_count'] as int? ?? 0,
      favoriteEpisodeNote: json['favorite_episode_note'] != null
          ? EpisodeNoteModel.fromJson(json['favorite_episode_note'] as Map<String, dynamic>)
          : null,
      completedDate: json['completed_date'] as String?,
      receiptCode: json['receipt_code'] as String? ?? 'ANITRACK-RC-0000',
    );
  }
}
