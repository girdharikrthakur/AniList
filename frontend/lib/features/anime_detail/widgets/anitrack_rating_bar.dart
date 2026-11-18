import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/router/routes.dart';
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
      AniToast.success(
        context,
        'Rated $score/10 (${_scoreLabels[score]}) on AniTrack!',
      );
    } else {
      AniToast.error(context, 'Could not submit rating. Please try again.');
    }
  }

  void _showSignInPrompt() {
    AniDialog.show(
      context: context,
      icon: Symbols.lock,
      title: 'Sign in to Rate',
      maxWidth: 420,
      child: Text(
        'Join the AniTrack community to give your 10-star rating for "${widget.animeTitle}", track your watchlist, and sync progress across devices.',
      ),
      actions: [
        AniButton.ghost(
          onPressed: () => Navigator.of(context).pop(),
          label: 'Cancel',
        ),
        AniButton.primary(
          onPressed: () {
            Navigator.of(context).pop();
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

    return GlassContainer(
      padding: EdgeInsets.symmetric(
        horizontal: widget.isCompact ? 12 : 16,
        vertical: widget.isCompact ? 10 : 14,
      ),
      borderRadius: BorderRadius.circular(14),
      tintColor: colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Header Row: Community Score & User Given Rating
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              // AniTrack brand mark & community score
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.amber.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: Colors.amber.withValues(alpha: 0.35),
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

              const SizedBox(width: 8),

              // User's Rating Status Badge
              if (hasUserRated)
                GestureDetector(
                  onTap: _confirmDeleteRating,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: colorScheme.primaryContainer.withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(8),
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
                                    ? colorScheme.surfaceContainerHighest
                                    : colorScheme.surfaceContainerHighest.withValues(alpha: 0.4)),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: isFilled
                                  ? colorScheme.primary
                                  : colorScheme.outline.withValues(alpha: 0.2),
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
                  );
                }),
              );
            },
          ),

          // Feedback Label below stars (e.g. "Great (9/10)")
          const SizedBox(height: 6),
          Row(
            children: [
              Text(
                effectiveScore > 0
                    ? '$effectiveScore/10 - ${_scoreLabels[effectiveScore] ?? ""}'
                    : (hasUserRated ? 'Tap star to update your rating' : 'Tap a star to rate 1 to 10'),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: effectiveScore > 0
                      ? Colors.amber.shade700
                      : colorScheme.onSurfaceVariant.withValues(alpha: 0.7),
                  fontWeight: effectiveScore > 0 ? FontWeight.bold : FontWeight.normal,
                ),
              ),
              const Spacer(),
              if (ratingState.isLoading)
                const SizedBox(
                  width: 12,
                  height: 12,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
