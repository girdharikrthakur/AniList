import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_spacing.dart';
import 'package:anitrack/core/providers/feature_flags_provider.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/community/models/community_models.dart';
import 'package:anitrack/features/community/providers/community_provider.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/glass_container.dart';

class PollBlockWidget extends ConsumerStatefulWidget {
  final PollModel poll;
  final Color accentColor;
  final ValueChanged<PollModel>? onVoted;

  const PollBlockWidget({
    super.key,
    required this.poll,
    required this.accentColor,
    this.onVoted,
  });

  @override
  ConsumerState<PollBlockWidget> createState() => _PollBlockWidgetState();
}

class _PollBlockWidgetState extends ConsumerState<PollBlockWidget> {
  late PollModel _poll;
  final Set<int> _pendingMultiIds = <int>{};
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _poll = widget.poll;
    _pendingMultiIds.addAll(_poll.viewerVotedOptionIds);
  }

  @override
  void didUpdateWidget(covariant PollBlockWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.poll != widget.poll) {
      _poll = widget.poll;
      _pendingMultiIds
        ..clear()
        ..addAll(_poll.viewerVotedOptionIds);
    }
  }

  Future<void> _submitVote(List<int> optionIds) async {
    if (_submitting || _poll.isClosed || optionIds.isEmpty) return;
    final user = ref.read(currentUserProvider);
    if (user == null) {
      InAppNotification.info(context, 'Please sign in to vote in polls.');
      return;
    }
    setState(() => _submitting = true);
    final notifier = ref.read(communityActionsProvider.notifier);
    final updated = await notifier.votePoll(
      _poll.id,
      optionIds,
      postId: _poll.postId,
    );
    if (!mounted) return;
    setState(() => _submitting = false);
    if (updated != null) {
      setState(() => _poll = updated);
      widget.onVoted?.call(updated);
    } else {
      InAppNotification.error(
        context,
        notifier.lastErrorMessage ?? 'Unable to record your poll vote.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final flags = ref.watch(featureFlagsProvider);
    if (!flags.isCommunityPollsEnabled) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final accent = widget.accentColor;

    return GlassContainer(
      enableBlur: false,
      padding: const EdgeInsets.all(AppSpacing.md),
      gradient: AppSurfaces.cardGradient(context, accentColor: accent),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Symbols.poll, size: 18, color: accent),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _poll.question,
                  style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
              if (_poll.isClosed)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: cs.surfaceContainerHighest,
                    borderRadius: AniSurfaceStyle.chipBorderRadiusOf(context),
                  ),
                  child: Text(
                    'CLOSED',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          ..._poll.options.map((opt) {
            final isSelected = _poll.allowMultiple
                ? _pendingMultiIds.contains(opt.id)
                : _poll.viewerVotedOptionIds.contains(opt.id);
            final showBars = _poll.resultsVisible && opt.percentage != null;
            final pct = (opt.percentage ?? 0).clamp(0.0, 100.0);

            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: InkWell(
                borderRadius: AniSurfaceStyle.buttonBorderRadiusOf(context, compact: true),
                onTap: _poll.isClosed || _submitting
                    ? null
                    : () {
                        if (_poll.allowMultiple) {
                          setState(() {
                            if (_pendingMultiIds.contains(opt.id)) {
                              _pendingMultiIds.remove(opt.id);
                            } else {
                              _pendingMultiIds.add(opt.id);
                            }
                          });
                        } else {
                          _submitVote([opt.id]);
                        }
                      },
                child: Container(
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    borderRadius: AniSurfaceStyle.buttonBorderRadiusOf(context, compact: true),
                    border: Border.all(
                      color: isSelected
                          ? accent
                          : cs.outlineVariant.withValues(alpha: 0.35),
                      width: isSelected ? 1.4 : 1.0,
                    ),
                  ),
                  child: Stack(
                    children: [
                      if (showBars)
                        Positioned.fill(
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: TweenAnimationBuilder<double>(
                              duration: const Duration(milliseconds: 380),
                              curve: Curves.easeOutCubic,
                              tween: Tween<double>(end: pct / 100.0),
                              builder: (_, val, _) => FractionallySizedBox(
                                widthFactor: val.clamp(0.0, 1.0),
                                heightFactor: 1.0,
                                child: Container(
                                  color: accent.withValues(alpha: isSelected ? 0.22 : 0.12),
                                ),
                              ),
                            ),
                          ),
                        ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        child: Row(
                          children: [
                            Icon(
                              _poll.allowMultiple
                                  ? (isSelected ? Symbols.check_box : Symbols.check_box_outline_blank)
                                  : (isSelected ? Symbols.radio_button_checked : Symbols.radio_button_unchecked),
                              size: 18,
                              fill: isSelected ? 1 : 0,
                              color: isSelected ? accent : cs.onSurfaceVariant,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                opt.label,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                                ),
                              ),
                            ),
                            if (showBars) ...[
                              const SizedBox(width: 8),
                              Text(
                                '${pct.toStringAsFixed(0)}% (${opt.votesCount ?? 0})',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: isSelected ? accent : cs.onSurfaceVariant,
                                  fontFeatures: const [FontFeature.tabularFigures()],
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
          const SizedBox(height: 2),
          Row(
            children: [
              Text(
                _poll.resultsVisible
                    ? '${_poll.totalVotes ?? 0} total vote${(_poll.totalVotes ?? 0) == 1 ? '' : 's'}'
                    : 'Vote to reveal live results',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: cs.onSurfaceVariant,
                ),
              ),
              if (_poll.allowMultiple) ...[
                const SizedBox(width: 8),
                Text(
                  '· Multiple choices',
                  style: theme.textTheme.labelSmall?.copyWith(color: cs.onSurfaceVariant),
                ),
              ],
              const Spacer(),
              if (_poll.allowMultiple && !_poll.isClosed)
                AniButton.tonal(
                  size: AniButtonSize.small,
                  customColor: accent,
                  isLoading: _submitting,
                  label: _poll.viewerVotedOptionIds.isNotEmpty ? 'Update Vote' : 'Cast Vote',
                  onPressed: _pendingMultiIds.isEmpty || _submitting
                      ? null
                      : () => _submitVote(_pendingMultiIds.toList()),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
