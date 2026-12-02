import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive/hive.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_constants.dart';
import 'package:anitrack/core/theme/app_colors.dart';
import 'package:anitrack/core/theme/app_transitions.dart';
import 'package:anitrack/core/utils/external_url_launcher.dart';
import 'package:anitrack/features/anime_detail/models/anime_detail_model.dart';
import 'package:anitrack/shared/design_system/in_app_notification.dart';
import 'package:anitrack/shared/widgets/glass_container.dart';

class FavoriteThemeTrack {
  final String animeTitle;
  final String type; // OP / ED
  final String songTitle;
  final String artist;

  const FavoriteThemeTrack({
    required this.animeTitle,
    required this.type,
    required this.songTitle,
    required this.artist,
  });

  String get uniqueKey => '$animeTitle|$type|$songTitle';

  Map<String, dynamic> toJson() => {
        'anime_title': animeTitle,
        'type': type,
        'song_title': songTitle,
        'artist': artist,
      };

  factory FavoriteThemeTrack.fromJson(Map<String, dynamic> json) {
    return FavoriteThemeTrack(
      animeTitle: json['anime_title'] as String? ?? 'Anime',
      type: json['type'] as String? ?? 'OP',
      songTitle: json['song_title'] as String? ?? 'Theme',
      artist: json['artist'] as String? ?? 'Unknown Artist',
    );
  }
}

class FavoriteThemesNotifier extends StateNotifier<List<FavoriteThemeTrack>> {
  FavoriteThemesNotifier() : super(_loadInitial());

  static const String _key = 'favorite_anime_themes';

  static List<FavoriteThemeTrack> _loadInitial() {
    try {
      if (Hive.isBoxOpen(AppConstants.settingsBoxName)) {
        final raw = Hive.box(AppConstants.settingsBoxName).get(_key) as String?;
        if (raw != null) {
          final decoded = jsonDecode(raw) as List<dynamic>;
          return decoded
              .map((e) => FavoriteThemeTrack.fromJson(e as Map<String, dynamic>))
              .toList();
        }
      }
    } catch (_) {}
    return [];
  }

  void _save(List<FavoriteThemeTrack> items) {
    try {
      if (Hive.isBoxOpen(AppConstants.settingsBoxName)) {
        Hive.box(AppConstants.settingsBoxName)
            .put(_key, jsonEncode(items.map((e) => e.toJson()).toList()));
      }
    } catch (_) {}
  }

  bool toggleFavorite(FavoriteThemeTrack track) {
    final exists = state.any((t) => t.uniqueKey == track.uniqueKey);
    if (exists) {
      state = state.where((t) => t.uniqueKey != track.uniqueKey).toList();
      _save(state);
      return false;
    } else {
      state = [track, ...state];
      _save(state);
      return true;
    }
  }
}

final favoriteThemesProvider =
    StateNotifierProvider<FavoriteThemesNotifier, List<FavoriteThemeTrack>>((ref) {
  return FavoriteThemesNotifier();
});

class _ParsedTheme {
  final String label;
  final String title;
  final String artist;
  final String? episodes;

  const _ParsedTheme({
    required this.label,
    required this.title,
    required this.artist,
    this.episodes,
  });
}

/// Interactive Opening & Ending Theme Song Vault with streaming launchers
/// and persistent favorite OST bookmarking.
class ThemeSongVaultCard extends ConsumerStatefulWidget {
  final String animeTitle;
  final ThemeSongsModel? themes;

  const ThemeSongVaultCard({
    super.key,
    required this.animeTitle,
    required this.themes,
  });

  @override
  ConsumerState<ThemeSongVaultCard> createState() => _ThemeSongVaultCardState();
}

class _ThemeSongVaultCardState extends ConsumerState<ThemeSongVaultCard> {
  bool _showEndings = false;

  _ParsedTheme _parseRawTheme(String raw, String prefix, int index) {
    var text = raw.trim();
    String? eps;

    // Extract optional trailing "(eps 1-19)"
    final epMatch = RegExp(r'\((eps?[^)]+)\)\s*$', caseSensitive: false).firstMatch(text);
    if (epMatch != null) {
      eps = epMatch.group(1);
      text = text.substring(0, epMatch.start).trim();
    }

    // Remove leading "1: " numbering if present
    text = text.replaceFirst(RegExp(r'^\d+:\s*'), '').trim();

    // Parse '"Title" by Artist'
    final quoteMatch = RegExp(r'^"([^"]+)"\s*(?:by\s+(.+))?$', caseSensitive: false).firstMatch(text);
    if (quoteMatch != null) {
      return _ParsedTheme(
        label: '$prefix ${index + 1}',
        title: quoteMatch.group(1)?.trim() ?? text,
        artist: quoteMatch.group(2)?.trim() ?? 'Various Artists',
        episodes: eps,
      );
    }

    final byParts = text.split(RegExp(r'\s+by\s+', caseSensitive: false));
    if (byParts.length >= 2) {
      return _ParsedTheme(
        label: '$prefix ${index + 1}',
        title: byParts.first.replaceAll('"', '').trim(),
        artist: byParts.sublist(1).join(' by ').trim(),
        episodes: eps,
      );
    }

    return _ParsedTheme(
      label: '$prefix ${index + 1}',
      title: text,
      artist: 'Original Soundtrack',
      episodes: eps,
    );
  }

