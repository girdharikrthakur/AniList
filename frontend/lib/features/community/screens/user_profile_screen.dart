import 'dart:async';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_breakpoints.dart';
import 'package:anitrack/core/constants/app_spacing.dart';
import 'package:anitrack/core/l10n/app_locale.dart';
import 'package:anitrack/core/providers/feature_flags_provider.dart';
import 'package:anitrack/core/router/guarded_navigation.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/core/theme/app_transitions.dart';
import 'package:anitrack/core/utils/external_url_launcher.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/community/models/community_models.dart';
import 'package:anitrack/features/community/models/tier_list_model.dart';
import 'package:anitrack/features/community/models/user_profile_models.dart';
import 'package:anitrack/features/community/providers/user_profile_provider.dart';
import 'package:anitrack/features/community/widgets/community_report_sheet.dart';
import 'package:anitrack/features/community/widgets/edit_profile_dialog.dart';
import 'package:anitrack/features/community/widgets/feed_post_card.dart';
import 'package:anitrack/features/community/widgets/post_media_carousel.dart';
import 'package:anitrack/features/community/widgets/profile_connections_dialog.dart';
import 'package:anitrack/features/community/widgets/profile_header_banner.dart';
import 'package:anitrack/features/profile/widgets/avatar_picker_dialog.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/ani_network_image.dart';
import 'package:anitrack/shared/widgets/error_state.dart';
import 'package:anitrack/shared/widgets/glass_container.dart';
import 'package:anitrack/shared/widgets/loading_shimmer.dart';

const List<({String id, String label, IconData icon})> _kProfileTabs = [
  (id: 'posts', label: 'Posts', icon: Symbols.article),
  (id: 'replies', label: 'Replies', icon: Symbols.chat_bubble),
  (id: 'media', label: 'Media', icon: Symbols.photo_library),
  (id: 'likes', label: 'Likes', icon: Symbols.favorite),
  (id: 'anime', label: 'Anime & Lists', icon: Symbols.video_library),
];

String _formatCompactCount(int value) {
  if (value >= 1000000) return '${(value / 1000000).toStringAsFixed(1)}M';
  if (value >= 1000) return '${(value / 1000).toStringAsFixed(1)}K';
  return '$value';
}

String _formatJoinedMonthYear(DateTime? dt) {
  if (dt == null) return '';
  const months = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];
  final local = dt.toLocal();
  return 'Joined ${months[(local.month - 1).clamp(0, 11)]} ${local.year}';
}

String _websiteDisplayLabel(String url) {
  final parsed = Uri.tryParse(url.trim());
  if (parsed == null || parsed.host.isEmpty) return url.trim();
  final host = parsed.host.replaceFirst(RegExp(r'^www\.'), '');
  final path = parsed.path == '/' ? '' : parsed.path;
  final combined = '$host$path';
  return combined.length > 36 ? '${combined.substring(0, 35)}...' : combined;
}

class UserProfileScreen extends ConsumerStatefulWidget {
  final String identifier;

  const UserProfileScreen({
    super.key,
    required this.identifier,
  });

  @override
  ConsumerState<UserProfileScreen> createState() => _UserProfileScreenState();
}

