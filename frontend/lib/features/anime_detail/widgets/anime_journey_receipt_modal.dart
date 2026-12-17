import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/theme/app_transitions.dart';
import 'package:anitrack/features/anime_detail/providers/episode_notes_provider.dart';
import 'package:anitrack/features/watchlist/providers/watchlist_provider.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/error_state.dart';
import 'package:anitrack/shared/widgets/glass_container.dart';
import 'package:anitrack/shared/widgets/loading_shimmer.dart';

class AnimeJourneyReceiptModal extends ConsumerWidget {
  final int animeId;

  const AnimeJourneyReceiptModal({
    super.key,
    required this.animeId,
  });

  static Future<void> show(BuildContext context, int animeId) {
    return showAniDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.55),
      blurSigma: 14.0,
      builder: (ctx) => AnimeJourneyReceiptModal(animeId: animeId),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final receiptAsync = ref.watch(animeJourneyReceiptProvider(animeId));
    final watchlistState = ref.watch(watchlistProvider);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final inkColor = colorScheme.onSurface;

    String? watchlistStatus;
    if (watchlistState is WatchlistLoaded) {
      for (final item in watchlistState.data.items) {
        if (item.animeId == animeId || item.anime.id == animeId) {
          watchlistStatus = item.status;
          break;
        }
      }
    }

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: receiptAsync.when(
          loading: () => GlassContainer(
            borderRadius: AniSurfaceStyle.dialogBorderRadiusOf(context),
            tier: GlassSurfaceTier.overlay,
            padding: const EdgeInsets.all(24),
            child: const ShimmerAdminListSkeleton(itemCount: 4),
          ),
          error: (e, _) => GlassContainer(
            borderRadius: AniSurfaceStyle.dialogBorderRadiusOf(context),
            tier: GlassSurfaceTier.overlay,
            padding: const EdgeInsets.all(24),
            child: ErrorStateWidget.fromError(
              error: e,
              subject: 'journey receipt',
              compact: true,
              onRetry: () => ref.invalidate(animeJourneyReceiptProvider(animeId)),
              secondaryLabel: 'Close',
              onSecondaryAction: () => Navigator.of(context, rootNavigator: true).pop(),
            ),
          ),
          data: (receipt) {
            final statusText = watchlistStatus ??
                (receipt.totalEpisodes != null &&
                        receipt.totalEpisodes! > 0 &&
                        receipt.episodesWatched >= receipt.totalEpisodes!
                    ? 'COMPLETED'
                    : (receipt.episodesWatched > 0 ? 'WATCHING' : 'UNWATCHED'));
            return SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Receipt Container
                  GlassContainer(
                    borderRadius: AniSurfaceStyle.dialogBorderRadiusOf(context),
                    tier: GlassSurfaceTier.overlay,
                    shadows: AppShadows.elevation2(context),
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Thermal Receipt Header
                        Center(
                          child: Column(
                            children: [
                              Icon(Symbols.receipt_long, size: 36, color: inkColor),
                              const SizedBox(height: 6),
                              Text(
                                'ANITRACK JOURNEY RECEIPT',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontFamily: 'monospace',
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13,
                                  letterSpacing: 1.5,
                                  color: inkColor,
                                ),
                              ),
                              Text(
                                '*** OFFICIAL WATCH RECORD ***',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 10,
                                  color: inkColor.withValues(alpha: 0.7),
                                  letterSpacing: 1.2,
                                ),
                              ),
                              const SizedBox(height: 12),
                              _buildDashedLine(inkColor),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),

                        // Anime Title
                        Text(
                          receipt.animeTitle.toUpperCase(),
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                            color: inkColor,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 8),

                        // Meta Table
                        _buildReceiptRow('USER:', '@${receipt.userHandle}', inkColor),
                        _buildReceiptRow('DATE:', receipt.completedDate ?? 'ONGOING', inkColor),
                        _buildReceiptRow('STATUS:', statusText.replaceAll('_', ' '), inkColor),

                        const SizedBox(height: 12),
                        _buildDashedLine(inkColor),
                        const SizedBox(height: 12),

                        // Stat rows
                        _buildReceiptRow(
                          'EPISODES LOGGED',
                          '${receipt.episodesWatched} / ${receipt.totalEpisodes ?? "?"}',
                          inkColor,
                          bold: true,
                        ),
                        _buildReceiptRow(
                          'HOURS INVESTED',
                          '${receipt.totalHoursSpent} HRS',
                          inkColor,
                          bold: true,
                        ),
                        _buildReceiptRow(
                          'EPISODE NOTES',
                          '${receipt.notesCount} ENTRIES',
                          inkColor,
                        ),
                        if (receipt.averageNoteRating != null)
                          _buildReceiptRow(
                            'AVERAGE REACTION',
                            '${receipt.averageNoteRating!.toStringAsFixed(1)} / 10',
                            inkColor,
                            bold: true,
                          ),

                        if (receipt.favoriteEpisodeNote != null) ...[
                          const SizedBox(height: 12),
                          _buildDashedLine(inkColor),
                          const SizedBox(height: 10),
                          Text(
                            'HIGHLIGHT REACTION:',
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: inkColor.withValues(alpha: 0.8),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: isDark ? Colors.black26 : Colors.black.withValues(alpha: 0.04),
                              borderRadius: AniSurfaceStyle.panelBorderRadiusOf(context),
                            ),
                            child: Text(
                              '"${receipt.favoriteEpisodeNote!.noteText}"',
                              style: TextStyle(
                                fontFamily: 'monospace',
                                fontStyle: FontStyle.italic,
                                fontSize: 11,
                                color: inkColor,
                              ),
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],

                        const SizedBox(height: 16),
                        _buildDashedLine(inkColor),
                        const SizedBox(height: 14),

                        // Barcode graphic
                        _buildBarcode(receipt.receiptCode, inkColor),
                        const SizedBox(height: 8),

                        Center(
                          child: Text(
                            receipt.receiptCode,
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 11,
                              letterSpacing: 2.0,
                              color: inkColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Share & Close Buttons
                  Wrap(
                    spacing: 12,
                    runSpacing: 8,
                    alignment: WrapAlignment.center,
                    children: [
                      AniButton.primary(
                        label: 'Copy Summary',
                        icon: Symbols.content_copy,
                        onPressed: () {
                          HapticFeedback.lightImpact();
                          final avgFormatted = receipt.averageNoteRating != null
                              ? '${receipt.averageNoteRating!.toStringAsFixed(1)}/10'
                              : 'Unrated';
                          final summary = '''
[RECEIPT] ${receipt.animeTitle} — Watch Receipt
User: @${receipt.userHandle}
Status: ${statusText.replaceAll('_', ' ')}
Hours Invested: ${receipt.totalHoursSpent} hrs (${receipt.episodesWatched} eps)
Average Score: $avgFormatted
Receipt Code: ${receipt.receiptCode}
Logged on AniTrack
''';
                          Clipboard.setData(ClipboardData(text: summary));
                          InAppNotification.success(context, 'Receipt copied to clipboard!');
                        },
                      ),
                      AniButton.outline(
                        label: 'Close',
                        onPressed: () => Navigator.of(context, rootNavigator: true).pop(),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  static Widget _buildDashedLine(Color color) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final boxWidth = constraints.constrainWidth();
        const dashWidth = 4.0;
        const dashSpace = 3.0;
        final dashCount = (boxWidth / (dashWidth + dashSpace)).floor();
        return Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: List.generate(dashCount, (_) {
            return SizedBox(
              width: dashWidth,
              height: 1,
              child: DecoratedBox(
                decoration: BoxDecoration(color: color.withValues(alpha: 0.3)),
              ),
            );
          }),
        );
      },
    );
  }

  static Widget _buildReceiptRow(String label, String value, Color color, {bool bold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 11.5,
                color: color.withValues(alpha: 0.8),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.end,
              style: TextStyle(
                fontFamily: 'monospace',
                fontWeight: bold ? FontWeight.bold : FontWeight.normal,
                fontSize: 11.5,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }

  static Widget _buildBarcode(String code, Color color) {
    return SizedBox(
      height: 38,
      child: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: List.generate(code.length * 2 + 10, (i) {
              final width = (i % 3 == 0) ? 2.5 : ((i % 2 == 0) ? 1.5 : 3.0);
              final space = (i % 4 == 0) ? 3.0 : 1.5;
              return Container(
                margin: EdgeInsets.symmetric(horizontal: space / 2),
                width: width,
                height: 38,
                color: color.withValues(alpha: 0.85),
              );
            }),
          ),
        ),
      ),
    );
  }
}
