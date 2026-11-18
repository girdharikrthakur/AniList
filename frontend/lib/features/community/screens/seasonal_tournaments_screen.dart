import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_breakpoints.dart';
import 'package:anitrack/features/community/models/tournament_model.dart';
import 'package:anitrack/features/community/providers/tournament_provider.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/error_state.dart';
import 'package:anitrack/shared/widgets/loading_shimmer.dart';

class SeasonalTournamentsScreen extends ConsumerStatefulWidget {
  const SeasonalTournamentsScreen({super.key});

  @override
  ConsumerState<SeasonalTournamentsScreen> createState() => _SeasonalTournamentsScreenState();
}

class _SeasonalTournamentsScreenState extends ConsumerState<SeasonalTournamentsScreen> {
  String _selectedRound = 'all';

  @override
  Widget build(BuildContext context) {
    final tournamentAsync = ref.watch(seasonalTournamentProvider);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Anime Bracket Tournaments'),
        actions: [
          IconButton(
            tooltip: 'Refresh Bracket',
            icon: const Icon(Symbols.refresh),
            onPressed: () => ref.invalidate(seasonalTournamentProvider),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: AppBreakpoints.maxContentWidth),
          child: tournamentAsync.when(
            loading: () => const Padding(
              padding: EdgeInsets.all(20),
              child: ShimmerAdminListSkeleton(itemCount: 4),
            ),
            error: (e, _) => ErrorStateWidget.fromError(
              error: e,
              subject: 'seasonal tournament',
              onRetry: () => ref.invalidate(seasonalTournamentProvider),
            ),
            data: (tournament) {
              final matchups = tournament.matchups.where((m) {
                if (_selectedRound == 'all') return true;
                return m.roundName.toLowerCase().contains(_selectedRound);
              }).toList();

              return SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Championship Header Banner
                    Container(
                      width: double.infinity,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            colorScheme.primary.withValues(alpha: 0.2),
                            colorScheme.tertiary.withValues(alpha: 0.15),
                          ],
                        ),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: colorScheme.primary.withValues(alpha: 0.35),
                          width: 1.2,
                        ),
                      ),
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: colorScheme.primary,
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  '${tournament.season} ${tournament.year} TOURNAMENT',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.white,
                                    letterSpacing: 0.8,
                                  ),
                                ),
                              ),
                              const Spacer(),
                              Icon(Symbols.how_to_vote, color: colorScheme.primary, size: 20),
                              const SizedBox(width: 6),
                              Text(
                                '${tournament.totalVotes} Votes Cast',
                                style: theme.textTheme.labelMedium?.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: colorScheme.primary,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Text(
                            tournament.title,
                            style: theme.textTheme.headlineSmall?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Vote in single-elimination faceoffs to crown this season\'s greatest anime masterpiece!',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Round Filter Chips
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        FilterChip(
                          label: const Text('All Rounds'),
                          selected: _selectedRound == 'all',
                          onSelected: (_) => setState(() => _selectedRound = 'all'),
                        ),
                        FilterChip(
                          avatar: const Icon(Symbols.grid_view, size: 16),
                          label: const Text('Quarterfinals'),
                          selected: _selectedRound == 'quarter',
                          onSelected: (_) => setState(() => _selectedRound = 'quarter'),
                        ),
                        FilterChip(
                          avatar: const Icon(Symbols.filter_2, size: 16),
                          label: const Text('Semifinals'),
                          selected: _selectedRound == 'semi',
                          onSelected: (_) => setState(() => _selectedRound = 'semi'),
                        ),
                        FilterChip(
                          avatar: const Icon(Symbols.emoji_events, size: 16),
                          label: const Text('Championship Final'),
                          selected: _selectedRound == 'champion',
                          onSelected: (_) => setState(() => _selectedRound = 'champion'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // Matchups List
                    ListView.separated(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: matchups.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 16),
                      itemBuilder: (context, index) {
                        final m = matchups[index];
                        return _buildMatchupCard(context, m);
                      },
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildMatchupCard(BuildContext context, TournamentMatchupModel matchup) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final c1 = matchup.competitor1;
    final c2 = matchup.competitor2;
    final total = c1.votes + c2.votes;
    final pct1 = total > 0 ? (c1.votes / total) : 0.5;
    final pct2 = total > 0 ? (c2.votes / total) : 0.5;

    final userVoted1 = matchup.userVotedId == c1.animeId;
    final userVoted2 = matchup.userVotedId == c2.animeId;

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: matchup.id == 'championship'
              ? Colors.amber.withValues(alpha: 0.6)
              : colorScheme.outlineVariant.withValues(alpha: 0.4),
          width: matchup.id == 'championship' ? 1.5 : 1.0,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Round Header Badge
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: matchup.id == 'championship'
                        ? Colors.amber.withValues(alpha: 0.15)
                        : colorScheme.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: matchup.id == 'championship'
                          ? Colors.amber
                          : colorScheme.outlineVariant.withValues(alpha: 0.5),
                    ),
                  ),
                  child: Text(
                    matchup.roundName.toUpperCase(),
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.5,
                      color: matchup.id == 'championship' ? Colors.amber[800] : colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                const Spacer(),
                Text(
                  '$total votes',
                  style: theme.textTheme.labelSmall?.copyWith(color: colorScheme.onSurfaceVariant),
                ),
              ],
            ),
            const SizedBox(height: 14),

            // Competitors Faceoff Row
            Row(
              children: [
                // Competitor 1
                Expanded(
                  child: _buildCompetitorSide(
                    context: context,
                    matchupId: matchup.id,
                    competitor: c1,
                    percentage: pct1,
                    hasVoted: userVoted1,
                    isWinner: matchup.winnerAnimeId == c1.animeId,
                  ),
                ),

                // VS Badge
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Column(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: colorScheme.surfaceContainerHighest,
                          border: Border.all(color: colorScheme.outlineVariant.withValues(alpha: 0.4)),
                        ),
                        child: Text(
                          'VS',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w900,
                            color: colorScheme.primary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // Competitor 2
                Expanded(
                  child: _buildCompetitorSide(
                    context: context,
                    matchupId: matchup.id,
                    competitor: c2,
                    percentage: pct2,
                    hasVoted: userVoted2,
                    isWinner: matchup.winnerAnimeId == c2.animeId,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Visual Progress Bar
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: SizedBox(
                height: 8,
                child: Row(
                  children: [
                    Expanded(
                      flex: (pct1 * 100).toInt().clamp(1, 99),
                      child: Container(color: colorScheme.primary),
                    ),
                    Expanded(
                      flex: (pct2 * 100).toInt().clamp(1, 99),
                      child: Container(color: colorScheme.tertiary),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCompetitorSide({
    required BuildContext context,
    required String matchupId,
    required TournamentCompetitorModel competitor,
    required double percentage,
    required bool hasVoted,
    required bool isWinner,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Column(
      children: [
        Stack(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: SizedBox(
                height: 110,
                width: double.infinity,
                child: CachedNetworkImage(
                  imageUrl: competitor.coverImage ?? '',
                  fit: BoxFit.cover,
                  errorWidget: (_, _, _) => Container(
                    color: colorScheme.surfaceContainerHigh,
                    child: const Icon(Symbols.movie),
                  ),
                ),
              ),
            ),
            if (isWinner)
              Positioned(
                top: 4,
                left: 4,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.amber,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: const Text(
                    'LEADER',
                    style: TextStyle(fontSize: 8.5, fontWeight: FontWeight.w900, color: Colors.black),
                  ),
                ),
              ),
            if (hasVoted)
              Positioned(
                top: 4,
                right: 4,
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: const BoxDecoration(
                    color: Color(0xFF15803D),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Symbols.check, size: 12, color: Colors.white),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          competitor.title,
          maxLines: 2,
          textAlign: TextAlign.center,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 4),
        Text(
          '${(percentage * 100).toStringAsFixed(1)}% (${competitor.votes})',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: hasVoted ? colorScheme.primary : colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 6),
        AniButton.tonal(
          size: AniButtonSize.small,
          label: hasVoted ? 'Voted' : 'Vote',
          icon: hasVoted ? Symbols.check : Symbols.thumb_up,
          onPressed: () async {
            final ok = await ref.read(tournamentActionsProvider.notifier).castVote(
                  matchupId: matchupId,
                  animeId: competitor.animeId,
                );
            if (ok && context.mounted) {
              AniToast.success(context, 'Vote recorded for ${competitor.title}!');
            }
          },
        ),
      ],
    );
  }
}