class _UserProfileScreenState extends ConsumerState<UserProfileScreen> {
  String _selectedTab = 'posts';
  int _tabPage = 1;
  bool _searchExpanded = false;
  final TextEditingController _searchCtrl = TextEditingController();
  final ScrollController _profileScrollController = ScrollController();
  String _searchQuery = '';
  Timer? _searchDebounce;

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchCtrl.dispose();
    _profileScrollController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String val) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 280), () {
      if (!mounted) return;
      setState(() {
        _searchQuery = val.trim();
        _tabPage = 1;
      });
    });
  }

  void _navigateBack() {
    if (Navigator.of(context).canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.community);
    }
  }

  Future<void> _copyProfileLink(FullUserProfileModel profile) async {
    final routePath = AppRoutes.userProfileRoute(profile.username);
    final shareText =
        Uri.base.hasScheme && Uri.base.scheme.startsWith('http')
            ? '${Uri.base.origin}$routePath'
            : routePath;
    await Clipboard.setData(ClipboardData(text: shareText));
    if (!mounted) return;
    InAppNotification.success(context, 'Copied profile link for @${profile.username}');
  }

  Future<void> _handleToggleFollow(FullUserProfileModel profile) async {
    final auth = ref.read(authStateProvider);
    if (auth is! Authenticated) {
      InAppNotification.info(context, 'Sign in to follow creators.');
      context.push(AppRoutes.login);
      return;
    }
    final notifier =
        ref.read(userProfileControllerProvider(widget.identifier).notifier);
    final res = await notifier.toggleFollow();
    if (!mounted) return;
    if (res == null) {
      InAppNotification.error(
        context,
        notifier.lastErrorMessage ?? 'Unable to update follow state.',
      );
    } else {
      InAppNotification.success(
        context,
        res
            ? 'Following @${profile.username}'
            : 'Unfollowed @${profile.username}',
      );
    }
  }

  Future<void> _handleToggleBlock(FullUserProfileModel profile) async {
    final notifier =
        ref.read(userProfileControllerProvider(widget.identifier).notifier);
    if (!profile.viewerBlocked) {
      final confirm = await showAniDialog<bool>(
        context: context,
        builder: (ctx) => AniDialog(
          icon: Symbols.block,
          title: 'Block @${profile.username}?',
          maxWidth: 400,
          actions: [
            AniButton.ghost(
              label: 'Cancel',
              onPressed: () => Navigator.of(ctx).pop(false),
            ),
            AniButton.destructive(
              label: 'Block',
              onPressed: () => Navigator.of(ctx).pop(true),
            ),
          ],
          child: const Text(
            'Blocking removes any mutual follows and hides posts, replies, and tier lists between your accounts.',
          ),
        ),
      );
      if (confirm != true || !mounted) return;
    }

    final blocked = await notifier.toggleBlock();
    if (!mounted) return;
    if (blocked == null) {
      InAppNotification.error(
        context,
        notifier.lastErrorMessage ?? 'Unable to update block status.',
      );
    } else {
      InAppNotification.info(
        context,
        blocked
            ? 'Blocked @${profile.username}.'
            : 'Unblocked @${profile.username}.',
      );
    }
  }

  Future<void> _handlePinPost(
    FullUserProfileModel profile,
    int postId,
  ) async {
    final notifier =
        ref.read(userProfileControllerProvider(widget.identifier).notifier);
    final pinned = await notifier.togglePinPost(postId);
    if (!mounted) return;
    if (pinned == null) {
      InAppNotification.error(
        context,
        notifier.lastErrorMessage ?? 'Unable to update pinned post.',
      );
    } else {
      InAppNotification.success(
        context,
        pinned ? 'Post pinned to your profile.' : 'Post unpinned from profile.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final flags = ref.watch(featureFlagsProvider);

    if (!flags.isCommunityPublicProfilesEnabled) {
      return Scaffold(
        appBar: AppBar(
          leading: IconButton(
            tooltip: 'Back',
            icon: const Icon(Symbols.arrow_back),
            onPressed: _navigateBack,
          ),
          title: Text(context.l10n.profilePublicProfilesTitle),
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Symbols.person_off, size: 52, color: cs.onSurfaceVariant),
                const SizedBox(height: AppSpacing.md),
                Text(
                  context.l10n.profilePublicProfilesDisabled,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  context.l10n.profilePublicProfilesDisabledMsg,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: cs.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final profileAsync =
        ref.watch(userProfileControllerProvider(widget.identifier));
    final viewer = ref.watch(currentUserProvider);

    return Scaffold(
      body: profileAsync.when(
        loading: () => _buildLoadingSkeleton(context),
        error: (err, _) => SafeArea(
          child: Column(
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.sm),
                  child: IconButton(
                    tooltip: 'Back',
                    icon: const Icon(Symbols.arrow_back),
                    onPressed: _navigateBack,
                  ),
                ),
              ),
              Expanded(
                child: ErrorStateWidget.fromError(
                  error: err,
                  subject: 'user profile',
                  onRetry: () => ref
                      .read(userProfileControllerProvider(widget.identifier)
                          .notifier)
                      .load(),
                ),
              ),
            ],
          ),
        ),
        data: (profile) => _buildLoadedLayout(
          context,
          profile: profile,
          isAuthenticated: viewer != null,
          flags: flags,
        ),
      ),
    );
  }

  Widget _buildLoadingSkeleton(BuildContext context) {
    return ShimmerTickerScope(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 660),
          child: ListView(
            padding: EdgeInsets.zero,
            children: [
              const ShimmerBox(
                width: double.infinity,
                height: 180,
                borderRadius: BorderRadius.zero,
              ),
              Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        ShimmerBox(
                          width: 96,
                          height: 96,
                          borderRadius: BorderRadius.circular(48),
                        ),
                        ShimmerBox(
                          width: 112,
                          height: 36,
                          borderRadius: BorderRadius.circular(18),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    const ShimmerBox(width: 180, height: 22),
                    const SizedBox(height: 6),
                    const ShimmerBox(width: 110, height: 14),
                    const SizedBox(height: 14),
                    const ShimmerBox(width: double.infinity, height: 42),
                    const SizedBox(height: 16),
                    const ShimmerBox(width: double.infinity, height: 120),
                    const SizedBox(height: 12),
                    const ShimmerBox(width: double.infinity, height: 120),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLoadedLayout(
    BuildContext context, {
    required FullUserProfileModel profile,
    required bool isAuthenticated,
    required FeatureFlagsState flags,
  }) {
    final screenW = MediaQuery.sizeOf(context).width;
    final showRightSidebar =
        screenW >= AppBreakpoints.desktop &&
            !profile.viewerBlocked &&
            !profile.isBlockedByTarget;

    final centerColumn = Scrollbar(
      key: const Key('user_profile_outer_scrollbar'),
      controller: _profileScrollController,
      thumbVisibility: screenW >= AppBreakpoints.tablet,
      child: Center(
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: screenW >= AppBreakpoints.tablet
                ? context.aniSpacing.pagePadH
                : 0,
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 660),
            child: Container(
              decoration: BoxDecoration(
                border: screenW >= AppBreakpoints.tablet
                    ? Border.symmetric(
                        vertical: BorderSide(
                          color: Theme.of(context)
                              .colorScheme
                              .outlineVariant
                              .withValues(alpha: 0.25),
                        ),
                      )
                    : null,
              ),
              child: RefreshIndicator(
                onRefresh: () async {
                  await ref
                      .read(userProfileControllerProvider(widget.identifier)
                          .notifier)
                      .load(silent: true);
                  ref.invalidate(userProfileTabProvider((
                    identifier: profile.username,
                    tab: _selectedTab,
                    query: _searchQuery,
                    page: _tabPage,
                  )));
                },
                child: ScrollConfiguration(
                  behavior: ScrollConfiguration.of(context)
                      .copyWith(scrollbars: false),
                  child: CustomScrollView(
                    controller: _profileScrollController,
                    physics: const AlwaysScrollableScrollPhysics(),
                    slivers: [
                      _buildStickyTopBar(context, profile),
                      SliverToBoxAdapter(
                        child: _buildProfileHeaderContent(
                          context,
                          profile: profile,
                          isAuthenticated: isAuthenticated,
                          flags: flags,
                        ),
                      ),
                      if (profile.viewerBlocked || profile.isBlockedByTarget)
                        SliverToBoxAdapter(
                          child: _buildBlockedGate(context, profile),
                        )
                      else ...[
                        SliverPersistentHeader(
                          pinned: true,
                          delegate: _ProfileTabBarDelegate(
                            selectedTab: _selectedTab,
                            accentColor: resolveProfileAccentColor(
                              profile.profileAccent,
                              Theme.of(context).colorScheme,
                            ),
                            onSelectTab: (tabId) {
                              if (_selectedTab == tabId) return;
                              setState(() {
                                _selectedTab = tabId;
                                _tabPage = 1;
                              });
                            },
                          ),
                        ),
                        ..._buildActiveTabSlivers(context, profile),
                      ],
                      const SliverToBoxAdapter(child: SizedBox(height: 64)),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    if (!showRightSidebar) {
      return centerColumn;
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Expanded(child: centerColumn),
        SizedBox(
          width: 332,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(0, AppSpacing.md, AppSpacing.md, AppSpacing.md),
            child: SingleChildScrollView(
              child: _ProfileRightSidebar(
                profile: profile,
                onViewAllMedia: () => setState(() {
                  _selectedTab = 'media';
                  _tabPage = 1;
                }),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildStickyTopBar(
    BuildContext context,
    FullUserProfileModel profile,
  ) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final accent = resolveProfileAccentColor(profile.profileAccent, cs);

    return SliverAppBar(
      pinned: true,
      elevation: 0,
      scrolledUnderElevation: 2,
      backgroundColor: cs.surface.withValues(alpha: 0.92),
      leading: IconButton(
        tooltip: 'Back',
        icon: const Icon(Symbols.arrow_back),
        onPressed: _navigateBack,
      ),
      titleSpacing: 0,
      title: _searchExpanded
          ? TextField(
              key: const Key('profile_search_posts_input'),
              controller: _searchCtrl,
              autofocus: true,
              onChanged: _onSearchChanged,
              decoration: InputDecoration(
                hintText: 'Search @${profile.username} posts & replies...',
                border: InputBorder.none,
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        tooltip: 'Clear search',
                        icon: const Icon(Symbols.close, size: 18),
                        onPressed: () {
                          _searchCtrl.clear();
                          _onSearchChanged('');
                        },
                      )
                    : null,
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        profile.effectiveDisplayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    if (profile.isVerified) ...[
                      const SizedBox(width: 4),
                      Icon(Symbols.verified, size: 16, color: accent, fill: 1),
                    ],
                  ],
                ),
                Text(
                  '${_formatCompactCount(profile.postsCount)} posts',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: cs.onSurfaceVariant,
                    fontSize: 11.5,
                  ),
                ),
              ],
            ),
      actions: [
        if (!profile.viewerBlocked && !profile.isBlockedByTarget)
          IconButton(
            key: const Key('profile_search_toggle_btn'),
            tooltip: _searchExpanded ? 'Close search' : 'Search user posts',
            icon: Icon(_searchExpanded ? Symbols.search_off : Symbols.search),
            onPressed: () {
              setState(() {
                _searchExpanded = !_searchExpanded;
                if (!_searchExpanded) {
                  _searchCtrl.clear();
                  _searchQuery = '';
                  _tabPage = 1;
                }
              });
            },
          ),
        IconButton(
          tooltip: 'Copy profile link',
          icon: const Icon(Symbols.share),
          onPressed: () => _copyProfileLink(profile),
        ),
        if (profile.isSelf) ...[
          IconButton(
            key: const Key('profile_account_settings_btn'),
            tooltip: 'Account Settings',
            icon: const Icon(Symbols.manage_accounts),
            onPressed: () => context.push(AppRoutes.settingsRoute('account')),
          ),
          IconButton(
            tooltip: 'App Settings',
            icon: const Icon(Symbols.settings),
            onPressed: () => context.push(AppRoutes.profile),
          ),
        ],
      ],
    );
  }

  Widget _buildProfileHeaderContent(
    BuildContext context, {
    required FullUserProfileModel profile,
    required bool isAuthenticated,
    required FeatureFlagsState flags,
  }) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final accent = resolveProfileAccentColor(profile.profileAccent, cs);
    final isRestricted = profile.viewerBlocked || profile.isBlockedByTarget;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ProfileHeaderBanner(
          profile: profile,
          isAuthenticated: isAuthenticated,
          bannersEnabled: flags.isCommunityProfileBannersEnabled,
          blockingEnabled: flags.isCommunityUserBlockingEnabled,
          reportingEnabled: flags.isCommunityReportingEnabled,
          onEditProfile: () => showEditProfileDialog(
            context,
            identifier: widget.identifier,
            initialProfile: profile,
          ),
          onEditAvatar: () async {
            await AvatarPickerDialog.show(context);
            if (!mounted) return;
            await ref
                .read(userProfileControllerProvider(widget.identifier).notifier)
                .load(silent: true);
          },
          onEditBanner: () => showEditProfileDialog(
            context,
            identifier: widget.identifier,
            initialProfile: profile,
          ),
          onCreatePost: flags.isCommunityPostsEnabled
              ? () => context.push('${AppRoutes.postEditor}?type=social')
              : null,
          onToggleFollow: () => _handleToggleFollow(profile),
          onToggleBlock: () => _handleToggleBlock(profile),
          onReportUser: () => showCommunityReportSheet(
            context,
            ref,
            targetType: 'user',
            targetId: '${profile.id}',
            targetTitle: '@${profile.username}',
            activeRoute: AppRoutes.userProfileRoute(profile.username),
          ),
          onCopyProfileLink: () => _copyProfileLink(profile),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.sm,
            AppSpacing.md,
            AppSpacing.md,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Display Name + Verified + Staff Badges
              Wrap(
                spacing: 6,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    profile.effectiveDisplayName,
                    key: const Key('profile_display_name'),
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w900,
                      letterSpacing: -0.4,
                    ),
                  ),
                  if (profile.isVerified)
                    Icon(Symbols.verified, size: 20, color: accent, fill: 1),
                  if (profile.isStaffRole)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Symbols.shield_person, size: 12, color: accent),
                          const SizedBox(width: 3),
                          Text(
                            profile.role.toUpperCase(),
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              color: accent,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 2),
              Wrap(
                spacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    '@${profile.username}',
                    key: const Key('profile_username_handle'),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: cs.onSurfaceVariant,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  if (profile.followsViewer && !isRestricted)
                    Container(
                      key: const Key('profile_follows_you_badge'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: cs.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Text(
                        'Follows you',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ),
                ],
              ),

              // Bio with interactive @mentions, #tags & URLs
              if (!isRestricted &&
                  profile.bio != null &&
                  profile.bio!.trim().isNotEmpty) ...[
                const SizedBox(height: AppSpacing.sm + 2),
                _ProfileBioRichText(
                  bio: profile.bio!.trim(),
                  accentColor: accent,
                  onMentionTap: (handle) => GuardedNavigation.openUserProfile(
                    context,
                    ref,
                    identifier: handle,
                  ),
                  onTagTap: (tag) {
                    setState(() {
                      _selectedTab = 'posts';
                      _searchExpanded = true;
                      _searchCtrl.text = '#$tag';
                      _searchQuery = '#$tag';
                      _tabPage = 1;
                    });
                  },
                ),
              ],

              // Metadata Row (Location, Website, Joined Date)
              if (!isRestricted) ...[
                const SizedBox(height: AppSpacing.sm + 2),
                Wrap(
                  spacing: 14,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (profile.location != null &&
                        profile.location!.trim().isNotEmpty)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Symbols.location_on,
                            size: 15,
                            color: cs.onSurfaceVariant,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            profile.location!.trim(),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    if (profile.websiteUrl != null &&
                        profile.websiteUrl!.trim().isNotEmpty)
                      InkWell(
                        borderRadius: BorderRadius.circular(4),
                        onTap: () => safeLaunchExternalUrl(
                          profile.websiteUrl!.trim(),
                          context: context,
                          failureMessage: 'Could not open website safely.',
                          uriValidator: (u) =>
                              (u.scheme == 'http' || u.scheme == 'https') &&
                              u.host.isNotEmpty,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Symbols.link, size: 15, color: accent),
                            const SizedBox(width: 4),
                            Text(
                              _websiteDisplayLabel(profile.websiteUrl!),
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: accent,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (profile.joinedAt != null)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Symbols.calendar_month,
                            size: 15,
                            color: cs.onSurfaceVariant,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            _formatJoinedMonthYear(profile.joinedAt),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                  ],
                ),

                // Stats Counters Row (Following / Followers / Posts)
                const SizedBox(height: AppSpacing.md),
                Wrap(
                  spacing: 16,
                  runSpacing: 6,
                  children: [
                    _StatCounterLink(
                      key: const Key('profile_following_stat'),
                      count: profile.followingCount,
                      label: 'Following',
                      onTap: () => showProfileConnectionsDialog(
                        context,
                        identifier: profile.username,
                        displayName: profile.effectiveDisplayName,
                        initialTab: 'following',
                      ),
                    ),
                    _StatCounterLink(
                      key: const Key('profile_followers_stat'),
                      count: profile.followersCount,
                      label: 'Followers',
                      onTap: () => showProfileConnectionsDialog(
                        context,
                        identifier: profile.username,
                        displayName: profile.effectiveDisplayName,
                        initialTab: 'followers',
                      ),
                    ),
                    _StatCounterLink(
                      count: profile.postsCount,
                      label: 'Posts',
                      onTap: () => setState(() {
                        _selectedTab = 'posts';
                        _tabPage = 1;
                      }),
                    ),
                  ],
                ),

                // Mutual Followers Preview Stack
                if (profile.mutualFollowersCount > 0 &&
                    profile.mutualFollowers.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.sm + 2),
                  InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => showProfileConnectionsDialog(
                      context,
                      identifier: profile.username,
                      displayName: profile.effectiveDisplayName,
                      initialTab: 'mutuals',
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: [
                          SizedBox(
                            height: 22,
                            width: 14.0 * profile.mutualFollowers.length + 10,
                            child: Stack(
                              children: [
                                for (int i = 0;
                                    i < profile.mutualFollowers.length;
                                    i++)
                                  Positioned(
                                    left: i * 14.0,
                                    child: Container(
                                      width: 22,
                                      height: 22,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: cs.surface,
                                          width: 1.5,
                                        ),
                                        color: accent.withValues(alpha: 0.2),
                                      ),
                                      child: ClipOval(
                                        child: profile.mutualFollowers[i]
                                                        .avatarUrl !=
                                                    null &&
                                                profile.mutualFollowers[i]
                                                    .avatarUrl!.isNotEmpty
                                            ? AniNetworkImage(
                                                imageUrl: profile
                                                    .mutualFollowers[i]
                                                    .avatarUrl!,
                                                width: 22,
                                                height: 22,
                                                fit: BoxFit.cover,
                                              )
                                            : Center(
                                                child: Text(
                                                  profile.mutualFollowers[i]
                                                          .username[0]
                                                      .toUpperCase(),
                                                  style: TextStyle(
                                                    fontSize: 9,
                                                    fontWeight: FontWeight.w800,
                                                    color: accent,
                                                  ),
                                                ),
                                              ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              _buildMutualSummaryText(profile),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: cs.onSurfaceVariant,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ],
          ),
        ),
      ],
    );
  }

  String _buildMutualSummaryText(FullUserProfileModel profile) {
    final names = profile.mutualFollowers
        .map((m) => m.effectiveDisplayName)
        .toList();
    final extra = profile.mutualFollowersCount - names.length;
    if (names.length == 1 && extra <= 0) {
      return 'Followed by ${names[0]}';
    }
    if (extra > 0) {
      return 'Followed by ${names.join(', ')} and $extra other${extra == 1 ? '' : 's'} you follow';
    }
    return 'Followed by ${names.join(' and ')}';
  }

  Widget _buildBlockedGate(BuildContext context, FullUserProfileModel profile) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final blockedByViewer = profile.viewerBlocked;

    return Padding(
      padding: const EdgeInsets.all(AppSpacing.xl),
      child: GlassContainer(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          children: [
            Icon(Symbols.block, size: 44, color: cs.onSurfaceVariant),
            const SizedBox(height: AppSpacing.sm),
            Text(
              blockedByViewer
                  ? 'You blocked @${profile.username}'
                  : 'Profile activity unavailable',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 6),
            Text(
              blockedByViewer
                  ? 'Posts, replies, and follower interactions are hidden while you block this account.'
                  : 'You do not have access to view @${profile.username}\'s posts or connections.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: cs.onSurfaceVariant,
              ),
            ),
            if (blockedByViewer) ...[
              const SizedBox(height: AppSpacing.md),
              AniButton.outline(
                label: 'Unblock @${profile.username}',
                icon: Symbols.check_circle,
                onPressed: () => _handleToggleBlock(profile),
              ),
            ],
          ],
        ),
      ),
    );
  }

  List<Widget> _buildActiveTabSlivers(
    BuildContext context,
    FullUserProfileModel profile,
  ) {
    final query = (
      identifier: profile.username,
      tab: _selectedTab,
      query: _searchQuery,
      page: _tabPage,
    );
    final tabAsync = ref.watch(userProfileTabProvider(query));

    return tabAsync.when(
      loading: () => [
        const SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.all(40),
            child: Center(child: CircularProgressIndicator()),
          ),
        ),
      ],
      error: (err, _) => [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: ErrorStateWidget.fromError(
              error: err,
              compact: true,
              subject: 'profile $_selectedTab',
              onRetry: () => ref.invalidate(userProfileTabProvider(query)),
            ),
          ),
        ),
      ],
      data: (tabData) {
        if (tabData.isPrivate && _selectedTab != 'anime') {
          return [
            SliverToBoxAdapter(
              child: _buildPrivacyEmptyNotice(
                context,
                title: 'Likes are private',
                message: tabData.privacyMessage ??
                    'This user has chosen to keep their liked posts private.',
                icon: Symbols.lock,
              ),
            ),
          ];
        }

        switch (_selectedTab) {
          case 'posts':
            return _buildPostsSlivers(context, profile, tabData);
          case 'replies':
            return _buildRepliesSlivers(context, tabData);
          case 'media':
            return _buildMediaSlivers(context, tabData);
          case 'likes':
            return _buildLikesSlivers(context, profile, tabData);
          case 'anime':
            return _buildAnimeAndListsSlivers(context, profile, tabData);
          default:
            return const [];
        }
      },
    );
  }

  Widget _buildPrivacyEmptyNotice(
    BuildContext context, {
    required String title,
    required String message,
    required IconData icon,
  }) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: GlassContainer(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          children: [
            Icon(icon, size: 38, color: cs.onSurfaceVariant),
            const SizedBox(height: 10),
            Text(
              title,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: cs.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildPostsSlivers(
    BuildContext context,
    FullUserProfileModel profile,
    ProfileTabPageModel tabData,
  ) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final showPinned = _selectedTab == 'posts' &&
        _tabPage == 1 &&
        _searchQuery.isEmpty &&
        profile.pinnedPost != null;

    final timelinePosts = showPinned
        ? tabData.posts
            .where((p) => p.id != profile.pinnedPost!.id)
            .toList()
        : tabData.posts;

    if (!showPinned && timelinePosts.isEmpty) {
      return [
        SliverToBoxAdapter(
          child: _buildPrivacyEmptyNotice(
            context,
            title: _searchQuery.isNotEmpty
                ? 'No matching posts'
                : 'No posts yet',
            message: _searchQuery.isNotEmpty
                ? 'Try a different keyword or clear the post filter.'
                : '@${profile.username} hasn\'t published any posts yet.',
            icon: Symbols.article,
          ),
        ),
      ];
    }

    return [
      if (showPinned)
        SliverToBoxAdapter(
          child: Column(
            key: const Key('pinned_post_section'),
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  AppSpacing.sm,
                  AppSpacing.md,
                  0,
                ),
                child: Row(
                  children: [
                    Icon(
                      Symbols.push_pin,
                      size: 14,
                      color: cs.onSurfaceVariant,
                      fill: 1,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Pinned',
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              FeedPostCard(
                post: profile.pinnedPost!,
                showPinToProfileAction: profile.isSelf,
                isPinnedToProfile: true,
                onPinToProfile: () =>
                    _handlePinPost(profile, profile.pinnedPost!.id),
              ),
            ],
          ),
        ),
      SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        sliver: SliverList.separated(
          itemCount: timelinePosts.length,
          separatorBuilder: (_, _) => const SizedBox(height: 10),
          itemBuilder: (_, idx) {
            final post = timelinePosts[idx];
            return FeedPostCard(
              post: post,
              showPinToProfileAction: profile.isSelf,
              isPinnedToProfile: profile.pinnedPostId == post.id,
              onPinToProfile: () => _handlePinPost(profile, post.id),
            );
          },
        ),
      ),
      if (tabData.hasNext || _tabPage > 1)
        SliverToBoxAdapter(
          child: _buildPaginationBar(tabData.hasNext),
        ),
    ];
  }

  String _formatRelativeAgo(DateTime dt) {
    final local = dt.toLocal();
    final diff = DateTime.now().difference(local);
    if (diff.inSeconds < 60) return 'now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m';
    if (diff.inHours < 24) return '${diff.inHours}h';
    if (diff.inDays < 7) return '${diff.inDays}d';
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return '${local.day} ${months[local.month - 1]}';
  }

  List<Widget> _buildRepliesSlivers(
    BuildContext context,
    ProfileTabPageModel tabData,
  ) {
    if (tabData.replies.isEmpty) {
      return [
        SliverToBoxAdapter(
          child: _buildPrivacyEmptyNotice(
            context,
            title: 'No replies yet',
            message: 'Comments and thread replies will appear here.',
            icon: Symbols.chat_bubble,
          ),
        ),
      ];
    }

    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return [
      SliverList.separated(
        itemCount: tabData.replies.length,
        separatorBuilder: (_, _) => const Divider(height: 1),
        itemBuilder: (_, idx) {
          final r = tabData.replies[idx];
          return InkWell(
            onTap: () => GuardedNavigation.openPostDetail(
              context,
              ref,
              postId: r.postId,
            ),
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Symbols.reply, size: 15, color: cs.primary),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Replying to @${r.postAuthorUsername ?? 'creator'}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: cs.onSurfaceVariant,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Text(
                        '${_formatRelativeAgo(r.createdAt)} · ${r.likesCount} likes',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                  if (r.postTitle != null || r.postExcerpt != null) ...[
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: cs.surfaceContainerHighest.withValues(alpha: 0.42),
                        borderRadius: BorderRadius.circular(10),
                        border: Border(
                          left: BorderSide(color: cs.primary, width: 3),
                        ),
                      ),
                      child: Text(
                        (r.postTitle?.isNotEmpty == true
                                ? r.postTitle!
                                : r.postExcerpt) ??
                            '',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                  if (r.body.trim().isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(r.body, style: theme.textTheme.bodyMedium),
                  ],
                  if (r.mediaUrl != null && r.mediaUrl!.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: AniNetworkImage(
                        imageUrl: r.mediaUrl!,
                        height: 140,
                        fit: BoxFit.cover,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
      if (tabData.hasNext || _tabPage > 1)
        SliverToBoxAdapter(child: _buildPaginationBar(tabData.hasNext)),
    ];
  }

  List<Widget> _buildMediaSlivers(
    BuildContext context,
    ProfileTabPageModel tabData,
  ) {
    if (tabData.mediaItems.isEmpty) {
      return [
        SliverToBoxAdapter(
          child: _buildPrivacyEmptyNotice(
            context,
            title: 'No media shared yet',
            message: 'Photos, GIFs, and videos posted by this creator will show here.',
            icon: Symbols.photo_library,
          ),
        ),
      ];
    }

    final cs = Theme.of(context).colorScheme;
    final items = tabData.mediaItems;

    return [
      SliverPadding(
        padding: const EdgeInsets.all(AppSpacing.sm),
        sliver: SliverGrid(
          delegate: SliverChildBuilderDelegate(
            (_, idx) {
              final item = items[idx];
              final isPlayable =
                  item.mediaKind == 'video' || item.mediaKind == 'youtube';
              return InkWell(
                onTap: () {
                  if (isPlayable) {
                    GuardedNavigation.openPostDetail(
                      context,
                      ref,
                      postId: item.postId,
                    );
                  } else {
                    final imageSlides = items
                        .where((m) => m.mediaKind == 'image' || m.mediaKind == 'gif')
                        .map(
                          (m) => PostMediaSlide(
                            id: m.blockId,
                            kind: m.mediaKind,
                            url: m.url,
                            caption: m.caption,
                          ),
                        )
                        .toList();
                    final startIdx = imageSlides
                        .indexWhere((s) => s.url == item.url)
                        .clamp(0, imageSlides.length - 1);
                    if (imageSlides.isNotEmpty) {
                      showPostMediaLightbox(
                        context,
                        slides: imageSlides,
                        initialIndex: startIdx,
                      );
                    }
                  }
                },
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Container(
                        color: cs.surfaceContainerHighest,
                        child: AniNetworkImage(
                          imageUrl: item.thumbnailUrl ?? item.url,
                          fit: BoxFit.cover,
                        ),
                      ),
                      if (isPlayable)
                        Positioned(
                          right: 6,
                          top: 6,
                          child: Container(
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.68),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Symbols.play_arrow,
                              size: 16,
                              color: Colors.white,
                              fill: 1,
                            ),
                          ),
                        )
                      else if (item.mediaKind == 'gif')
                        Positioned(
                          left: 6,
                          bottom: 6,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.72),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: const Text(
                              'GIF',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ),
                      if (item.galleryCount > 1)
                        Positioned(
                          right: 6,
                          bottom: 6,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.72),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Symbols.filter_none,
                                  size: 11,
                                  color: Colors.white,
                                ),
                                const SizedBox(width: 3),
                                Text(
                                  '${item.galleryCount}',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
            childCount: items.length,
          ),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            mainAxisSpacing: 6,
            crossAxisSpacing: 6,
          ),
        ),
      ),
      if (tabData.hasNext || _tabPage > 1)
        SliverToBoxAdapter(child: _buildPaginationBar(tabData.hasNext)),
    ];
  }

  List<Widget> _buildLikesSlivers(
    BuildContext context,
    FullUserProfileModel profile,
    ProfileTabPageModel tabData,
  ) {
    if (tabData.posts.isEmpty) {
      return [
        SliverToBoxAdapter(
          child: _buildPrivacyEmptyNotice(
            context,
            title: 'No liked posts yet',
            message: '@${profile.username} hasn\'t liked any public posts yet.',
            icon: Symbols.favorite,
          ),
        ),
      ];
    }
    return [
      SliverList.builder(
        itemCount: tabData.posts.length,
        itemBuilder: (_, idx) => FeedPostCard(post: tabData.posts[idx]),
      ),
      if (tabData.hasNext || _tabPage > 1)
        SliverToBoxAdapter(child: _buildPaginationBar(tabData.hasNext)),
    ];
  }

  List<Widget> _buildAnimeAndListsSlivers(
    BuildContext context,
    FullUserProfileModel profile,
    ProfileTabPageModel tabData,
  ) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final hasAnime = tabData.animeItems.isNotEmpty;
    final hasTiers = tabData.tierLists.isNotEmpty;

    if (!hasAnime && !hasTiers && !tabData.isPrivate) {
      return [
        SliverToBoxAdapter(
          child: _buildPrivacyEmptyNotice(
            context,
            title: 'No anime or tier lists yet',
            message: 'Public anime watchlist favorites and tier lists appear here.',
            icon: Symbols.video_library,
          ),
        ),
      ];
    }

    return [
      if (tabData.isPrivate)
        SliverToBoxAdapter(
          child: _buildPrivacyEmptyNotice(
            context,
            title: 'Watchlist highlights are private',
            message: tabData.privacyMessage ??
                'This user keeps their personal anime watchlist private.',
            icon: Symbols.lock,
          ),
        )
      else if (hasAnime) ...[
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.md,
              AppSpacing.md,
              AppSpacing.sm,
            ),
            child: Text(
              'Top Watchlist Highlights',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
          sliver: SliverList.separated(
            itemCount: tabData.animeItems.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (_, idx) {
              final item = tabData.animeItems[idx];
              return GlassContainer(
                padding: const EdgeInsets.all(10),
                child: InkWell(
                  borderRadius: AniSurfaceStyle.panelBorderRadiusOf(context),
                  onTap: () => GuardedNavigation.openAnimeDetail(
                    context,
                    ref,
                    animeId: item.animeId,
                  ),
                  child: Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: item.coverUrl != null
                            ? AniNetworkImage(
                                imageUrl: item.coverUrl!,
                                width: 48,
                                height: 68,
                                fit: BoxFit.cover,
                              )
                            : Container(
                                width: 48,
                                height: 68,
                                color: cs.surfaceContainerHighest,
                                child: const Icon(Symbols.movie),
                              ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.displayTitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Wrap(
                              spacing: 8,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: cs.primary.withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(5),
                                  ),
                                  child: Text(
                                    item.status,
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                      color: cs.primary,
                                    ),
                                  ),
                                ),
                                Text(
                                  item.episodes != null
                                      ? '${item.progress} / ${item.episodes} eps'
                                      : '${item.progress} eps',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: cs.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      if (item.score != null && item.score! > 0)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: cs.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Symbols.analytics, size: 13, color: cs.primary),
                              const SizedBox(width: 4),
                              Text(
                                item.score!.toStringAsFixed(1),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
      if (hasTiers) ...[
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.lg,
              AppSpacing.md,
              AppSpacing.sm,
            ),
            child: Text(
              'Public Tier Lists (${tabData.tierLists.length})',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
          sliver: SliverList.separated(
            itemCount: tabData.tierLists.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (_, idx) =>
                _TierListCompactCard(tierList: tabData.tierLists[idx]),
          ),
        ),
      ],
      if (tabData.hasNext || _tabPage > 1)
        SliverToBoxAdapter(child: _buildPaginationBar(tabData.hasNext)),
    ];
  }

  Widget _buildPaginationBar(bool hasNext) {
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (_tabPage > 1)
            AniButton.outline(
              size: AniButtonSize.small,
              label: 'Previous',
              onPressed: () => setState(() => _tabPage -= 1),
            ),
          if (_tabPage > 1 && hasNext) const SizedBox(width: 12),
          if (hasNext)
            AniButton.tonal(
              size: AniButtonSize.small,
              label: 'Next page',
              onPressed: () => setState(() => _tabPage += 1),
            ),
        ],
      ),
    );
  }
}

class _StatCounterLink extends StatelessWidget {
  final int count;
  final String label;
  final VoidCallback onTap;

  const _StatCounterLink({
    super.key,
    required this.count,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(6),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
        child: RichText(
          text: TextSpan(
            style: theme.textTheme.bodyMedium,
            children: [
              TextSpan(
                text: _formatCompactCount(count),
                style: TextStyle(
                  fontWeight: FontWeight.w900,
                  color: cs.onSurface,
                ),
              ),
              TextSpan(
                text: ' $label',
                style: TextStyle(color: cs.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProfileTabBarDelegate extends SliverPersistentHeaderDelegate {
  final String selectedTab;
  final Color accentColor;
  final ValueChanged<String> onSelectTab;

  const _ProfileTabBarDelegate({
    required this.selectedTab,
    required this.accentColor,
    required this.onSelectTab,
  });

  @override
  double get minExtent => 48;

  @override
  double get maxExtent => 48;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Container(
      height: 48,
      decoration: BoxDecoration(
        color: cs.surface.withValues(alpha: 0.96),
        border: Border(
          bottom: BorderSide(
            color: cs.outlineVariant.withValues(alpha: 0.28),
          ),
        ),
      ),
      child: Row(
        children: _kProfileTabs.map((tab) {
          final isSelected = selectedTab == tab.id;
          final l10n = context.l10n;
          final tabLabel = switch (tab.id) {
            'posts' => l10n.profileTabPosts,
            'replies' => l10n.profileTabReplies,
            'media' => l10n.profileTabMedia,
            'likes' => l10n.profileTabLikes,
            'anime' => l10n.profileTabAnimeLists,
            _ => tab.label,
          };
          return Expanded(
            child: InkWell(
              key: Key('profile_tab_${tab.id}'),
              onTap: () => onSelectTab(tab.id),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Expanded(
                    child: Center(
                      child: Text(
                        tabLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontWeight:
                              isSelected ? FontWeight.w800 : FontWeight.w600,
                          color: isSelected
                              ? cs.onSurface
                              : cs.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    height: 3,
                    width: isSelected ? 42 : 0,
                    decoration: BoxDecoration(
                      color: accentColor,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ],
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  @override
  bool shouldRebuild(covariant _ProfileTabBarDelegate oldDelegate) =>
      oldDelegate.selectedTab != selectedTab ||
      oldDelegate.accentColor != accentColor;
}

class _ProfileBioRichText extends StatefulWidget {
  final String bio;
  final Color accentColor;
  final ValueChanged<String> onMentionTap;
  final ValueChanged<String> onTagTap;

  const _ProfileBioRichText({
    required this.bio,
    required this.accentColor,
    required this.onMentionTap,
    required this.onTagTap,
  });

  @override
  State<_ProfileBioRichText> createState() => _ProfileBioRichTextState();
}

class _ProfileBioRichTextState extends State<_ProfileBioRichText> {
  final List<TapGestureRecognizer> _recognizers = [];

  @override
  void dispose() {
    _clearRecognizers();
    super.dispose();
  }

  void _clearRecognizers() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
  }

  @override
  Widget build(BuildContext context) {
    _clearRecognizers();
    final theme = Theme.of(context);
    final baseStyle = theme.textTheme.bodyMedium?.copyWith(height: 1.4);
    final linkStyle = baseStyle?.copyWith(
      color: widget.accentColor,
      fontWeight: FontWeight.w600,
    );

    final tokenRe = RegExp(
      r'(@[A-Za-z0-9_.-]{2,32}|#[A-Za-z0-9_]{2,32}|https?://[^\s<>"\)]+)',
    );
    final spans = <InlineSpan>[];
    int lastEnd = 0;

    for (final m in tokenRe.allMatches(widget.bio)) {
      if (m.start > lastEnd) {
        spans.add(TextSpan(text: widget.bio.substring(lastEnd, m.start)));
      }
      final token = m.group(0)!;
      final rec = TapGestureRecognizer();
      _recognizers.add(rec);

      if (token.startsWith('@')) {
        rec.onTap = () => widget.onMentionTap(token.substring(1));
      } else if (token.startsWith('#')) {
        rec.onTap = () => widget.onTagTap(token.substring(1));
      } else {
        rec.onTap = () => safeLaunchExternalUrl(
              token,
              context: context,
              failureMessage: 'Could not open link safely.',
              uriValidator: (u) =>
                  (u.scheme == 'http' || u.scheme == 'https') &&
                  u.host.isNotEmpty,
            );
      }

      spans.add(
        TextSpan(
          text: token,
          style: linkStyle,
          recognizer: rec,
        ),
      );
      lastEnd = m.end;
    }

    if (lastEnd < widget.bio.length) {
      spans.add(TextSpan(text: widget.bio.substring(lastEnd)));
    }

    return SelectableText.rich(
      TextSpan(style: baseStyle, children: spans),
    );
  }
}

class _TierListCompactCard extends ConsumerWidget {
  final CommunityTierListModel tierList;

  const _TierListCompactCard({required this.tierList});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final previewCovers = <String>[];
    for (final row in tierList.rows) {
      for (final a in row.animes) {
        final c = a.coverImageLarge ?? a.coverImageMedium;
        if (c != null && c.isNotEmpty && previewCovers.length < 4) {
          previewCovers.add(c);
        }
      }
    }

    return GlassContainer(
      padding: const EdgeInsets.all(12),
      child: InkWell(
        onTap: () => context.push(AppRoutes.tierList),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Symbols.leaderboard, size: 17, color: cs.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    tierList.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                Text(
                  '${tierList.likesCount} likes',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: cs.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            if (tierList.description != null &&
                tierList.description!.trim().isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                tierList.description!,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: cs.onSurfaceVariant,
                ),
              ),
            ],
            if (previewCovers.isNotEmpty) ...[
              const SizedBox(height: 8),
              SizedBox(
                height: 54,
                child: Row(
                  children: previewCovers
                      .map(
                        (url) => Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: AniNetworkImage(
                              imageUrl: url,
                              width: 38,
                              height: 54,
                              fit: BoxFit.cover,
                            ),
                          ),
                        ),
                      )
                      .toList(),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ProfileRightSidebar extends ConsumerWidget {
  final FullUserProfileModel profile;
  final VoidCallback onViewAllMedia;

  const _ProfileRightSidebar({
    required this.profile,
    required this.onViewAllMedia,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final suggestedAsync = ref.watch(suggestedCreatorsProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (profile.recentMediaPreviews.isNotEmpty) ...[
          GlassContainer(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Recent Media',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    TextButton(
                      onPressed: onViewAllMedia,
                      child: const Text('View all'),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: profile.recentMediaPreviews.length.clamp(0, 6),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3,
                    mainAxisSpacing: 4,
                    crossAxisSpacing: 4,
                  ),
                  itemBuilder: (_, idx) {
                    final media = profile.recentMediaPreviews[idx];
                    return InkWell(
                      onTap: onViewAllMedia,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: AniNetworkImage(
                          imageUrl: media.thumbnailUrl ?? media.url,
                          fit: BoxFit.cover,
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
        ],

        GlassContainer(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Symbols.group_add, size: 17, color: cs.primary),
                  const SizedBox(width: 6),
                  Text(
                    'Who to Follow',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              suggestedAsync.when(
                loading: () => const Center(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
                error: (_, _) => Text(
                  'Suggestions unavailable right now.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: cs.onSurfaceVariant,
                  ),
                ),
                data: (items) {
                  if (items.isEmpty) {
                    return Text(
                      'No new creator suggestions.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: cs.onSurfaceVariant,
                      ),
                    );
                  }
                  return Column(
                    children: items.map((c) {
                      return ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        onTap: () => GuardedNavigation.openUserProfile(
                          context,
                          ref,
                          identifier: c.username,
                        ),
                        leading: CircleAvatar(
                          radius: 18,
                          backgroundColor: cs.primary.withValues(alpha: 0.14),
                          child: c.avatarUrl != null && c.avatarUrl!.isNotEmpty
                              ? ClipOval(
                                  child: AniNetworkImage(
                                    imageUrl: c.avatarUrl!,
                                    width: 36,
                                    height: 36,
                                    fit: BoxFit.cover,
                                  ),
                                )
                              : Text(
                                  c.username[0].toUpperCase(),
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
                                c.effectiveDisplayName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                            if (c.isVerified) ...[
                              const SizedBox(width: 4),
                              Icon(
                                Symbols.verified,
                                size: 14,
                                color: cs.primary,
                                fill: 1,
                              ),
                            ],
                          ],
                        ),
                        subtitle: Text(
                          '@${c.username}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                        trailing: Icon(
                          Symbols.chevron_right,
                          size: 18,
                          color: cs.onSurfaceVariant,
                        ),
                      );
                    }).toList(),
                  );
                },
              ),
            ],
          ),
        ),
      ],
    );
  }
}
