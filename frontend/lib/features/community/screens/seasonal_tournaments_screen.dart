import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_breakpoints.dart';
import 'package:anitrack/core/l10n/app_locale.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/core/theme/app_colors.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/community/models/tournament_model.dart';
import 'package:anitrack/features/community/providers/tournament_provider.dart';
import 'package:anitrack/features/community/widgets/community_activity_strip.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/ani_network_image.dart';
import 'package:anitrack/shared/widgets/empty_state.dart';
import 'package:anitrack/shared/widgets/error_state.dart';
import 'package:anitrack/shared/widgets/glass_container.dart';
import 'package:anitrack/shared/widgets/loading_shimmer.dart';

class SeasonalTournamentsScreen extends ConsumerStatefulWidget {
  const SeasonalTournamentsScreen({super.key});

  @override
  ConsumerState<SeasonalTournamentsScreen> createState() => _SeasonalTournamentsScreenState();
}

class _SeasonalTournamentsScreenState extends ConsumerState<SeasonalTournamentsScreen> {
  String _selectedRound = 'all';
  String? _selectedTournamentId;
  final Set<String> _votingMatchups = <String>{};

  @override
  Widget build(BuildContext context) {
    final allTournamentsAsync = ref.watch(communityTournamentsProvider);
    final tournamentAsync = _selectedTournamentId == null
        ? ref.watch(seasonalTournamentProvider)
        : ref.watch(seasonalTournamentByIdProvider(_selectedTournamentId));
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: Text(context.l10n.communityTournamentsTitle),
        actions: [
          IconButton(
            tooltip: 'Refresh Bracket',
            icon: const Icon(Symbols.refresh),
            onPressed: () {
              ref.invalidate(communityTournamentsProvider);
              ref.invalidate(seasonalTournamentProvider);
              ref.invalidate(seasonalTournamentByIdProvider);
            },
          ),
        ],
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: AniSurfaceStyle.maxContentWidthOf(context),
          ),
          child: tournamentAsync.when(
            loading: () => const Padding(
              padding: EdgeInsets.all(20),
              child: ShimmerAdminListSkeleton(itemCount: 4),
            ),
            error: (e, _) => ErrorStateWidget.fromError(
              error: e,
              subject: 'seasonal tournament',
              onRetry: () {
                ref.invalidate(communityTournamentsProvider);
                ref.invalidate(seasonalTournamentProvider);
                ref.invalidate(seasonalTournamentByIdProvider);
              },
            ),
            data: (tournament) {
              if (tournament.status == 'empty' || tournament.matchups.isEmpty) {
                return EmptyStateWidget(
                  icon: Symbols.emoji_events,
                  title: 'No Tournaments Yet',
                  message:
                      'Check back soon for the next admin-hosted anime bracket tournament.',
                  action: AniButton.tonal(
                    icon: Symbols.refresh,
                    label: 'Refresh',
                    onPressed: () {
                      ref.invalidate(communityTournamentsProvider);
                      ref.invalidate(seasonalTournamentProvider);
                    },
                  ),
                );
              }

              final isCompleted = tournament.status != 'active';
              final allTournaments =
                  allTournamentsAsync.valueOrNull ?? const <SeasonalTournamentModel>[];

              final hasQuarterfinals =
                  tournament.matchups.any((m) => m.roundName.toLowerCase().contains('quarter'));
              final hasSemifinals =
                  tournament.matchups.any((m) => m.roundName.toLowerCase().contains('semi'));
              final matchups = tournament.matchups.where((m) {
                if (_selectedRound == 'all') return true;
                return m.roundName.toLowerCase().contains(_selectedRound);
              }).toList();

              return SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const CommunityActivityStrip(activeId: 'tournaments'),
                    if (allTournaments.length > 1) ...[
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: allTournaments.map((t) {
                            final selected = t.id == tournament.id;
                            return Padding(
                              padding: const EdgeInsets.only(right: 8, bottom: 12),
                              child: AniFilterChip(
                                label: '${t.title} (${t.status.toUpperCase()})',
                                isSelected: selected,
                                onTap: () => setState(() {
                                  _selectedTournamentId = t.id;
                                  _selectedRound = 'all';
                                }),
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                    ],
                    GlassContainer(
                      width: double.infinity,
                      gradient: AppSurfaces.cardGradient(context, accentColor: colorScheme.primary),
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 10,
                            runSpacing: 8,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: tournament.status == 'draft'
                                      ? colorScheme.surfaceContainerHighest
                                      : (isCompleted ? Colors.amber : colorScheme.primary),
                                  borderRadius: AniSurfaceStyle.chipBorderRadiusOf(context),
                                ),
                                child: Text(
                                  '${tournament.season} ${tournament.year} · ${tournament.status == 'active' ? 'LIVE' : tournament.status.toUpperCase()}',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: tournament.status == 'draft'
                                        ? colorScheme.onSurface
                                        : (isCompleted ? Colors.black : colorScheme.onPrimary),
                                    letterSpacing: 0.8,
                                  ),
                                ),
                              ),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Symbols.how_to_vote, color: colorScheme.primary, size: 18),
                                  const SizedBox(width: 5),
                                  Text(
                                    '${tournament.totalVotes} Votes Cast',
                                    style: theme.textTheme.labelMedium?.copyWith(
                                      fontWeight: FontWeight.bold,
                                      color: colorScheme.primary,
                                    ),
                                  ),
                                ],
                              ),
                              if (tournament.hostHandle != null)
                                Text(
                                  'Hosted by @${tournament.hostHandle}',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: colorScheme.onSurfaceVariant,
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
                            'Vote in single-elimination faceoffs to crown this bracket\'s champion.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Round Filter Chips (shown only when bracket has multiple rounds)
                    if (tournament.matchups.length > 1) ...[
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          AniFilterChip(
                            label: 'All Rounds',
                            isSelected: _selectedRound == 'all',
                            onTap: () => setState(() => _selectedRound = 'all'),
                          ),
                          if (hasQuarterfinals)
                            AniFilterChip(
                              label: 'Quarterfinals',
                              isSelected: _selectedRound == 'quarter',
                              onTap: () => setState(() => _selectedRound = 'quarter'),
                            ),
                          if (hasSemifinals)
                            AniFilterChip(
                              label: 'Semifinals',
                              isSelected: _selectedRound == 'semi',
                              onTap: () => setState(() => _selectedRound = 'semi'),
                            ),
                          AniFilterChip(
                            label: 'Championship Final',
                            isSelected: _selectedRound == 'champion',
                            onTap: () => setState(() => _selectedRound = 'champion'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                    ],

                    // Matchups List
                    if (matchups.isEmpty)
                      EmptyStateWidget(
                        icon: Symbols.emoji_events,
                        title: 'No Matchups in This Round',
                        message: 'Select All Rounds to view active tournament matchups.',
                        action: AniButton.tonal(
                          label: 'All Rounds',
                          onPressed: () => setState(() => _selectedRound = 'all'),
                        ),
                      )
                    else
                      _buildMatchupsGrid(
                        context,
                        matchups,
                        tournamentId: tournament.id,
                        votingClosed: isCompleted,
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

  Widget _buildMatchupsGrid(
    BuildContext context,
    List<TournamentMatchupModel> matchups, {
    required String tournamentId,
    required bool votingClosed,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final useTwoColumns = constraints.maxWidth >= AppBreakpoints.tablet && matchups.length > 1;
        if (!useTwoColumns) {
          return Column(
            children: [
              for (int i = 0; i < matchups.length; i++) ...[
                if (i > 0) const SizedBox(height: 16),
                _buildMatchupCard(
                  context,
                  matchups[i],
                  tournamentId: tournamentId,
                  votingClosed: votingClosed,
                ),
              ],
            ],
          );
        }

        final rows = <Widget>[];
        for (int i = 0; i < matchups.length; i += 2) {
          if (i > 0) rows.add(const SizedBox(height: 16));
          if (i + 1 < matchups.length) {
            rows.add(
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: _buildMatchupCard(
                        context,
                        matchups[i],
                        tournamentId: tournamentId,
                        votingClosed: votingClosed,
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: _buildMatchupCard(
                        context,
                        matchups[i + 1],
                        tournamentId: tournamentId,
                        votingClosed: votingClosed,
                      ),
                    ),
                  ],
                ),
              ),
            );
          } else {
            rows.add(
              _buildMatchupCard(
                context,
                matchups[i],
                tournamentId: tournamentId,
                votingClosed: votingClosed,
              ),
            );
          }
        }
        return Column(children: rows);
      },
    );
  }

  Widget _buildMatchupCard(
    BuildContext context,
    TournamentMatchupModel matchup, {
    required String tournamentId,
    required bool votingClosed,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final c1 = matchup.competitor1;
    final c2 = matchup.competitor2;
    final total = c1.votes + c2.votes;
    final pct1 = total > 0 ? (c1.votes / total) : 0.5;
    final pct2 = total > 0 ? (c2.votes / total) : 0.5;

    final userVoted1 = matchup.userVotedId == c1.animeId;
    final userVoted2 = matchup.userVotedId == c2.animeId;
    final isChamp = matchup.id == 'championship';

    final c1Leading = total > 0 && c1.votes > c2.votes;
    final c2Leading = total > 0 && c2.votes > c1.votes;

    return GlassContainer(
      gradient: isChamp
          ? AppSurfaces.cardGradient(context, accentColor: Colors.amber)
          : AppSurfaces.cardGradient(context),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Round Header Badge
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: isChamp
                          ? Colors.amber.withValues(alpha: 0.16)
                          : colorScheme.primary.withValues(alpha: 0.12),
                      borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                    ),
                    child: Text(
                      matchup.roundName.toUpperCase(),
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.6,
                        color: isChamp
                            ? AppColors.adaptAccent(context, Colors.amber.shade700)
                            : colorScheme.primary,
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
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: _buildCompetitorSide(
                        context: context,
                        tournamentId: tournamentId,
                        matchupId: matchup.id,
                        competitor: c1,
                        percentage: pct1,
                        hasVoted: userVoted1,
                        isLeading: c1Leading,
                        votingClosed: votingClosed,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: Align(
                        alignment: Alignment.topCenter,
                        child: SizedBox(
                          height: 156,
                          child: Center(
                            child: Container(
                              padding: const EdgeInsets.all(9),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: AppSurfaces.panelGradient(context),
                                boxShadow: AppShadows.elevation1(context),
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
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: _buildCompetitorSide(
                        context: context,
                        tournamentId: tournamentId,
                        matchupId: matchup.id,
                        competitor: c2,
                        percentage: pct2,
                        hasVoted: userVoted2,
                        isLeading: c2Leading,
                        votingClosed: votingClosed,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],
          ),

          // Visual Progress Bar
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: SizedBox(
              height: 8,
              child: Row(
                children: [
                  Expanded(
                    flex: (pct1 * 100).round().clamp(1, 99),
                    child: Container(color: colorScheme.primary),
                  ),
                  Expanded(
                    flex: (pct2 * 100).round().clamp(1, 99),
                    child: Container(color: colorScheme.tertiary),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCompetitorSide({
    required BuildContext context,
    required String tournamentId,
    required String matchupId,
    required TournamentCompetitorModel competitor,
    required double percentage,
    required bool hasVoted,
    required bool isLeading,
    required bool votingClosed,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final cover = competitor.coverImage;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Stack(
              children: [
                ClipRRect(
                  borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(context),
                  child: Container(
                    height: 156,
                    width: double.infinity,
                    color: colorScheme.surfaceContainerHigh,
                    child: (cover != null && cover.isNotEmpty)
                        ? Stack(
                            fit: StackFit.expand,
                            children: [
                              RepaintBoundary(
                                child: ImageFiltered(
                                  imageFilter: AppSurfaces.cachedBlurFilter(8.0),
                                  child: AniNetworkImage(
                                    imageUrl: cover,
                                    memCacheWidth: 120,
                                    fit: BoxFit.cover,
                                    showRetryOnError: false,
                                    errorWidget: const SizedBox.shrink(),
                                  ),
                                ),
                              ),
                              DecoratedBox(
                                decoration: BoxDecoration(
                                  color: colorScheme.surfaceContainerHigh
                                      .withValues(alpha: 0.65),
                                ),
                              ),
                              Center(
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 8),
                                  child: AspectRatio(
                                    aspectRatio: 2 / 3,
                                    child: ClipRRect(
                                      borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(context, compact: true),
                                      child: AniNetworkImage(
                                        imageUrl: cover,
                                        memCacheWidth: 240,
                                        fit: BoxFit.cover,
                                        alignment: const Alignment(0, -0.25),
                                        showRetryOnError: false,
                                        errorWidget: Container(
                                          color: colorScheme.surfaceContainerHighest,
                                          child: const Icon(Symbols.movie),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          )
                        : const Center(child: Icon(Symbols.movie, size: 32)),
                  ),
                ),
                if (isLeading)
                  Positioned(
                    top: 6,
                    left: 6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: Colors.amber,
                        borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                      ),
                      child: const Text(
                        'LEADER',
                        style: TextStyle(fontSize: 8.5, fontWeight: FontWeight.w900, color: Colors.black),
                      ),
                    ),
                  ),
                if (hasVoted)
                  Positioned(
                    top: 6,
                    right: 6,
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
            const SizedBox(height: 8),
            Text(
              competitor.title,
              maxLines: 2,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
          ],
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${(percentage * 100).toStringAsFixed(1)}% (${competitor.votes})',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: hasVoted ? colorScheme.primary : colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 6),
            AniButton.tonal(
              size: AniButtonSize.small,
              isFullWidth: true,
              label: votingClosed ? (isLeading ? 'Winner' : 'Closed') : (hasVoted ? 'Voted' : 'Vote'),
              icon: hasVoted ? Symbols.check : (votingClosed ? Symbols.lock : Symbols.thumb_up),
              isLoading: _votingMatchups.contains(matchupId),
              onPressed: (votingClosed || _votingMatchups.contains(matchupId))
                  ? null
                  : () async {
                      if (ref.read(currentUserProvider) == null) {
                        InAppNotification.info(context, 'Please sign in to vote in tournaments.');
                        context.push(AppRoutes.login);
                        return;
                      }
                      setState(() => _votingMatchups.add(matchupId));
                      final ok = await ref.read(tournamentActionsProvider.notifier).castVote(
                            matchupId: matchupId,
                            animeId: competitor.animeId,
                            tournamentId: tournamentId,
                          );
                      if (!context.mounted) return;
                      setState(() => _votingMatchups.remove(matchupId));
                      if (ok) {
                        InAppNotification.success(context, 'Vote recorded for ${competitor.title}!');
                      } else {
                        InAppNotification.error(context, 'Could not submit vote. Please try again.');
                      }
                    },
            ),
          ],
        ),
      ],
    );
  }
}
