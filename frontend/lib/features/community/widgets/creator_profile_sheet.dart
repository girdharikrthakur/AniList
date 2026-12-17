import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_spacing.dart';
import 'package:anitrack/core/providers/feature_flags_provider.dart';
import 'package:anitrack/core/router/guarded_navigation.dart';
import 'package:anitrack/core/services/media_cache_manager.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/community/providers/community_provider.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/glass_container.dart';

Future<void> showCreatorProfileSheet(
  BuildContext context,
  WidgetRef ref, {
  required String identifier,
}) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Theme.of(context).colorScheme.surface,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(AniSurfaceStyle.panelRadiusOf(context)),
      ),
    ),
    builder: (_) => FractionallySizedBox(
      heightFactor: 0.86,
      child: _CreatorProfileSheetBody(identifier: identifier),
    ),
  );
}

class _CreatorProfileSheetBody extends ConsumerWidget {
  final String identifier;

  const _CreatorProfileSheetBody({required this.identifier});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profileAsync = ref.watch(publicCreatorProfileProvider(identifier));
    final viewer = ref.watch(currentUserProvider);
    final flags = ref.watch(featureFlagsProvider);
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.md, AppSpacing.lg, AppSpacing.lg),
      child: profileAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(
          child: Text(
            'Unable to load creator profile.',
            style: theme.textTheme.bodyMedium?.copyWith(color: cs.error),
          ),
        ),
        data: (profile) {
          final isSelf = viewer != null && viewer.id == profile.id;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: AppSpacing.md),
                  decoration: BoxDecoration(
                    color: cs.outlineVariant,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  CircleAvatar(
                    radius: 26,
                    backgroundColor: cs.primary.withValues(alpha: 0.16),
                    backgroundImage: profile.avatarUrl != null
                        ? CachedNetworkImageProvider(
                            profile.avatarUrl!,
                            cacheManager: AniMediaCacheManager.instance.cacheManager,
                          )
                        : null,
                    child: profile.avatarUrl != null
                        ? null
                        : Text(
                            profile.username.isNotEmpty
                                ? profile.username[0].toUpperCase()
                                : '?',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 20,
                              color: cs.primary,
                            ),
                          ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                '@${profile.username}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            if (profile.role != 'user') ...[
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(
                                  color: cs.primary.withValues(alpha: 0.14),
                                  borderRadius: AniSurfaceStyle.chipBorderRadiusOf(context),
                                ),
                                child: Text(
                                  profile.role.toUpperCase(),
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                    color: cs.primary,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        if (profile.bio != null && profile.bio!.trim().isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            profile.bio!.trim(),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              if (!isSelf && viewer != null) ...[
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (flags.isCommunityPublicProfilesEnabled)
                      AniButton.primary(
                        size: AniButtonSize.small,
                        icon: Symbols.open_in_new,
                        label: 'View Full Profile',
                        onPressed: () {
                          Navigator.of(context).pop();
                          GuardedNavigation.openUserProfile(
                            context,
                            ref,
                            identifier: profile.username,
                          );
                        },
                      ),
                    if (!profile.viewerBlocked)
                      AniButton.tonal(
                        size: AniButtonSize.small,
                        icon: profile.viewerFollowing ? Symbols.check : Symbols.person_add,
                        label: profile.viewerFollowing ? 'Following' : 'Follow',
                        onPressed: () async {
                          final res = await ref
                              .read(communityActionsProvider.notifier)
                              .toggleFollow(profile.id);
                          ref.invalidate(publicCreatorProfileProvider(identifier));
                          if (res != null && context.mounted) {
                            InAppNotification.info(
                              context,
                              res ? 'Following @${profile.username}' : 'Unfollowed @${profile.username}',
                            );
                          }
                        },
                      ),
                    if (flags.isCommunityUserBlockingEnabled)
                      AniButton.outline(
                        size: AniButtonSize.small,
                        customColor: profile.viewerBlocked ? cs.primary : cs.error,
                        icon: profile.viewerBlocked ? Symbols.visibility : Symbols.block,
                        label: profile.viewerBlocked ? 'Unblock Creator' : 'Mute & Block',
                        onPressed: () async {
                          final res = await ref
                              .read(communityActionsProvider.notifier)
                              .toggleBlockUser(profile.id);
                          ref.invalidate(publicCreatorProfileProvider(identifier));
                          if (res != null && context.mounted) {
                            InAppNotification.info(
                              context,
                              res
                                  ? 'Blocked @${profile.username}. Their content is now hidden.'
                                  : 'Unblocked @${profile.username}.',
                            );
                          }
                        },
                      ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
              ],
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _ProfileStatPill(label: 'Followers', count: profile.followersCount),
                  _ProfileStatPill(label: 'Following', count: profile.followingCount),
                  _ProfileStatPill(label: 'Posts', count: profile.postsCount),
                  _ProfileStatPill(label: 'Tier Lists', count: profile.tierListsCount),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              Expanded(
                child: ListView(
                  children: [
                    Text(
                      'Recent Posts (${profile.recentPosts.length})',
                      style: theme.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    if (profile.recentPosts.isEmpty)
                      Text(
                        'No published posts yet.',
                        style: theme.textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                      )
                    else
                      ...profile.recentPosts.map(
                        (p) => Padding(
                          padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                          child: GlassContainer(
                            enableBlur: false,
                            padding: const EdgeInsets.all(12),
                            child: InkWell(
                              onTap: () {
                                Navigator.of(context).pop();
                                GuardedNavigation.openPostDetail(context, ref, postId: p.id);
                              },
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          p.title ?? 'Social Discussion',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: theme.textTheme.bodyMedium?.copyWith(
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          p.excerpt,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: theme.textTheme.bodySmall?.copyWith(
                                            color: cs.onSurfaceVariant,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Icon(Symbols.chevron_right, size: 18, color: cs.onSurfaceVariant),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    const SizedBox(height: AppSpacing.md),
                    Text(
                      'Public Tier Lists (${profile.recentTierLists.length})',
                      style: theme.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    if (profile.recentTierLists.isEmpty)
                      Text(
                        'No shared tier lists yet.',
                        style: theme.textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                      )
                    else
                      ...profile.recentTierLists.map(
                        (tl) => Padding(
                          padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                          child: GlassContainer(
                            enableBlur: false,
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    tl.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                Text(
                                  '${tl.likesCount} likes · ${tl.remixesCount} remixes',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: cs.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _ProfileStatPill extends StatelessWidget {
  final String label;
  final int count;

  const _ProfileStatPill({required this.label, required this.count});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest.withValues(alpha: 0.45),
        borderRadius: AniSurfaceStyle.chipBorderRadiusOf(context),
      ),
      child: Text(
        '$count $label',
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: cs.onSurface,
        ),
      ),
    );
  }
}
