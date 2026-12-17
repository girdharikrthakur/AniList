import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_constants.dart';
import 'package:anitrack/core/errors/app_error_handler.dart';
import 'package:anitrack/core/l10n/app_locale.dart';
import 'package:anitrack/core/providers/data_sync_provider.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/core/providers/hive_provider.dart';
import 'package:anitrack/core/providers/user_preferences_provider.dart';
import 'package:anitrack/core/services/data_cache_service.dart';
import 'package:anitrack/core/services/media_cache_manager.dart';
import 'package:anitrack/core/theme/app_colors.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/watchlist/models/watchlist_model.dart';
import 'package:anitrack/features/watchlist/providers/watchlist_provider.dart';
import 'package:anitrack/shared/design_system/design_system.dart';

typedef JsonExportFileSaver = Future<String?> Function({
  required String dialogTitle,
  required String fileName,
  required Uint8List bytes,
});

Future<String?> _defaultJsonExportFileSaver({
  required String dialogTitle,
  required String fileName,
  required Uint8List bytes,
}) {
  return FilePicker.saveFile(
    dialogTitle: dialogTitle,
    fileName: fileName,
    type: FileType.custom,
    allowedExtensions: const ['json'],
    bytes: bytes,
  );
}

Map<String, dynamic> buildWatchlistExportPayload(List<WatchlistEntryModel> items) {
  return {
    'export_date': DateTime.now().toUtc().toIso8601String(),
    'app': 'AniTrack',
    'version': AppConstants.appVersion,
    'total_items': items.length,
    'watchlist': items
        .map(
          (e) => {
            'anime_id': e.animeId,
            'title': e.anime.displayTitle,
            if (e.anime.anilistId != null) 'anilist_id': e.anime.anilistId,
            if (e.anime.malId != null) 'mal_id': e.anime.malId,
            'status': e.status,
            'progress': e.progress,
            'total_rewatches': e.totalRewatches,
            'score': e.score,
            'notes': e.notes,
            'is_private': e.isPrivate,
            if (e.startedAt != null)
              'started_at': e.startedAt!.toUtc().toIso8601String(),
            if (e.completedAt != null)
              'completed_at': e.completedAt!.toUtc().toIso8601String(),
          },
        )
        .toList(),
  };
}

class StorageSettingsSection extends ConsumerStatefulWidget {
  final JsonExportFileSaver? exportFileSaver;

  const StorageSettingsSection({super.key, this.exportFileSaver});

  @override
  ConsumerState<StorageSettingsSection> createState() =>
      _StorageSettingsSectionState();
}

