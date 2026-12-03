import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_breakpoints.dart';
import 'package:anitrack/core/constants/app_spacing.dart';
import 'package:anitrack/features/community/models/community_models.dart';
import 'package:anitrack/features/community/widgets/feed_post_card.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/glass_container.dart';

class CommunitySortOption {
  final String value;
  final String label;
  final IconData? icon;

  const CommunitySortOption({
    required this.value,
    required this.label,
    this.icon,
  });
}

/// Shared responsive search, sort, and topic filter toolbar for Social & Feed screens.
class CommunityFilterBar extends StatelessWidget {
  final TextEditingController searchController;
  final String searchHint;
  final ValueChanged<String> onSearchChanged;
  final ValueChanged<String> onSearchSubmitted;
  final List<CommunitySortOption> sortOptions;
  final String selectedSort;
  final ValueChanged<String> onSortSelected;
  final List<String> tags;
  final String selectedTag;
  final ValueChanged<String> onTagSelected;

  const CommunityFilterBar({
    super.key,
    required this.searchController,
    required this.searchHint,
    required this.onSearchChanged,
    required this.onSearchSubmitted,
    required this.sortOptions,
    required this.selectedSort,
    required this.onSortSelected,
    required this.tags,
    required this.selectedTag,
    required this.onTagSelected,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return GlassContainer(
      padding: const EdgeInsets.all(AppSpacing.md),
      borderRadius: BorderRadius.circular(AppRadius.card),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final availableWidth = constraints.maxWidth;
          final isWideToolbar = availableWidth >= AppBreakpoints.compactDesktop;

          final searchField = AniTextField(
            controller: searchController,
            hintText: searchHint,
            prefixIcon: Symbols.search,
            showClearButton: true,
            onChanged: onSearchChanged,
            onSubmitted: onSearchSubmitted,
          );

          final sortGrid = _buildSortGrid(context, availableWidth);
          final tagsSection = _buildTopicsSection(context, availableWidth);

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (isWideToolbar)
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(flex: 5, child: searchField),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(flex: 6, child: sortGrid),
                  ],
                )
              else ...[
                searchField,
                const SizedBox(height: AppSpacing.sm),
                sortGrid,
              ],
              const SizedBox(height: AppSpacing.sm + 2),
              Divider(
                height: 1,
                thickness: 0.5,
                color: cs.outlineVariant.withValues(alpha: 0.2),
              ),
              const SizedBox(height: AppSpacing.sm + 2),
              tagsSection,
            ],
          );
        },
      ),
    );
  }

  Widget _buildSortGrid(BuildContext context, double availableWidth) {
    // Keep all sort options visible without horizontal scrolling/clipping.
    // On mobile (< 460px) with 5 options (incl. Drafts), split into 3 + 2 equal rows.
    final useTwoRows = availableWidth < 460 && sortOptions.length > 4;
    if (!useTwoRows) {
      return _buildEqualOptionRow(context, sortOptions);
    }

    final firstRow = sortOptions.take(3).toList();
    final secondRow = sortOptions.skip(3).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildEqualOptionRow(context, firstRow),
        const SizedBox(height: AppSpacing.xs + 2),
        _buildEqualOptionRow(context, secondRow),
      ],
    );
  }

  Widget _buildEqualOptionRow(BuildContext context, List<CommunitySortOption> options) {
    final cs = Theme.of(context).colorScheme;
    return Row(
      children: [
        for (int i = 0; i < options.length; i++) ...[
          if (i > 0) const SizedBox(width: AppSpacing.xs + 2),
          Expanded(
            child: _SortOptionTile(
              option: options[i],
              selected: options[i].value == selectedSort,
              cs: cs,
              onTap: () => onSortSelected(options[i].value),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildTopicsSection(BuildContext context, double availableWidth) {
    final cs = Theme.of(context).colorScheme;

    // On wide desktop (>= 900px), render topics as an equal-column grid aligned edge-to-edge.
    // On tablet/mobile (< 900px), wrap cleanly so long labels like "Recommendation" never clip.
    if (availableWidth >= AppBreakpoints.tablet && tags.length <= 6) {
      return Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            'TOPICS',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.8,
              color: cs.onSurfaceVariant,
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Row(
              children: [
                for (int i = 0; i < tags.length; i++) ...[
                  if (i > 0) const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: _TopicTile(
                      label: tags[i],
                      selected: tags[i] == selectedTag,
                      onTap: () => onTagSelected(tags[i]),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      );
    }

    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      children: tags
          .map(
            (t) => AniFilterChip(
              label: t,
              isSelected: selectedTag == t,
              onTap: () => onTagSelected(t),
            ),
          )
          .toList(),
    );
  }
}

class _SortOptionTile extends StatelessWidget {
  final CommunitySortOption option;
  final bool selected;
  final ColorScheme cs;
  final VoidCallback onTap;

  const _SortOptionTile({
    required this.option,
    required this.selected,
    required this.cs,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.md),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          height: AppDimensions.controlMd,
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
          decoration: selected
              ? BoxDecoration(
                  color: cs.primary.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  border: Border.all(color: cs.primary.withValues(alpha: 0.55)),
                )
              : AppSurfaces.panelDecoration(
                  context,
                  radius: AppRadius.md,
                  borderColor: cs.outlineVariant.withValues(alpha: 0.2),
                ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (option.icon != null) ...[
                Icon(
                  option.icon,
                  size: 14,
                  color: selected ? cs.primary : cs.onSurfaceVariant,
                ),
                const SizedBox(width: 5),
              ],
              Flexible(
                child: Text(
                  option.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                    color: selected ? cs.primary : cs.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TopicTile extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _TopicTile({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.chip),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          height: 30,
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
          decoration: selected
              ? BoxDecoration(
                  color: cs.primary.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(AppRadius.chip),
                  border: Border.all(color: cs.primary.withValues(alpha: 0.55)),
                )
              : AppSurfaces.panelDecoration(
                  context,
                  radius: AppRadius.chip,
                  borderColor: cs.outlineVariant.withValues(alpha: 0.2),
                ),
          alignment: Alignment.center,
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
              color: selected ? cs.primary : cs.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}

/// Responsive post grid with equal-height rows on tablet/desktop and single column on mobile.
class CommunityPostGrid extends StatelessWidget {
  final List<FeedPostCardModel> posts;
  final int columns;
  final bool showFollowButton;

  const CommunityPostGrid({
    super.key,
    required this.posts,
    required this.columns,
    this.showFollowButton = false,
  });

  @override
  Widget build(BuildContext context) {
    if (columns <= 1) {
      return Column(
        children: [
          for (int i = 0; i < posts.length; i++) ...[
            if (i > 0) const SizedBox(height: AppSpacing.md),
            FeedPostCard(
              post: posts[i],
              showFollowButton: showFollowButton,
            ),
          ],
        ],
      );
    }

    final rows = <Widget>[];
    for (int i = 0; i < posts.length; i += columns) {
      if (i > 0) rows.add(const SizedBox(height: AppSpacing.lg));
      rows.add(
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (int c = 0; c < columns; c++) ...[
                if (c > 0) const SizedBox(width: AppSpacing.lg),
                Expanded(
                  child: i + c < posts.length
                      ? FeedPostCard(
                          post: posts[i + c],
                          showFollowButton: showFollowButton,
                        )
                      : const SizedBox.shrink(),
                ),
              ],
            ],
          ),
        ),
      );
    }

    return Column(children: rows);
  }
}

/// Clean top-anchored GlassContainer empty/auth state card for Social & Feed screens.
class CommunityStateCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  const CommunityStateCard({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Align(
      alignment: Alignment.topCenter,
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(top: AppSpacing.lg, bottom: AppSpacing.xl),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: GlassContainer(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.xl,
              vertical: AppSpacing.xl,
            ),
            borderRadius: BorderRadius.circular(AppRadius.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: cs.primary.withValues(alpha: 0.14),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, size: 32, color: cs.primary, fill: 1),
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: AppSpacing.xs + 2),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: cs.onSurfaceVariant,
                    height: 1.45,
                  ),
                ),
                if (action != null) ...[
                  const SizedBox(height: AppSpacing.lg),
                  action!,
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
