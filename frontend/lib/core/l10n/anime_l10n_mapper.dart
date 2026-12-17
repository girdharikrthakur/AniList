import 'package:anitrack/l10n/generated/app_localizations.dart';

/// Translates canonical anime API/DB enum values and genre names without altering wire keys.
class AnimeL10nMapper {
  AnimeL10nMapper._();

  static String airingStatus(AppLocalizations l10n, String? rawStatus) {
    if (rawStatus == null || rawStatus.trim().isEmpty) return '';
    return switch (rawStatus.trim().toUpperCase()) {
      'RELEASING' || 'AIRING' => l10n.statusReleasing,
      'FINISHED' => l10n.statusFinished,
      'NOT_YET_RELEASED' || 'UPCOMING' => l10n.statusNotYetReleased,
      'CANCELLED' => l10n.statusCancelled,
      'HIATUS' => l10n.statusHiatus,
      _ => rawStatus,
    };
  }

  static String format(AppLocalizations l10n, String? rawFormat) {
    if (rawFormat == null || rawFormat.trim().isEmpty) return '';
    return switch (rawFormat.trim().toUpperCase()) {
      'TV' => l10n.formatTv,
      'TV_SHORT' => l10n.formatTvShort,
      'MOVIE' => l10n.formatMovie,
      'SPECIAL' => l10n.formatSpecial,
      'OVA' => l10n.formatOva,
      'ONA' => l10n.formatOna,
      'MUSIC' => l10n.formatMusic,
      _ => rawFormat,
    };
  }

  static String season(AppLocalizations l10n, String? rawSeason) {
    if (rawSeason == null || rawSeason.trim().isEmpty) return '';
    return switch (rawSeason.trim().toUpperCase()) {
      'SPRING' => l10n.seasonSpring,
      'SUMMER' => l10n.seasonSummer,
      'FALL' || 'AUTUMN' => l10n.seasonFall,
      'WINTER' => l10n.seasonWinter,
      _ => rawSeason,
    };
  }

  static String watchlistStatus(AppLocalizations l10n, String? rawStatus) {
    if (rawStatus == null || rawStatus.trim().isEmpty) return '';
    return switch (rawStatus.trim().toLowerCase().replaceAll(' ', '_')) {
      'watching' || 'current' => l10n.watchlistWatching,
      'completed' => l10n.watchlistCompleted,
      'plan_to_watch' || 'planning' => l10n.watchlistPlanToWatch,
      'paused' || 'on_hold' => l10n.watchlistPaused,
      'dropped' => l10n.watchlistDropped,
      'rewatching' => 'Rewatching',
      _ => rawStatus,
    };
  }

  static String genre(AppLocalizations l10n, String rawGenre) {
    final normalized = rawGenre.trim().toLowerCase();
    return switch (normalized) {
      'action' => l10n.genreAction,
      'adventure' => l10n.genreAdventure,
      'comedy' => l10n.genreComedy,
      'drama' => l10n.genreDrama,
      'ecchi' => l10n.genreEcchi,
      'fantasy' => l10n.genreFantasy,
      'horror' => l10n.genreHorror,
      'mahou shoujo' || 'magical girls' => l10n.genreMahouShoujo,
      'mecha' => l10n.genreMecha,
      'music' => l10n.genreMusic,
      'mystery' => l10n.genreMystery,
      'psychological' => l10n.genrePsychological,
      'romance' => l10n.genreRomance,
      'sci-fi' || 'sci fi' => l10n.genreSciFi,
      'slice of life' => l10n.genreSliceOfLife,
      'sports' => l10n.genreSports,
      'supernatural' => l10n.genreSupernatural,
      'thriller' => l10n.genreThriller,
      _ => rawGenre,
    };
  }
}
