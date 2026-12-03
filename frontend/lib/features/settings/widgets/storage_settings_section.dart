import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/errors/app_error_handler.dart';
import 'package:anitrack/core/l10n/app_locale.dart';
import 'package:anitrack/core/providers/data_sync_provider.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/core/providers/hive_provider.dart';
import 'package:anitrack/core/providers/user_preferences_provider.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/watchlist/models/watchlist_model.dart';
import 'package:anitrack/features/watchlist/providers/watchlist_provider.dart';
import 'package:anitrack/shared/design_system/design_system.dart';

class StorageSettingsSection extends ConsumerWidget {
  const StorageSettingsSection({super.key});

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
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final prefs = ref.watch(userPreferencesProvider);
    final osPowerSave = ref.watch(osPowerSaveModeProvider);
    final currentUser = ref.watch(currentUserProvider);
    final isAuthenticated = currentUser != null;
    final watchlistState = ref.watch(watchlistProvider);
    final allItems = watchlistState is WatchlistLoaded ? watchlistState.data.items : <WatchlistEntryModel>[];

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

        // 1. Data Synchronization & Cache Clearing
        _buildCard(
          context,
          children: [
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
              onTap: () async {
                InAppNotification.refreshing(context);
                try {
                  await ref.read(userPreferencesProvider.notifier).syncWithServer();
                  await ref
                      .read(dataSyncProvider.notifier)
                      .checkAndSync(reason: 'profile_force_sync', force: true);
                  await ref
                      .read(watchlistProvider.notifier)
                      .fetchWatchlist(force: true);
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
              },
            ),
            const Divider(height: 1, thickness: 0.5),
            ListTile(
              leading: const Icon(Symbols.delete_sweep),
              title: Text(l10n.storageClearCacheTitle),
              subtitle: Text(l10n.storageClearCacheSub),
              trailing: AniButton.ghost(
                size: AniButtonSize.small,
                label: l10n.storageClearButton,
                customColor: Colors.redAccent,
                onPressed: () async {
                  try {
                    await ref.read(animeCacheBoxProvider).clear();
                    await ref.read(communityCacheBoxProvider).clear();
                    PaintingBinding.instance.imageCache.clearLiveImages();
                    PaintingBinding.instance.imageCache.clear();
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
              leading: const Icon(Symbols.file_download),
              title: Text(l10n.storageExportWatchlistTitle),
              subtitle: Text(l10n.storageExportWatchlistSub),
              trailing: const Icon(Symbols.content_copy),
              onTap: () {
                final jsonString = jsonEncode({
                  'export_date': DateTime.now().toIso8601String(),
                  'app': 'AniTrack',
                  'version': '1.0.0',
                  'total_items': allItems.length,
                  'watchlist': allItems.map((e) => {
                    'anime_id': e.animeId,
                    'title': e.anime.displayTitle,
                    'status': e.status,
                    'progress': e.progress,
                    'score': e.score,
                  }).toList(),
                });
                Clipboard.setData(ClipboardData(text: jsonString));
                InAppNotification.success(context, l10n.storageExportedCount(allItems.length));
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
                leading: const Icon(Symbols.download_for_offline),
                title: Text(l10n.storageExportGdprTitle),
                subtitle: Text(l10n.storageExportGdprSub),
                trailing: const Icon(Symbols.content_copy),
                onTap: () async {
                  try {
                    final res = await ref.read(dioProvider).get('/auth/me/export');
                    final jsonStr = const JsonEncoder.withIndent('  ').convert(res.data);
                    await Clipboard.setData(ClipboardData(text: jsonStr));
                    if (context.mounted) {
                      InAppNotification.success(context, l10n.storageGdprCopied);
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
        TextField(
          controller: _textController,
          maxLines: 7,
          style: const TextStyle(fontSize: 11, fontFamily: 'monospace'),
          decoration: InputDecoration(
            hintText:
                '[\n  {\n    "title": "Death Note",\n    "status": "COMPLETED",\n    "progress": 37,\n    "score": 9.5\n  }\n]',
            hintStyle: TextStyle(
              fontSize: 11,
              color: colorScheme.onSurfaceVariant.withValues(alpha: 0.5),
            ),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
            contentPadding: const EdgeInsets.all(12),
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
