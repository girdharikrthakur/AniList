import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/features/anime_detail/providers/episode_notes_provider.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/error_state.dart';
import 'package:anitrack/shared/widgets/loading_shimmer.dart';

class AnimeJourneyReceiptModal extends ConsumerWidget {
  final int animeId;

  const AnimeJourneyReceiptModal({
    super.key,
    required this.animeId,
  });

  static Future<void> show(BuildContext context, int animeId) {
    return showDialog(
      context: context,
      builder: (ctx) => AnimeJourneyReceiptModal(animeId: animeId),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final receiptAsync = ref.watch(animeJourneyReceiptProvider(animeId));
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    final paperColor = isDark ? const Color(0xFF1E2124) : const Color(0xFFF9F9FB);
    final inkColor = isDark ? const Color(0xFFE0E2E6) : const Color(0xFF22252A);

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: receiptAsync.when(
          loading: () => Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: paperColor,
              borderRadius: BorderRadius.circular(16),
            ),
            child: const ShimmerAdminListSkeleton(itemCount: 4),
          ),
          error: (e, _) => Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: paperColor,
              borderRadius: BorderRadius.circular(16),
            ),
            child: ErrorStateWidget.fromError(
              error: e,
              subject: 'journey receipt',
              compact: true,
              onRetry: () => ref.invalidate(animeJourneyReceiptProvider(animeId)),
            ),
          ),
          data: (receipt) => SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Receipt Container
                Container(
                  decoration: BoxDecoration(
                    color: paperColor,
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.25),
                        blurRadius: 20,
                        offset: const Offset(0, 10),
                      ),
                    ],
                    border: Border.all(
                      color: colorScheme.outlineVariant.withValues(alpha: 0.4),
                    ),
                  ),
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
                      _buildReceiptRow('USER:', receipt.userHandle, inkColor),
                      _buildReceiptRow('DATE:', receipt.completedDate ?? 'ONGOING', inkColor),
                      _buildReceiptRow('STATUS:', receipt.episodesWatched > 0 ? 'WATCHED' : 'UNWATCHED', inkColor),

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
                            borderRadius: BorderRadius.circular(6),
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
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    AniButton.primary(
                      label: 'Copy Summary',
                      icon: Symbols.content_copy,
                      onPressed: () {
                        final summary = '''
[RECEIPT] ${receipt.animeTitle} — Watch Receipt
User: @${receipt.userHandle}
Hours Invested: ${receipt.totalHoursSpent} hrs (${receipt.episodesWatched} eps)
Average Score: ${receipt.averageNoteRating != null ? "${receipt.averageNoteRating}/10" : "Unrated"}
Receipt Code: ${receipt.receiptCode}
Logged on AniTrack
''';
                        Clipboard.setData(ClipboardData(text: summary));
                        AniToast.success(context, 'Receipt copied to clipboard!');
                      },
                    ),
                    const SizedBox(width: 12),
                    AniButton.outline(
                      label: 'Close',
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              ],
            ),
          ),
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
          Text(
            label,
            style: TextStyle(
              fontFamily: 'monospace',
              fontSize: 11.5,
              color: color.withValues(alpha: 0.8),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontFamily: 'monospace',
              fontWeight: bold ? FontWeight.bold : FontWeight.normal,
              fontSize: 11.5,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  static Widget _buildBarcode(String code, Color color) {
    return SizedBox(
      height: 38,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: List.generate( code.length * 2 + 10, (i) {
          final width = (i % 3 == 0) ? 2.5 : ((i % 2 == 0) ? 1.5 : 3.0);
          final space = (i % 4 == 0) ? 3.0 : 1.5;
          return Container(
            margin: EdgeInsets.symmetric(horizontal: space / 2),
            width: width,
            color: color.withValues(alpha: 0.85),
          );
        }),
      ),
    );
  }
}