class _StorageSettingsSectionState
    extends ConsumerState<StorageSettingsSection> {
  MediaStorageInspection _mediaUsage = const MediaStorageInspection();
  StructuredCacheUsage _structuredUsage = const StructuredCacheUsage();
  bool _loadingUsage = true;

  @override
  void initState() {
    super.initState();
    Future.microtask(_refreshCacheStats);
  }

  Future<void> _refreshCacheStats() async {
    if (!mounted) return;
    StructuredCacheUsage structured = const StructuredCacheUsage();
    try {
      structured = ref.read(dataCacheServiceProvider).inspectStructuredUsage();
    } catch (_) {}
    final media = await AniMediaCacheManager.instance.inspectImageStorage();
    if (!mounted) return;
    setState(() {
      _structuredUsage = structured;
      _mediaUsage = media;
      _loadingUsage = false;
    });
  }

  static String _formatBytes(int bytes) {
    if (bytes <= 0) return '0.0 MB';
    final mb = bytes / (1024 * 1024);
    if (mb < 0.1) {
      final kb = (bytes / 1024).toStringAsFixed(0);
      return '$kb KB';
    }
    return '${mb.toStringAsFixed(1)} MB';
  }

  static String _formatMaxSizeLabel(int mb) {
    if (mb >= 1024) return '1 GB';
    return '$mb MB';
  }

  static String _formatRelativeTime(DateTime? dt) {
    if (dt == null) return 'Not refreshed yet';
    final diff = DateTime.now().difference(dt);
    if (diff.inSeconds < 15) return 'Just now';
    if (diff.inMinutes < 1) return '${diff.inSeconds}s ago';
    if (diff.inHours < 1) return '${diff.inMinutes}m ago';
    if (diff.inDays < 1) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }

  Future<void> _triggerForceSync(BuildContext context, {bool replayQueueOnly = false}) async {
    final l10n = context.l10n;
    InAppNotification.refreshing(context);
    try {
      await ref.read(userPreferencesProvider.notifier).syncWithServer();
      await ref.read(watchlistProvider.notifier).replayPendingMutations(refreshAfter: false);
      if (!replayQueueOnly) {
        await ref
            .read(dataSyncProvider.notifier)
            .checkAndSync(reason: 'profile_force_sync', force: true);
      }
      await ref.read(watchlistProvider.notifier).fetchWatchlist(force: true);
      await _refreshCacheStats();
      if (!context.mounted) return;
      final latest = ref.read(watchlistProvider);
      if (latest is WatchlistError) {
        InAppNotification.error(context, latest.message);
      } else {
        InAppNotification.success(
          context,
          l10n.storageRefreshedSuccess,
        );
      }
    } catch (e) {
      if (context.mounted) {
        InAppNotification.error(
          context,
          AppErrorFormatter.friendlyMessage(
            e,
            fallbackSubject: 'watchlist sync',
          ),
        );
      }
    }
  }

  Widget _buildCard(BuildContext context, {required List<Widget> children}) {
    return Container(
      decoration: AppSurfaces.cardDecoration(context),
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          children: children,
        ),
      ),
    );
  }

  void _showImportDialog(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    AniDialog.show<void>(
      context: context,
      icon: Symbols.upload_file,
      title: l10n.storageImportTitle,
      subtitle: l10n.storageImportSub,
      maxWidth: 520,
      child: const _ImportWatchlistDialogBody(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final prefs = ref.watch(userPreferencesProvider);
    final osPowerSave = ref.watch(osPowerSaveModeProvider);
    final currentUser = ref.watch(currentUserProvider);
    final isAuthenticated = currentUser != null;
    final watchlistState = ref.watch(watchlistProvider);
    final syncState = ref.watch(dataSyncProvider);
    final pendingOpsCount = ref.watch(offlinePendingCountProvider);
    final allItems = watchlistState is WatchlistLoaded ? watchlistState.data.items : <WatchlistEntryModel>[];
    final hasWatchlistError = watchlistState is WatchlistError;

    final structuredLimitBytes = DataCacheService.defaultMaxStructuredBytes;
    final structuredRatio = structuredLimitBytes > 0
        ? (_structuredUsage.totalBytes / structuredLimitBytes).clamp(0.0, 1.0)
        : 0.0;
    final mediaLimitBytes = prefs.cacheMaxSizeMb * 1024 * 1024;
    final mediaRatio = (!_mediaUsage.isWebManaged && mediaLimitBytes > 0)
        ? (_mediaUsage.diskBytes / mediaLimitBytes).clamp(0.0, 1.0)
        : 0.0;

    final structuredSummary = _loadingUsage
        ? 'Calculating local database usage...'
        : '${_formatBytes(_structuredUsage.totalBytes)} / 25 MB • ${_structuredUsage.catalogEntries + _structuredUsage.communityEntries} cached records';
    final imageSummary = _loadingUsage
        ? 'Checking media storage...'
        : _mediaUsage.isWebManaged
            ? (_mediaUsage.webUsageBytes != null && _mediaUsage.webQuotaBytes != null
                ? 'Browser quota: ${_formatBytes(_mediaUsage.webUsageBytes!)} / ${_formatBytes(_mediaUsage.webQuotaBytes!)} (images browser-managed)'
                : 'Images cached via browser storage policy')
            : '${_formatBytes(_mediaUsage.diskBytes)} / ${_formatMaxSizeLabel(prefs.cacheMaxSizeMb)} • ${_mediaUsage.diskFiles} files';

    final lastRefreshDt = syncState.lastSyncedRefreshAt ?? syncState.lastCheckedAt;
    final statusBadgeLabel = syncState.isSyncing
        ? 'Syncing'
        : hasWatchlistError
            ? 'Sync Attention'
            : pendingOpsCount > 0
                ? 'Pending Sync ($pendingOpsCount)'
                : 'Up to Date';
    final statusBadgeColor = hasWatchlistError
        ? cs.error
        : pendingOpsCount > 0
            ? AppColors.adaptAccent(context, Colors.amber)
            : cs.primary;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 0. Battery & Mobile Resource Efficiency
        _buildCard(
          context,
          children: [
            SwitchListTile(
              key: const Key('storage_low_power_mode_switch'),
              secondary: const Icon(Symbols.battery_saver),
              title: const Text('Low-Power & Data-Saver Mode'),
              subtitle: Text(
                osPowerSave
                    ? 'OS Battery Saver is active: periodic background sync, blur shaders, and excess image caching are reduced.'
                    : 'Pauses periodic foreground sync polling, reduces analytics flushes, disables glass blur shaders, and trims image memory cache. Note: mobile OS battery policies still govern when backgrounded apps may be suspended.',
              ),
              value: prefs.lowPowerMode,
              onChanged: (val) {
                ref.read(userPreferencesProvider.notifier).setLowPowerMode(val);
              },
            ),
            if (osPowerSave) ...[
              const Divider(height: 1, thickness: 0.5),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                child: Row(
                  children: [
                    Icon(Symbols.bolt, size: 16, color: cs.primary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'System Battery Saver is currently active on this device.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: cs.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),

        const SizedBox(height: 16),

        // 1. Sync & Offline Health Summary + Cache Policy Controls
        _buildCard(
          context,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Symbols.cloud_done, size: 20, color: statusBadgeColor),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Sync & Offline Health',
                              style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                            ),
                            Text(
                              'Last refreshed: ${_formatRelativeTime(lastRefreshDt)}',
                              style: theme.textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        key: const Key('storage_sync_health_badge'),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: statusBadgeColor.withValues(alpha: 0.14),
                          borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                          border: Border.all(color: statusBadgeColor.withValues(alpha: 0.35)),
                        ),
                        child: Text(
                          statusBadgeLabel,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: statusBadgeColor,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (pendingOpsCount > 0 || hasWatchlistError) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: statusBadgeColor.withValues(alpha: 0.08),
                        borderRadius: AniSurfaceStyle.panelBorderRadiusOf(context),
                        border: Border.all(color: statusBadgeColor.withValues(alpha: 0.25)),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            hasWatchlistError ? Symbols.error : Symbols.pending_actions,
                            size: 16,
                            color: statusBadgeColor,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              hasWatchlistError
                                  ? 'Some watchlist or catalog updates could not sync yet.'
                                  : '$pendingOpsCount offline watchlist ${pendingOpsCount == 1 ? 'change' : 'changes'} queued for sync.',
                              style: theme.textTheme.bodySmall?.copyWith(color: cs.onSurface),
                            ),
                          ),
                          const SizedBox(width: 8),
                          AniButton.tonal(
                            key: const Key('storage_retry_sync_button'),
                            size: AniButtonSize.small,
                            label: 'Retry Sync',
                            onPressed: () => _triggerForceSync(
                              context,
                              replayQueueOnly: !hasWatchlistError && pendingOpsCount > 0,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const Divider(height: 1, thickness: 0.5),
            ListTile(
              leading: const Icon(Symbols.sync),
              title: Text(l10n.storageForceSyncTitle),
              subtitle: Text(
                !isAuthenticated
                    ? l10n.storageSyncGuestSub
                    : prefs.isSyncing
                        ? l10n.storageSyncingSub
                        : prefs.pendingSync
                            ? l10n.storagePendingSyncSub
                            : l10n.storageSyncedSub,
              ),
              trailing: const Icon(Symbols.refresh),
              onTap: () => _triggerForceSync(context),
            ),
            const Divider(height: 1, thickness: 0.5),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Symbols.database, size: 20),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Cache Storage Usage',
                          style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Symbols.refresh),
                        tooltip: 'Refresh cache stats',
                        onPressed: _refreshCacheStats,
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(structuredSummary, style: theme.textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                  const SizedBox(height: 4),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: structuredRatio,
                      minHeight: 5,
                      backgroundColor: cs.surfaceContainerHighest,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(imageSummary, style: theme.textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                  if (!_mediaUsage.isWebManaged) ...[
                    const SizedBox(height: 4),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: mediaRatio,
                        minHeight: 5,
                        backgroundColor: cs.surfaceContainerHighest,
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),
                  Text(
                    'Watchlist (${_structuredUsage.protectedUserEntries}), queue & preferences are always protected.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: cs.primary,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, thickness: 0.5),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Symbols.schedule, size: 18),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Cache Retention Window',
                          style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    kIsWeb
                        ? 'Expires unused offline catalog records older than the selected window (${prefs.cacheRetentionDays} days).'
                        : 'Automatically expires unused cached catalog entries and downloaded artwork older than the selected window.',
                    style: theme.textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: UserPreferences.validCacheRetentionDays.map((days) {
                      final selected = prefs.cacheRetentionDays == days;
                      return AniFilterChip(
                        key: Key('cache_retention_${days}d'),
                        label: '$days days',
                        isSelected: selected,
                        onTap: () async {
                          await ref
                              .read(userPreferencesProvider.notifier)
                              .setCacheRetentionDays(days);
                          await _refreshCacheStats();
                        },
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, thickness: 0.5),
            if (!kIsWeb) ...[
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Symbols.hard_drive, size: 18),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Image Disk Cache Limit',
                            style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Caps downloaded covers, banners, and stills using least-recently-used eviction. Structured catalog JSON is capped separately at 25 MB.',
                      style: theme.textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: UserPreferences.validCacheMaxSizeMb.map((mb) {
                        final selected = prefs.cacheMaxSizeMb == mb;
                        return AniFilterChip(
                          key: Key('cache_limit_${mb}mb'),
                          label: _formatMaxSizeLabel(mb),
                          isSelected: selected,
                          onTap: () async {
                            await ref
                                .read(userPreferencesProvider.notifier)
                                .setCacheMaxSizeMb(mb);
                            await _refreshCacheStats();
                          },
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1, thickness: 0.5),
            ] else ...[
              ListTile(
                key: const Key('storage_web_cache_notice'),
                leading: const Icon(Symbols.language),
                title: const Text('Browser-Managed Artwork Storage'),
                subtitle: const Text(
                  'On Web, HTTP image eviction and disk quotas are managed by your browser. Structured catalog JSON remains capped at 25 MB.',
                ),
              ),
              const Divider(height: 1, thickness: 0.5),
            ],
            ExpansionTile(
              key: const Key('storage_advanced_diagnostics_tile'),
              leading: const Icon(Symbols.monitoring),
              title: Text(
                'Advanced Diagnostics',
                style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
              ),
              subtitle: const Text('Sync versions & local store entry breakdown'),
              childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Catalog entries: ${_structuredUsage.catalogEntries} (${_formatBytes(_structuredUsage.catalogBytes)})\n'
                    'Community entries: ${_structuredUsage.communityEntries} (${_formatBytes(_structuredUsage.communityBytes)})\n'
                    'Protected user entries: ${_structuredUsage.protectedUserEntries}\n'
                    'Catalog stamp: ${syncState.timestamps.catalogTimestamp ?? 'none'}',
                    style: theme.textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                  ),
                ),
              ],
            ),
            const Divider(height: 1, thickness: 0.5),
            ListTile(
              leading: const Icon(Symbols.delete_sweep),
              title: Text(l10n.storageClearCacheTitle),
              subtitle: Text(l10n.storageClearCacheSub),
              trailing: AniButton.ghost(
                key: const Key('storage_clear_cache_button'),
                size: AniButtonSize.small,
                label: l10n.storageClearButton,
                customColor: Colors.redAccent,
                onPressed: () async {
                  try {
                    await ref.read(animeCacheBoxProvider).clear();
                    await ref.read(communityCacheBoxProvider).clear();
                    EtagCacheInterceptor.instance.clear();
                    await AniMediaCacheManager.instance.clearAllImageCaches();
                    await _refreshCacheStats();
                    if (context.mounted) {
                      InAppNotification.success(context, l10n.storageCacheCleared);
                    }
                  } catch (e) {
                    if (context.mounted) {
                      InAppNotification.error(
                        context,
                        AppErrorFormatter.friendlyMessage(
                          e,
                          fallbackSubject: 'offline cache',
                        ),
                      );
                    }
                  }
                },
              ),
            ),
          ],
        ),

        const SizedBox(height: 16),

        // 2. Backup & Watchlist Migration
        _buildCard(
          context,
          children: [
            ListTile(
              key: const Key('storage_export_watchlist_tile'),
              leading: const Icon(Symbols.file_download),
              title: Text(l10n.storageExportWatchlistTitle),
              subtitle: Text(l10n.storageExportWatchlistSub),
              trailing: const Icon(Symbols.download),
              onTap: () async {
                final payload = buildWatchlistExportPayload(allItems);
                final jsonString = const JsonEncoder.withIndent('  ').convert(payload);
                final bytes = Uint8List.fromList(utf8.encode(jsonString));
                final dateSlug = DateTime.now().toUtc().toIso8601String().split('T').first;
                final saver = widget.exportFileSaver ?? _defaultJsonExportFileSaver;
                try {
                  final savedPath = await saver(
                    dialogTitle: 'Export Watchlist JSON',
                    fileName: 'anitrack_watchlist_$dateSlug.json',
                    bytes: bytes,
                  );
                  if (!context.mounted) return;
                  if (kIsWeb || (savedPath != null && savedPath.isNotEmpty)) {
                    InAppNotification.success(
                      context,
                      l10n.storageExportedCount(allItems.length),
                    );
                  } else {
                    InAppNotification.info(context, 'Export canceled.');
                  }
                } catch (e) {
                  if (context.mounted) {
                    InAppNotification.error(
                      context,
                      AppErrorFormatter.friendlyMessage(
                        e,
                        fallbackSubject: 'watchlist export',
                      ),
                    );
                  }
                }
              },
            ),
            const Divider(height: 1, thickness: 0.5),
            ListTile(
              leading: const Icon(Symbols.upload_file),
              title: Text(l10n.storageImportWatchlistTitle),
              subtitle: Text(l10n.storageImportWatchlistSub),
              trailing: const Icon(Symbols.chevron_right),
              onTap: () => _showImportDialog(context, ref),
            ),
            if (isAuthenticated) ...[
              const Divider(height: 1, thickness: 0.5),
              ListTile(
                key: const Key('storage_export_gdpr_tile'),
                leading: const Icon(Symbols.download_for_offline),
                title: Text(l10n.storageExportGdprTitle),
                subtitle: Text(l10n.storageExportGdprSub),
                trailing: const Icon(Symbols.download),
                onTap: () async {
                  try {
                    final res = await ref.read(dioProvider).get('/auth/me/export');
                    final jsonStr = const JsonEncoder.withIndent('  ').convert(res.data);
                    final bytes = Uint8List.fromList(utf8.encode(jsonStr));
                    final dateSlug = DateTime.now().toUtc().toIso8601String().split('T').first;
                    final saver = widget.exportFileSaver ?? _defaultJsonExportFileSaver;
                    final savedPath = await saver(
                      dialogTitle: 'Save GDPR Personal Data Archive',
                      fileName: 'anitrack_gdpr_export_$dateSlug.json',
                      bytes: bytes,
                    );
                    if (!context.mounted) return;
                    if (kIsWeb || (savedPath != null && savedPath.isNotEmpty)) {
                      InAppNotification.success(
                        context,
                        'Saved GDPR archive (${(bytes.length / 1024).ceil()} KB)',
                      );
                    } else {
                      InAppNotification.info(context, 'Export canceled.');
                    }
                  } catch (e) {
                    if (context.mounted) {
                      InAppNotification.error(
                        context,
                        AppErrorFormatter.friendlyMessage(e, fallbackSubject: 'data export'),
                      );
                    }
                  }
                },
              ),
            ],
          ],
        ),
      ],
    );
  }
}

class _ImportWatchlistDialogBody extends ConsumerStatefulWidget {
  const _ImportWatchlistDialogBody();

  @override
  ConsumerState<_ImportWatchlistDialogBody> createState() =>
      _ImportWatchlistDialogBodyState();
}

class _ImportWatchlistDialogBodyState
    extends ConsumerState<_ImportWatchlistDialogBody> {
  final TextEditingController _textController = TextEditingController();

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AniInputScrollGuard(
          child: TextField(
            controller: _textController,
            scrollPhysics: aniInputScrollPhysics,
            maxLines: 7,
            style: const TextStyle(fontSize: 11, fontFamily: 'monospace'),
            decoration: InputDecoration(
              hintText:
                  '[\n  {\n    "title": "Death Note",\n    "status": "COMPLETED",\n    "progress": 37,\n    "score": 9.5\n  }\n]',
              hintStyle: TextStyle(
                fontSize: 11,
                color: colorScheme.onSurfaceVariant.withValues(alpha: 0.5),
              ),
              border: OutlineInputBorder(
                borderRadius: AniSurfaceStyle.inputBorderRadiusOf(context),
              ),
              contentPadding: const EdgeInsets.all(12),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            AniButton.ghost(
              size: AniButtonSize.small,
              icon: Symbols.content_paste,
              label: l10n.storagePasteClipboard,
              onPressed: () async {
                final data = await Clipboard.getData(Clipboard.kTextPlain);
                if (data?.text != null && mounted) {
                  setState(() => _textController.text = data!.text!);
                }
              },
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AniButton.ghost(
                  size: AniButtonSize.small,
                  label: l10n.cancel,
                  onPressed: () => Navigator.of(context).pop(),
                ),
                const SizedBox(width: 8),
                AniButton.primary(
                  size: AniButtonSize.small,
                  icon: Symbols.file_upload,
                  label: l10n.storageImportItems,
                  onPressed: () async {
                    final text = _textController.text.trim();
                    if (text.isEmpty) {
                      InAppNotification.warning(context, l10n.storagePasteJsonFirst);
                      return;
                    }
                    try {
                      final dynamic parsed = jsonDecode(text);
                      List<dynamic> items = [];
                      if (parsed is List) {
                        items = parsed;
                      } else if (parsed is Map && parsed['watchlist'] is List) {
                        items = parsed['watchlist'] as List;
                      }
                      if (items.isEmpty) {
                        InAppNotification.warning(context, l10n.storageNoValidItems);
                        return;
                      }
                      const validStatuses = {
                        'WATCHING',
                        'COMPLETED',
                        'PLAN_TO_WATCH',
                        'DROPPED',
                        'PAUSED',
                        'REWATCHING',
                      };
                      final normalizedItems = <Map<String, dynamic>>[];
                      for (final raw in items) {
                        if (raw is! Map) continue;
                        final entry = Map<String, dynamic>.from(raw);
                        final rawStatus = (entry['status'] ?? 'COMPLETED')
                            .toString()
                            .trim()
                            .toUpperCase()
                            .replaceAll(' ', '_');
                        final status = validStatuses.contains(rawStatus)
                            ? rawStatus
                            : 'COMPLETED';
                        final title = (entry['title'] ??
                                entry['title_english'] ??
                                entry['title_romaji'])
                            ?.toString()
                            .trim();
                        final animeId = (entry['anime_id'] as num?)?.toInt();
                        final anilistId = (entry['anilist_id'] as num?)?.toInt();
                        final malId = (entry['mal_id'] as num?)?.toInt();
                        if ((title == null || title.isEmpty) &&
                            animeId == null &&
                            anilistId == null &&
                            malId == null) {
                          continue;
                        }
                        final rawScore = (entry['score'] as num?)?.toDouble();
                        final normalizedScore = rawScore != null && rawScore > 10.0
                            ? rawScore / 10.0
                            : rawScore;
                        normalizedItems.add({
                          if (animeId != null && animeId > 0) 'anime_id': animeId,
                          if (title != null && title.isNotEmpty) 'title': title,
                          if (anilistId != null && anilistId > 0) 'anilist_id': anilistId,
                          if (malId != null && malId > 0) 'mal_id': malId,
                          'status': status,
                          'progress': ((entry['progress'] as num?)?.toInt() ?? 0).clamp(0, 99999),
                          if (normalizedScore != null &&
                              normalizedScore >= 0.0 &&
                              normalizedScore <= 10.0)
                            'score': normalizedScore,
                          if (entry['notes'] != null) 'notes': entry['notes'].toString(),
                          if (entry['is_private'] is bool)
                            'is_private': entry['is_private'],
                          if (entry['total_rewatches'] is num)
                            'total_rewatches':
                                (entry['total_rewatches'] as num).toInt().clamp(0, 9999),
                        });
                      }
                      if (normalizedItems.isEmpty) {
                        InAppNotification.warning(context, l10n.storageNoValidItems);
                        return;
                      }
                      Navigator.of(context).pop();
                      InAppNotification.info(
                        context,
                        l10n.storageImportingCount(normalizedItems.length),
                      );
                      var totalImported = 0;
                      var totalFailed = 0;
                      for (var i = 0; i < normalizedItems.length; i += 500) {
                        final end = (i + 500 > normalizedItems.length)
                            ? normalizedItems.length
                            : i + 500;
                        final res = await ref.read(watchlistProvider.notifier).importWatchlist(
                              items: normalizedItems.sublist(i, end),
                              source: 'JSON Import',
                            );
                        totalImported += res.imported;
                        totalFailed += res.failed;
                      }
                      if (context.mounted) {
                        if (totalImported > 0) {
                          InAppNotification.success(
                            context,
                            totalFailed > 0
                                ? '${l10n.storageImportedCount(totalImported)} ($totalFailed skipped)'
                                : l10n.storageImportedCount(totalImported),
                          );
                        } else {
                          InAppNotification.warning(context, l10n.storageNoValidItems);
                        }
                      }
                    } catch (e) {
                      if (context.mounted) {
                        InAppNotification.error(context, l10n.storageInvalidJson('$e'));
                      }
                    }
                  },
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }
}
