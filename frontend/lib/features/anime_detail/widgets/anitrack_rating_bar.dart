import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/core/theme/app_colors.dart';
import 'package:anitrack/features/anime_detail/providers/anitrack_rating_provider.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/profile/providers/taste_dna_provider.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/glass_container.dart';

class AniTrackRatingBar extends ConsumerStatefulWidget {
  final int animeId;
  final String animeTitle;
  final bool isCompact;

  const AniTrackRatingBar({
    super.key,
    required this.animeId,
    required this.animeTitle,
    this.isCompact = false,
  });

  @override
  ConsumerState<AniTrackRatingBar> createState() => _AniTrackRatingBarState();
}

class _AniTrackRatingBarState extends ConsumerState<AniTrackRatingBar> {
  int? _hoveredScore;

  static const Map<int, String> _scoreLabels = {
    10: 'Masterpiece',
    9: 'Great',
    8: 'Very Good',
    7: 'Good',
    6: 'Fine',
    5: 'Average',
    4: 'Bad',
    3: 'Very Bad',
    2: 'Horrible',
    1: 'Appalling',
  };

  void _onStarTapped(int score) async {
    final authState = ref.read(authStateProvider);

    if (authState is! Authenticated) {
      _showSignInPrompt();
      return;
    }

    final success = await ref
        .read(anitrackRatingProvider(widget.animeId).notifier)
        .rateAnime(score);

    if (!mounted) return;
    if (success) {
      ref.read(tasteDnaRevisionProvider.notifier).state++;
      InAppNotification.success(
        context,
        'Rated $score/10 (${_scoreLabels[score]}) on AniTrack!',
      );
    } else {
      InAppNotification.error(context, 'Could not submit rating. Please try again.');
    }
  }

  void _showSignInPrompt() {
    AniDialog.show(
      context: context,
      icon: Symbols.lock,
      title: 'Sign in to Rate',
      maxWidth: 420,
      child: Text(
        'Join the AniTrack community to score "${widget.animeTitle}" (1–10), track your watchlist, and sync progress across devices.',
      ),
      actionsBuilder: (dialogCtx) => [
        AniButton.ghost(
          onPressed: () => AniDialog.pop(dialogCtx),
          label: 'Cancel',
        ),
        AniButton.primary(
          onPressed: () {
            AniDialog.pop(dialogCtx);
            context.push(AppRoutes.login);
          },
          icon: Symbols.login,
          label: 'Sign In / Register',
        ),
      ],
    );
  }

