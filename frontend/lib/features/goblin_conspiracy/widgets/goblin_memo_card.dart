import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_spacing.dart';
import 'package:anitrack/core/theme/app_colors.dart';
import 'package:anitrack/core/theme/app_theme.dart';
import 'package:anitrack/core/theme/app_transitions.dart';
import 'package:anitrack/features/goblin_conspiracy/models/goblin_conspiracy_models.dart';
import 'package:anitrack/shared/widgets/glass_container.dart';

/// Displays an intercepted Goblin Council memo dossier with interactive redaction reveal.
class GoblinMemoCard extends StatefulWidget {
  final GoblinConspiracyStoryModel story;
  final bool reactionsEnabled;
  final ValueChanged<String>? onVote;

  const GoblinMemoCard({
    super.key,
    required this.story,
    this.reactionsEnabled = true,
    this.onVote,
  });

  @override
  State<GoblinMemoCard> createState() => _GoblinMemoCardState();
}

class _GoblinMemoCardState extends State<GoblinMemoCard> {
  bool _expanded = false;
  bool _declassified = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final story = widget.story;
    final clearanceColor = switch (story.clearanceLevel) {
      'TOP SECRET' => AppColors.adaptAccent(context, const Color(0xFFEF4444)),
      'LEAKED' => AppColors.adaptAccent(context, const Color(0xFF10B981)),
      _ => AppColors.adaptAccent(context, const Color(0xFFF59E0B)),
    };

    return GlassContainer(
      enableBlur: false,
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Wrap(
                      spacing: AppSpacing.xs,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                          decoration: BoxDecoration(
                            color: cs.surfaceContainerHighest.withValues(alpha: 0.7),
                            borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                          ),
                          child: Text(
                            story.issueNumber,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              color: cs.onSurface,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                          decoration: BoxDecoration(
                            color: clearanceColor.withValues(alpha: 0.14),
                            borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                            border: Border.all(color: clearanceColor.withValues(alpha: 0.45)),
                          ),
                          child: Text(
                            story.clearanceLevel,
                            style: TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.6,
                              color: clearanceColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  IconButton(
                    tooltip: _expanded ? 'Collapse memo' : 'Read full memo',
                    visualDensity: VisualDensity.compact,
                    constraints: const BoxConstraints.tightFor(width: 30, height: 30),
                    padding: EdgeInsets.zero,
                    icon: Icon(
                      _expanded ? Symbols.expand_less : Symbols.expand_more,
                      size: 18,
                    ),
                    onPressed: () => setState(() => _expanded = !_expanded),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                story.title,
                style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 2),
              Text(
                story.department,
                style: theme.textTheme.labelSmall?.copyWith(color: cs.onSurfaceVariant),
              ),
              const SizedBox(height: AppSpacing.sm),
              AnimatedSize(
                duration: AppMotion.selectionDuration,
                curve: AppMotion.enterCurve,
                alignment: Alignment.topLeft,
                child: Text(
                  _expanded ? story.body : story.summary,
                  style: theme.textTheme.bodySmall?.copyWith(
                    height: 1.48,
                    color: cs.onSurface.withValues(alpha: 0.88),
                  ),
                ),
              ),
              if (story.redactedSecret != null && story.redactedSecret!.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.sm),
                InkWell(
                  borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                  onTap: () => setState(() => _declassified = !_declassified),
                  child: AnimatedContainer(
                    duration: AppMotion.selectionDuration,
                    curve: AppMotion.enterCurve,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      color: _declassified
                          ? clearanceColor.withValues(alpha: 0.10)
                          : cs.onSurface.withValues(alpha: 0.90),
                      borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                      border: Border.all(
                        color: _declassified
                            ? clearanceColor.withValues(alpha: 0.35)
                            : cs.outlineVariant.withValues(alpha: 0.25),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          _declassified ? Symbols.lock_open : Symbols.lock,
                          size: 14,
                          color: _declassified ? clearanceColor : cs.surface,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _declassified
                                ? story.redactedSecret!
                                : 'SECRET NOTE — TAP TO PEEK!',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: _declassified ? FontWeight.w600 : FontWeight.w800,
                              letterSpacing: _declassified ? 0 : 0.4,
                              color: _declassified ? cs.onSurface : cs.surface,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: AppSpacing.sm),
              Divider(height: 1, color: cs.outlineVariant.withValues(alpha: 0.22)),
              const SizedBox(height: AppSpacing.xs),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: [
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    ),
                    icon: Icon(
                      _expanded ? Symbols.unfold_less : Symbols.menu_book,
                      size: 14,
                    ),
                    label: Text(
                      _expanded ? 'Show Less' : 'Read Story',
                      style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
                    ),
                    onPressed: () => setState(() => _expanded = !_expanded),
                  ),
                  if (widget.reactionsEnabled)
                    Wrap(
                      spacing: AppSpacing.xs,
                      runSpacing: AppSpacing.xs,
                      children: [
                        _VoteButton(
                          icon: Symbols.verified,
                          label: 'True Story',
                          count: story.credibleVotes,
                          selected: story.viewerVote == 'credible',
                          color: AppColors.adaptAccent(context, const Color(0xFF10B981)),
                          onTap: widget.onVote == null ? null : () => widget.onVote!('credible'),
                        ),
                        _VoteButton(
                          icon: Symbols.psychology,
                          label: 'Goblin Prank',
                          count: story.tinfoilVotes,
                          selected: story.viewerVote == 'tinfoil',
                          color: AppColors.adaptAccent(context, const Color(0xFFF59E0B)),
                          onTap: widget.onVote == null ? null : () => widget.onVote!('tinfoil'),
                        ),
                      ],
                    ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _VoteButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final int count;
  final bool selected;
  final Color color;
  final VoidCallback? onTap;

  const _VoteButton({
    required this.icon,
    required this.label,
    required this.count,
    required this.selected,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: selected
              ? color.withValues(alpha: 0.18)
              : cs.surfaceContainerHighest.withValues(alpha: 0.45),
          borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
          border: Border.all(
            color: selected ? color : cs.outlineVariant.withValues(alpha: 0.25),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13, color: selected ? color : cs.onSurfaceVariant),
            const SizedBox(width: 4),
            Text(
              '$label $count',
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                color: selected ? color : cs.onSurfaceVariant,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
