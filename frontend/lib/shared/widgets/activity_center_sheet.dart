import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_spacing.dart';
import 'package:anitrack/core/providers/activity_provider.dart';
import 'package:anitrack/core/providers/data_sync_provider.dart';
import 'package:anitrack/core/theme/app_theme.dart';
import 'package:anitrack/shared/design_system/ani_bottom_sheet.dart';
import 'package:anitrack/shared/design_system/ani_button.dart';
import 'package:anitrack/shared/design_system/in_app_notification.dart';

class ActivityCenterSheet extends ConsumerWidget {
  final bool isEmbedded;

  const ActivityCenterSheet({super.key, this.isEmbedded = false});

  static Future<void> show(BuildContext context) {
    return AniBottomSheet.show(
      context: context,
      title: 'Background Activity',
      icon: Symbols.cloud_sync,
      child: const ActivityCenterSheet(),
    );
  }

  String _formatTime(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inSeconds < 5) return 'just now';
    if (diff.inSeconds < 60) return '${diff.inSeconds}s ago';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  }

  String _formatDuration(Duration d) {
    if (d.inMilliseconds < 1000) return '${d.inMilliseconds}ms';
    return '${(d.inMilliseconds / 1000).toStringAsFixed(1)}s';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final allTasks = ref.watch(activityProvider);
    final syncState = ref.watch(dataSyncProvider);
    final activeTasks = allTasks.where((t) => t.isRunning).toList();
    final recentTasks = allTasks.where((t) => !t.isRunning).toList();

    return Padding(
      padding: isEmbedded
          ? EdgeInsets.zero
          : const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.sm, AppSpacing.lg, AppSpacing.xl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header Row
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: colorScheme.primary.withValues(alpha: 0.12),
                  borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(context, compact: true),
                  border: Border.all(color: colorScheme.primary.withValues(alpha: 0.25)),
                ),
                child: Icon(
                  activeTasks.isNotEmpty ? Symbols.sync : Symbols.cloud_sync,
                  size: 20,
                  color: colorScheme.primary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Background Activity Center',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      activeTasks.isNotEmpty
                          ? '${activeTasks.length} background pipeline${activeTasks.length > 1 ? 's' : ''} running'
                          : 'All services up to date',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              if (activeTasks.isNotEmpty) ...[
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: colorScheme.primary.withValues(alpha: 0.15),
                    borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                    border: Border.all(color: colorScheme.primary.withValues(alpha: 0.3)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 10,
                        height: 10,
                        child: CircularProgressIndicator(
                          strokeWidth: 1.6,
                          color: colorScheme.primary,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Active',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: colorScheme.primary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 18),

          // Active Tasks Section
          if (activeTasks.isNotEmpty) ...[
            Text(
              'Running Tasks',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.bold,
                color: colorScheme.onSurfaceVariant,
                letterSpacing: 0.3,
              ),
            ),
            const SizedBox(height: 8),
            ...activeTasks.map((task) {
              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: colorScheme.primary.withValues(alpha: 0.06),
                  borderRadius: AniSurfaceStyle.panelBorderRadiusOf(context),
                  border: Border.all(color: colorScheme.primary.withValues(alpha: 0.25)),
                ),
                child: Row(
                  children: [
                    SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: colorScheme.primary,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            task.title,
                            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            task.description,
                            style: TextStyle(fontSize: 11.5, color: colorScheme.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            }),
            const SizedBox(height: 12),
          ],

          // Recent Activity Log
          Text(
            'Recent Operations',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.bold,
              color: colorScheme.onSurfaceVariant,
              letterSpacing: 0.3,
            ),
          ),
          const SizedBox(height: 8),

          if (recentTasks.isEmpty && activeTasks.isEmpty) ...[
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
                borderRadius: AniSurfaceStyle.panelBorderRadiusOf(context),
                border: Border.all(color: colorScheme.outlineVariant.withValues(alpha: 0.5)),
              ),
              child: Center(
                child: Text(
                  'No background tasks have run yet.',
                  style: TextStyle(fontSize: 12, color: colorScheme.onSurfaceVariant),
                ),
              ),
            ),
          ] else ...[
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 220),
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: recentTasks.length,
                separatorBuilder: (context, _) => const SizedBox(height: 6),
                itemBuilder: (context, index) {
                  final task = recentTasks[index];
                  final isError = task.status == ActivityStatus.error;

                  return Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.25),
                      borderRadius: AniSurfaceStyle.panelBorderRadiusOf(context),
                      border: Border.all(
                        color: isError
                            ? colorScheme.error.withValues(alpha: 0.3)
                            : colorScheme.outlineVariant.withValues(alpha: 0.4),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          isError ? Symbols.error : Symbols.check_circle,
                          size: 16,
                          color: isError ? colorScheme.error : colorScheme.primary,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    task.title,
                                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12),
                                  ),
                                  Text(
                                    _formatTime(task.completedAt ?? task.startedAt),
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      color: colorScheme.onSurfaceVariant.withValues(alpha: 0.8),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Text(
                                      task.description,
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: isError ? colorScheme.error : colorScheme.onSurfaceVariant,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  if (task.completedAt != null) ...[
                                    const SizedBox(width: 8),
                                    Text(
                                      _formatDuration(task.duration),
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w500,
                                        color: colorScheme.onSurfaceVariant.withValues(alpha: 0.7),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
          const SizedBox(height: 18),

          // Actions Row
          Row(
            children: [
              Expanded(
                child: AniButton.primary(
                  label: syncState.isSyncing ? 'Syncing...' : 'Sync Cloud Now',
                  icon: Symbols.sync,
                  isLoading: syncState.isSyncing,
                  onPressed: syncState.isSyncing
                      ? null
                      : () async {
                          InAppNotification.refreshing(context, 'Checking server timestamps...');
                          final updated = await ref
                              .read(dataSyncProvider.notifier)
                              .checkAndSync(reason: 'manual_activity_center', force: true);
                          if (context.mounted) {
                            if (updated) {
                              InAppNotification.success(context, 'Data refreshed from cloud');
                            } else {
                              InAppNotification.info(context, 'Catalog is already up to date');
                            }
                          }
                        },
                ),
              ),
              if (recentTasks.isNotEmpty) ...[
                const SizedBox(width: 10),
                AniButton.outline(
                  label: 'Clear',
                  icon: Symbols.delete_sweep,
                  onPressed: () {
                    ref.read(activityProvider.notifier).clearHistory();
                  },
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