  Future<void> _launchSearch(String platform, String title, String artist) async {
    final query = Uri.encodeComponent('$title $artist anime');
    final url = switch (platform) {
      'spotify' => 'https://open.spotify.com/search/$query',
      'apple' => 'https://music.apple.com/search?term=$query',
      _ => 'https://www.youtube.com/results?search_query=$query',
    };
    await safeLaunchExternalUrl(url, context: context);
  }

  @override
  Widget build(BuildContext context) {
    final themes = widget.themes;
    if (themes == null || (themes.openings.isEmpty && themes.endings.isEmpty)) {
      return const SizedBox.shrink();
    }

    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final favorites = ref.watch(favoriteThemesProvider);

    final effectiveEndings = themes.openings.isEmpty ? true : _showEndings;
    final activeRaw = effectiveEndings ? themes.endings : themes.openings;
    final prefix = effectiveEndings ? 'ED' : 'OP';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Header + OP/ED Toggle
        Row(
          children: [
            Icon(Symbols.music_note, size: 20, color: colorScheme.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Theme Song Vault',
                style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
              ),
            ),
            if (themes.openings.isNotEmpty && themes.endings.isNotEmpty)
              Container(
                padding: const EdgeInsets.all(2),
                decoration: AppSurfaces.panelDecoration(context, radius: 8),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _TabPill(
                      label: 'Openings (${themes.openings.length})',
                      selected: !effectiveEndings,
                      onTap: () => setState(() => _showEndings = false),
                    ),
                    _TabPill(
                      label: 'Endings (${themes.endings.length})',
                      selected: effectiveEndings,
                      onTap: () => setState(() => _showEndings = true),
                    ),
                  ],
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),

        AniContentSwitcher(
          duration: AppMotion.tabDuration,
          child: Column(
            key: ValueKey<bool>(effectiveEndings),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: List.generate(activeRaw.length, (idx) {
              final parsed = _parseRawTheme(activeRaw[idx], prefix, idx);
              final favTrack = FavoriteThemeTrack(
                animeTitle: widget.animeTitle,
                type: prefix,
                songTitle: parsed.title,
                artist: parsed.artist,
              );
              final isFav = favorites.any((f) => f.uniqueKey == favTrack.uniqueKey);

              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: GlassContainer(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  borderRadius: BorderRadius.circular(12),
                  enableBlur: false,
                  child: Row(
                    children: [
                      // OP/ED Vinyl Emblem
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              colorScheme.primary.withValues(alpha: 0.25),
                              colorScheme.tertiary.withValues(alpha: 0.15),
                            ],
                          ),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: colorScheme.primary.withValues(alpha: 0.35)),
                        ),
                        child: Center(
                          child: Text(
                            parsed.label,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              color: colorScheme.primary,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      // Song & Artist
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              parsed.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              [
                                parsed.artist,
                                if (parsed.episodes != null) parsed.episodes!,
                              ].join(' • '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 11, color: colorScheme.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      // Actions: YouTube, Spotify, Bookmark
                      Tooltip(
                        message: 'Listen on YouTube',
                        child: IconButton(
                          visualDensity: VisualDensity.compact,
                          constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                          padding: EdgeInsets.zero,
                          icon: Icon(Symbols.play_circle, size: 19, color: colorScheme.primary),
                          onPressed: () => _launchSearch('youtube', parsed.title, parsed.artist),
                        ),
                      ),
                      Tooltip(
                        message: 'Find on Spotify',
                        child: IconButton(
                          visualDensity: VisualDensity.compact,
                          constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                          padding: EdgeInsets.zero,
                          icon: Icon(Symbols.graphic_eq, size: 18, color: colorScheme.onSurfaceVariant),
                          onPressed: () => _launchSearch('spotify', parsed.title, parsed.artist),
                        ),
                      ),
                      Tooltip(
                        message: isFav ? 'Remove from OST Favorites' : 'Save to OST Favorites',
                        child: IconButton(
                          visualDensity: VisualDensity.compact,
                          constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                          padding: EdgeInsets.zero,
                          icon: Icon(
                            Symbols.favorite,
                            size: 18,
                            fill: isFav ? 1 : 0,
                            color: isFav
                                ? AppColors.adaptAccent(context, const Color(0xFFEC4899))
                                : colorScheme.onSurfaceVariant,
                          ),
                          onPressed: () {
                            final added = ref.read(favoriteThemesProvider.notifier).toggleFavorite(favTrack);
                            InAppNotification.success(
                              context,
                              added ? 'Saved "${parsed.title}" to OST Favorites' : 'Removed from OST Favorites',
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
          ),
        ),
      ],
    );
  }
}

class _TabPill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _TabPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(6),
      onTap: onTap,
      child: AnimatedContainer(
        duration: AppMotion.selectionDuration,
        curve: AppMotion.enterCurve,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: selected ? colorScheme.primary.withValues(alpha: 0.2) : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
        ),
        child: AnimatedDefaultTextStyle(
          duration: AppMotion.selectionDuration,
          curve: AppMotion.enterCurve,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
            color: selected ? colorScheme.primary : colorScheme.onSurfaceVariant,
          ),
          child: Text(label),
        ),
      ),
    );
  }
}
