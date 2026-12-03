import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/features/admin/providers/admin_provider.dart';
import 'package:anitrack/features/admin/widgets/admin_icons.dart';
import 'package:anitrack/features/admin/widgets/admin_ui.dart';
import 'package:anitrack/features/auth/models/user_model.dart';
import 'package:anitrack/features/community/screens/post_editor_screen.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/error_state.dart';
import 'package:anitrack/shared/widgets/loading_shimmer.dart';

class AdminPostsPanel extends ConsumerStatefulWidget {
  final UserModel currentUser;

  const AdminPostsPanel({super.key, required this.currentUser});

  @override
  ConsumerState<AdminPostsPanel> createState() => _AdminPostsPanelState();
}

class _AdminPostsPanelState extends ConsumerState<AdminPostsPanel> {
  String _postType = 'news';
  String _status = 'all';
  final TextEditingController _searchCtrl = TextEditingController();
  String _query = '';
  int _page = 1;
  final Set<int> _selectedIds = <int>{};

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = AdminPalette.of(context);
    final canModerate = widget.currentUser.canModerate;
    final postsAsync = ref.watch(
      adminPostsProvider((postType: _postType, status: _status, q: _query, page: _page)),
    );

    const statuses = [
      ('all', 'All'),
      ('published', 'Published'),
      ('pending_review', 'Pending Review'),
      ('draft', 'Draft'),
      ('rejected', 'Rejected'),
    ];

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AdminPageHeader(
            title: 'Feed & Post Studio',
            subtitle: 'Moderate community submissions, review pending news drafts, and publish editorial posts.',
            icon: AdminIconKind.posts,
            actions: [
              AdminActionButton(
                label: 'Refresh',
                icon: AdminIconKind.refresh,
                onPressed: () => ref.invalidate(adminPostsProvider),
              ),
              if (widget.currentUser.canPublishPosts)
                AdminActionButton(
                  label: 'Compose Post',
                  icon: AdminIconKind.plus,
                  isPrimary: true,
                  onPressed: () {
                    Navigator.of(context)
                        .push(
                          MaterialPageRoute(
                            builder: (_) => PostEditorScreen(initialPostType: _postType),
                          ),
                        )
                        .then((_) => ref.invalidate(adminPostsProvider));
                  },
                ),
            ],
          ),
          const SizedBox(height: 14),

