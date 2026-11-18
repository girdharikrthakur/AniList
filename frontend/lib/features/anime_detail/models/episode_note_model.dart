class EpisodeNoteModel {
  final int id;
  final int userId;
  final int animeId;
  final int episodeNumber;
  final String noteText;
  final double? rating;
  final bool isSpoiler;
  final DateTime createdAt;
  final DateTime updatedAt;

  const EpisodeNoteModel({
    required this.id,
    required this.userId,
    required this.animeId,
    required this.episodeNumber,
    required this.noteText,
    this.rating,
    this.isSpoiler = false,
    required this.createdAt,
    required this.updatedAt,
  });

  factory EpisodeNoteModel.fromJson(Map<String, dynamic> json) {
    return EpisodeNoteModel(
      id: json['id'] as int,
      userId: json['user_id'] as int,
      animeId: json['anime_id'] as int,
      episodeNumber: json['episode_number'] as int,
      noteText: json['note_text'] as String? ?? '',
      rating: (json['rating'] as num?)?.toDouble(),
      isSpoiler: json['is_spoiler'] as bool? ?? false,
      createdAt: DateTime.tryParse(json['created_at']?.toString() ?? '') ?? DateTime.now(),
      updatedAt: DateTime.tryParse(json['updated_at']?.toString() ?? '') ?? DateTime.now(),
    );
  }
}
