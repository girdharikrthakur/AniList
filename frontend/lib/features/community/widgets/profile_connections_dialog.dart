import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_spacing.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/core/router/guarded_navigation.dart';
import 'package:anitrack/core/theme/app_transitions.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/community/models/user_profile_models.dart';
import 'package:anitrack/features/community/providers/user_profile_provider.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/ani_network_image.dart';
import 'package:anitrack/shared/widgets/error_state.dart';

Future<void> showProfileConnectionsDialog(
  BuildContext context, {
  required String identifier,
  required String displayName,
  String initialTab = 'followers',
}) {
  return showAniDialog<void>(
    context: context,
    builder: (_) => _ProfileConnectionsDialog(
      identifier: identifier,
      displayName: displayName,
      initialTab: initialTab,
    ),
  );
}

class _ProfileConnectionsDialog extends ConsumerStatefulWidget {
  final String identifier;
  final String displayName;
  final String initialTab;

  const _ProfileConnectionsDialog({
    required this.identifier,
    required this.displayName,
    required this.initialTab,
  });

  @override
  ConsumerState<_ProfileConnectionsDialog> createState() =>
      _ProfileConnectionsDialogState();
}

class _ProfileConnectionsDialogState
    extends ConsumerState<_ProfileConnectionsDialog> {
  late String _tab;
  int _page = 1;
  final Map<int, bool> _localFollowOverrides = {};
  final Set<int> _pendingFollowIds = {};

  @override
  void initState() {
    super.initState();
    _tab = widget.initialTab;
  }

  Future<void> _toggleConnectionFollow(ProfileFollowUserModel user) async {
    if (_pendingFollowIds.contains(user.id)) return;
    final auth = ref.read(authStateProvider);
    if (auth is! Authenticated) {
      InAppNotification.info(context, 'Sign in to follow creators.');
      return;
    }

    final currentlyFollowing =
        _localFollowOverrides[user.id] ?? user.viewerFollowing;
    setState(() {
      _pendingFollowIds.add(user.id);
      _localFollowOverrides[user.id] = !currentlyFollowing;
    });

    try {
      final dio = ref.read(dioProvider);
      final res = await dio.post('/community/users/${user.id}/follow');
      final data = res.data as Map<String, dynamic>;
      final actualFollowing = data['following'] as bool? ?? !currentlyFollowing;
      if (!mounted) return;
      setState(() {
        _localFollowOverrides[user.id] = actualFollowing;
        _pendingFollowIds.remove(user.id);
      });
      ref
          .read(userProfileControllerProvider(widget.identifier).notifier)
          .load(silent: true);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _localFollowOverrides[user.id] = currentlyFollowing;
        _pendingFollowIds.remove(user.id);
      });
      InAppNotification.error(context, 'Unable to update follow status.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final viewer = ref.watch(currentUserProvider);
    final query = (identifier: widget.identifier, tab: _tab, page: _page);
    final connAsync = ref.watch(userProfileConnectionsProvider(query));

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      shape: RoundedRectangleBorder(
        borderRadius: AniSurfaceStyle.panelBorderRadiusOf(context),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520, maxHeight: 640),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.displayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          '@${widget.identifier.replaceFirst(RegExp(r'^@+'), '')}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    icon: const Icon(Symbols.close),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: SegmentedButton<String>(
                selected: {_tab},
                onSelectionChanged: (sel) {
                  if (sel.isEmpty) return;
                  setState(() {
                    _tab = sel.first;
                    _page = 1;
                  });
                },
                segments: const [
                  ButtonSegment(value: 'followers', label: Text('Followers')),
                  ButtonSegment(value: 'following', label: Text('Following')),
                  ButtonSegment(value: 'mutuals', label: Text('Mutuals')),
                ],
              ),
            ),
            const SizedBox(height: 8),
            const Divider(height: 1),
            Flexible(
              child: connAsync.when(
                loading: () => const Center(
                  child: Padding(
                    padding: EdgeInsets.all(32),
                    child: CircularProgressIndicator(),
                  ),
                ),
                error: (err, _) => Padding(
                  padding: const EdgeInsets.all(16),
                  child: ErrorStateWidget.fromError(
                    error: err,
                    compact: true,
                    subject: 'connections',
                    onRetry: () => ref.invalidate(
                      userProfileConnectionsProvider(query),
                    ),
                  ),
                ),
                data: (data) {
                  if (data.items.isEmpty) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(32),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Symbols.group,
                              size: 40,
                              color: cs.onSurfaceVariant.withValues(alpha: 0.6),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              _tab == 'mutuals'
                                  ? 'No mutual connections yet'
                                  : (_tab == 'following'
                                      ? 'Not following anyone yet'
                                      : 'No followers yet'),
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }
                  return ListView.separated(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    itemCount: data.items.length + (data.hasNext ? 1 : 0),
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (ctx, index) {
                      if (index == data.items.length) {
                        return Padding(
                          padding: const EdgeInsets.all(AppSpacing.md),
                          child: Center(
                            child: AniButton.outline(
                              size: AniButtonSize.small,
                              label: 'Next page',
                              onPressed: () => setState(() => _page += 1),
                            ),
                          ),
                        );
                      }
                      final user = data.items[index];
                      final isViewerSelf =
                          viewer != null && viewer.id == user.id;
                      final isFollowing =
                          _localFollowOverrides[user.id] ?? user.viewerFollowing;
                      return ListTile(
                        onTap: () {
                          Navigator.of(context).pop();
                          GuardedNavigation.openUserProfile(
                            context,
                            ref,
                            identifier: user.username,
                          );
                        },
                        leading: CircleAvatar(
                          radius: 20,
                          backgroundColor: cs.primary.withValues(alpha: 0.14),
                          child: user.avatarUrl != null &&
                                  user.avatarUrl!.isNotEmpty
                              ? ClipOval(
                                  child: AniNetworkImage(
                                    imageUrl: user.avatarUrl!,
                                    width: 40,
                                    height: 40,
                                    fit: BoxFit.cover,
                                  ),
                                )
                              : Text(
                                  user.username.isNotEmpty
                                      ? user.username[0].toUpperCase()
                                      : '?',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w800,
                                    color: cs.primary,
                                  ),
                                ),
                        ),
                        title: Row(
                          children: [
                            Flexible(
                              child: Text(
                                user.effectiveDisplayName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13.5,
                                ),
                              ),
                            ),
                            if (user.isVerified) ...[
                              const SizedBox(width: 4),
                              Icon(
                                Symbols.verified,
                                size: 15,
                                color: cs.primary,
                                fill: 1,
                              ),
                            ],
                          ],
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Wrap(
                              spacing: 6,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  '@${user.username}',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: cs.onSurfaceVariant,
                                  ),
                                ),
                                if (user.followsViewer)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 1,
                                    ),
                                    decoration: BoxDecoration(
                                      color: cs.surfaceContainerHighest,
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(
                                      'Follows you',
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w600,
                                        color: cs.onSurfaceVariant,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            if (user.bioSnippet != null &&
                                user.bioSnippet!.trim().isNotEmpty) ...[
                              const SizedBox(height: 3),
                              Text(
                                user.bioSnippet!,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall,
                              ),
                            ],
                          ],
                        ),
                        trailing: !isViewerSelf
                            ? (isFollowing
                                ? AniButton.outline(
                                    size: AniButtonSize.small,
                                    label: 'Following',
                                    isLoading:
                                        _pendingFollowIds.contains(user.id),
                                    onPressed: () =>
                                        _toggleConnectionFollow(user),
                                  )
                                : AniButton.primary(
                                    size: AniButtonSize.small,
                                    label: user.followsViewer
                                        ? 'Follow back'
                                        : 'Follow',
                                    isLoading:
                                        _pendingFollowIds.contains(user.id),
                                    onPressed: () =>
                                        _toggleConnectionFollow(user),
                                  ))
                            : null,
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