          AdminCard(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LayoutBuilder(
                  builder: (context, constraints) {
                    final narrow = constraints.maxWidth < 680;
                    final typeSwitch = AdminSubTabBar<String>(
                      value: _postType,
                      items: const [
                        AdminSubTabItem(value: 'news', label: 'News Feed'),
                        AdminSubTabItem(value: 'social', label: 'Social Posts'),
                      ],
                      onChanged: (v) => setState(() {
                        _postType = v;
                        _page = 1;
                        _selectedIds.clear();
                      }),
                    );
                    final search = AdminSearchInput(
                      controller: _searchCtrl,
                      hintText: 'Search post title or author...',
                      onSubmitted: (v) => setState(() {
                        _query = v.trim();
                        _page = 1;
                      }),
                      onClear: () => setState(() {
                        _query = '';
                        _page = 1;
                      }),
                    );
                    if (narrow) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [typeSwitch, const SizedBox(height: 10), search],
                      );
                    }
                    return Row(
                      children: [
                        typeSwitch,
                        const SizedBox(width: 12),
                        Expanded(child: search),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 10),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: statuses.map((s) {
                      final active = _status == s.$1;
                      return Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: InkWell(
                          onTap: () => setState(() {
                            _status = s.$1;
                            _page = 1;
                          }),
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: active ? p.brandSoft : Colors.transparent,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: active ? p.brandBorder : p.border),
                            ),
                            child: Text(
                              s.$2,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                                color: active ? p.brand : p.textSecondary,
                              ),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          if (canModerate && _selectedIds.isNotEmpty) ...[
            AdminCard(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              borderColor: p.brandBorder,
              backgroundColor: p.brandSoft,
              child: Row(
                children: [
                  Text(
                    '${_selectedIds.length} post(s) selected',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: p.textPrimary),
                  ),
                  const Spacer(),
                  AdminActionButton(
                    label: 'Clear',
                    onPressed: () => setState(() => _selectedIds.clear()),
                  ),
                  const SizedBox(width: 8),
                  AdminActionButton(
                    label: 'Bulk Delete',
                    icon: AdminIconKind.trash,
                    isPrimary: true,
                    isDestructive: true,
                    onPressed: () async {
                      final ok = await ref
                          .read(adminActionsProvider.notifier)
                          .bulkDeleteCommunityPosts(_selectedIds.toList());
                      if (!context.mounted) return;
                      if (ok) {
                        setState(() => _selectedIds.clear());
                        AniToast.success(context, 'Deleted selected posts');
                      } else {
                        AniToast.error(context, 'Bulk delete failed');
                      }
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
          ],

          Expanded(
            child: postsAsync.when(
              loading: () => const ShimmerAdminListSkeleton(itemCount: 5),
              error: (e, _) => ErrorStateWidget.fromError(
                error: e,
                subject: 'community posts',
                compact: true,
                onRetry: () => ref.invalidate(adminPostsProvider),
              ),
              data: (pageData) {
                if (pageData.items.isEmpty) {
                  return const SingleChildScrollView(
                    child: AdminEmptyState(
                      icon: AdminIconKind.posts,
                      title: 'No Posts Found',
                      message: 'No editorial or community posts match the selected filter.',
                    ),
                  );
                }

                return Column(
                  children: [
                    Expanded(
                      child: ListView.separated(
                        itemCount: pageData.items.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (_, idx) {
                          final post = pageData.items[idx];
                          final selected = _selectedIds.contains(post.id);
                          final statusColor = switch (post.status) {
                            'published' => AdminPalette.emerald,
                            'pending_review' => AdminPalette.amber,
                            'rejected' => AdminPalette.rose,
                            _ => p.textMuted,
                          };
                          return AdminCard(
                            padding: const EdgeInsets.all(12),
                            borderColor: selected ? p.brandBorder : null,
                            child: Row(
                              children: [
                                if (canModerate)
                                  Checkbox(
                                    value: selected,
                                    activeColor: AdminPalette.orange,
                                    onChanged: (_) => setState(() {
                                      if (selected) {
                                        _selectedIds.remove(post.id);
                                      } else {
                                        _selectedIds.add(post.id);
                                      }
                                    }),
                                  ),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Wrap(
                                        spacing: 6,
                                        runSpacing: 4,
                                        crossAxisAlignment: WrapCrossAlignment.center,
                                        children: [
                                          AdminStatusPill(
                                            label: post.status.toUpperCase().replaceAll('_', ' '),
                                            color: statusColor,
                                          ),
                                          AdminStatusPill(label: post.categoryTag, color: AdminPalette.sky),
                                          if (post.isPinned)
                                            const AdminStatusPill(label: 'PINNED', color: AdminPalette.orangeBright),
                                        ],
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        post.title?.isNotEmpty == true ? post.title! : post.excerpt,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w600,
                                          color: p.textPrimary,
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        'By ${post.authorUsername} (${post.authorRole}) · ${post.likesCount} likes · ${post.commentsCount} comments',
                                        style: TextStyle(fontSize: 11.5, color: p.textMuted),
                                      ),
                                    ],
                                  ),
                                ),
                                if (canModerate) ...[
                                  const SizedBox(width: 8),
                                  if (post.status == 'pending_review') ...[
                                    AdminActionButton(
                                      label: 'Approve',
                                      icon: AdminIconKind.checkCircle,
                                      iconColor: AdminPalette.emerald,
                                      onPressed: () async {
                                        final ok = await ref
                                            .read(adminActionsProvider.notifier)
                                            .reviewCommunityPost(post.id, action: 'approve');
                                        if (!context.mounted) return;
                                        if (ok) {
                                          AniToast.success(context, 'Post approved & published');
                                        } else {
                                          AniToast.error(context, 'Approval failed');
                                        }
                                      },
                                    ),
                                    const SizedBox(width: 6),
                                    AdminActionButton(
                                      label: 'Reject',
                                      icon: AdminIconKind.xCircle,
                                      isDestructive: true,
                                      onPressed: () async {
                                        final ok = await ref
                                            .read(adminActionsProvider.notifier)
                                            .reviewCommunityPost(post.id, action: 'reject');
                                        if (!context.mounted) return;
                                        if (ok) {
                                          AniToast.success(context, 'Post rejected');
                                        } else {
                                          AniToast.error(context, 'Rejection failed');
                                        }
                                      },
                                    ),
                                  ],
                                  IconButton(
                                    tooltip: 'Delete Post',
                                    icon: const AdminIcon(AdminIconKind.trash, size: 15, color: AdminPalette.rose),
                                    onPressed: () async {
                                      final confirmed = await AniDialog.confirm(
                                        context: context,
                                        icon: Symbols.delete,
                                        title: 'Delete Post',
                                        message: 'Permanently delete this post?',
                                        confirmLabel: 'Delete',
                                        isDestructive: true,
                                      );
                                      if (!confirmed || !context.mounted) return;
                                      final ok = await ref.read(adminActionsProvider.notifier).deleteCommunityPost(post.id);
                                      if (!context.mounted) return;
                                      if (ok) {
                                        AniToast.success(context, 'Post deleted');
                                      } else {
                                        AniToast.error(context, 'Delete failed');
                                      }
                                    },
                                  ),
                                ],
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 10),
                    AdminCard(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Page ${pageData.page} of ${pageData.totalPages} · ${pageData.total} posts',
                              style: TextStyle(fontSize: 12, color: p.textMuted),
                            ),
                          ),
                          AdminActionButton(
                            label: 'Prev',
                            icon: AdminIconKind.chevronLeft,
                            onPressed: _page > 1 ? () => setState(() => _page--) : null,
                          ),
                          const SizedBox(width: 8),
                          AdminActionButton(
                            label: 'Next',
                            icon: AdminIconKind.chevronRight,
                            onPressed: _page < pageData.totalPages ? () => setState(() => _page++) : null,
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