  Future<void> _confirmDeleteRating() async {
    final confirmed = await AniDialog.confirm(
      context: context,
      icon: Symbols.delete_outline,
      title: 'Remove Rating?',
      message:
          'Are you sure you want to delete your rating for "${widget.animeTitle}"?',
      confirmLabel: 'Remove',
      isDestructive: true,
    );
    if (!confirmed || !mounted) return;
    await ref
        .read(anitrackRatingProvider(widget.animeId).notifier)
        .removeRating();
    if (!mounted) return;
    ref.read(tasteDnaRevisionProvider.notifier).state++;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final ratingState = ref.watch(anitrackRatingProvider(widget.animeId));
    final rating = ratingState.rating;
    final hasUserRated = rating.hasUserRated;
    final effectiveScore = _hoveredScore ?? rating.userRating ?? 0;

    final amberTone = AppColors.adaptAccent(context, Colors.amber);
    final amberText = AppColors.adaptAccent(context, Colors.amber.shade700);

    return GlassContainer(
      padding: EdgeInsets.symmetric(
        horizontal: widget.isCompact ? 12 : 16,
        vertical: widget.isCompact ? 10 : 14,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Header Row: Community Score & User Given Rating
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              // AniTrack brand mark & community score
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: amberTone.withValues(alpha: 0.14),
                  borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(
                    context,
                    compact: true,
                  ),
                  border: Border.all(
                    color: amberTone.withValues(alpha: 0.35),
                    width: 1,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Symbols.leaderboard,
                      color: colorScheme.primary,
                      size: 14,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      rating.hasCommunityRatings
                          ? 'AniTrack ${rating.anitrackRating!.toStringAsFixed(1)}'
                          : 'AniTrack',
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: colorScheme.primary,
                      ),
                    ),
                    if (rating.hasCommunityRatings) ...[
                      const SizedBox(width: 3),
                      Text(
                        '(${rating.totalRatings})',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colorScheme.onSurfaceVariant.withValues(alpha: 0.8),
                        ),
                      ),
                    ],
                  ],
                ),
              ),

              // User's Rating Status Badge
              if (hasUserRated)
                Semantics(
                  button: true,
                  label: 'Remove your rating ${rating.userRating} out of 10',
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      onTap: _confirmDeleteRating,
                      child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: colorScheme.primaryContainer.withValues(alpha: 0.6),
                      borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                      border: Border.all(
                        color: colorScheme.primary.withValues(alpha: 0.4),
                        width: 1,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Symbols.verified,
                          color: colorScheme.primary,
                          size: 14,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'Your Rating: ${rating.userRating}/10',
                          style: theme.textTheme.labelMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: colorScheme.onPrimaryContainer,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Icon(
                          Symbols.close,
                          size: 13,
                          color: colorScheme.onPrimaryContainer.withValues(alpha: 0.6),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            )
              else
                Text(
                  'Rate this anime',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w500,
                  ),
                ),
            ],
          ),

          const SizedBox(height: 10),

          // 10 Interactive Numerical Rating Segments (Strictly no star shapes)
          LayoutBuilder(
            builder: (context, constraints) {
              return Row(
                children: List.generate(10, (index) {
                  final scoreNum = index + 1;
                  final isFilled = scoreNum <= effectiveScore;
                  final isHovered = _hoveredScore != null && scoreNum <= _hoveredScore!;

                  return Expanded(
                    child: Semantics(
                      button: true,
                      selected: isFilled,
                      label: 'Rate $scoreNum out of 10',
                      child: MouseRegion(
                        cursor: SystemMouseCursors.click,
                        onEnter: (_) => setState(() => _hoveredScore = scoreNum),
                        onExit: (_) => setState(() => _hoveredScore = null),
                        child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => _onStarTapped(scoreNum),
                        child: Container(
                          margin: const EdgeInsets.symmetric(horizontal: 1.5),
                          height: 28,
                          decoration: BoxDecoration(
                            color: isFilled
                                ? (isHovered
                                    ? colorScheme.primary
                                    : colorScheme.primary.withValues(alpha: 0.85))
                                : (isHovered
                                    ? colorScheme.surfaceContainerHigh
                                    : colorScheme.surfaceContainerLow),
                            borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                            border: Border.all(
                              color: isFilled
                                  ? colorScheme.primary
                                  : AppSurfaces.borderColor(context),
                              width: 1,
                            ),
                          ),
                          child: Center(
                            child: Text(
                              '$scoreNum',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: isFilled ? FontWeight.bold : FontWeight.w500,
                                color: isFilled
                                    ? colorScheme.onPrimary
                                    : colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  );
                }),
              );
            },
          ),

          // Feedback Label below stars (e.g. "Great (9/10)")
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Text(
                  effectiveScore > 0
                      ? '$effectiveScore/10 - ${_scoreLabels[effectiveScore] ?? ""}'
                      : (hasUserRated ? 'Tap a score to update your rating' : 'Tap a score to rate 1 to 10'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: effectiveScore > 0
                        ? amberText
                        : colorScheme.onSurfaceVariant.withValues(alpha: 0.78),
                    fontWeight: effectiveScore > 0 ? FontWeight.bold : FontWeight.normal,
                  ),
                ),
              ),
              if (ratingState.isLoading)
                const Padding(
                  padding: EdgeInsets.only(left: 6),
                  child: SizedBox(
                    width: 12,
                    height: 12,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
