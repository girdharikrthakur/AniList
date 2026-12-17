import 'dart:async';
import 'dart:math' as math;
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_breakpoints.dart';
import 'package:anitrack/core/constants/app_spacing.dart';
import 'package:anitrack/core/l10n/app_locale.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/core/providers/feature_flags_provider.dart';
import 'package:anitrack/core/router/guarded_navigation.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/core/theme/app_colors.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/community/models/community_models.dart';
import 'package:anitrack/features/community/models/watch_party_model.dart';
import 'package:anitrack/features/community/providers/watch_party_provider.dart';
import 'package:anitrack/features/community/widgets/chat_media_attachment_sheet.dart';
import 'package:anitrack/features/community/widgets/community_activity_strip.dart';
import 'package:anitrack/features/community/widgets/community_report_sheet.dart';
import 'package:anitrack/features/community/widgets/post_media_carousel.dart';
import 'package:anitrack/features/community/widgets/shared_anime_embed_card.dart';
import 'package:anitrack/features/community/widgets/youtube_embed_player.dart';
import 'package:anitrack/features/discover/providers/discover_providers.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/models/anime_model.dart';
import 'package:anitrack/shared/widgets/ani_network_image.dart';
import 'package:anitrack/shared/widgets/anime_catalog_picker_dialog.dart';
import 'package:anitrack/shared/widgets/empty_state.dart';
import 'package:anitrack/shared/widgets/error_state.dart';
import 'package:anitrack/shared/widgets/glass_container.dart';

class WatchPartyScreen extends ConsumerStatefulWidget {
  final String? initialRoomId;

  const WatchPartyScreen({
    super.key,
    this.initialRoomId,
  });

  @override
  ConsumerState<WatchPartyScreen> createState() => _WatchPartyScreenState();
}

class _WatchPartyScreenState extends ConsumerState<WatchPartyScreen> {
  String? _activeRoomId;
  String? _syncedRoomId;
  final TextEditingController _chatController = TextEditingController();
  final ScrollController _chatScrollController = ScrollController();
  late final AppLifecycleListener _lifecycleListener;
  Timer? _localPlaybackTimer;
  Timer? _remotePollTimer;
  int _currentSeconds = 0;
  int _roomDurationSeconds = 24 * 60;
  bool _isPlaying = false;
  bool _isAppActive = true;
  bool _showScrollToBottom = false;
  int _lastSeenMessageCount = 0;
  String? _pendingMediaUrl;
  String? _pendingMediaType;
  LinkedAnimeSnippetModel? _pendingAnime;

  @override
  void initState() {
    super.initState();
    _activeRoomId = widget.initialRoomId;
    _chatScrollController.addListener(_onChatScroll);
    _lifecycleListener = AppLifecycleListener(
      onResume: () {
        _isAppActive = true;
        _syncTimers();
      },
      onInactive: () {
        _isAppActive = false;
        _pauseTimers();
      },
      onPause: () {
        _isAppActive = false;
        _pauseTimers();
      },
      onHide: () {
        _isAppActive = false;
        _pauseTimers();
      },
    );
    _syncTimers();
  }

  @override
  void didUpdateWidget(covariant WatchPartyScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialRoomId != oldWidget.initialRoomId && widget.initialRoomId != null) {
      setState(() {
        _activeRoomId = widget.initialRoomId;
        _syncedRoomId = null;
      });
      _syncTimers();
    }
  }

  void _setActiveRoom(String? roomId) {
    if (_activeRoomId == roomId) return;
    setState(() {
      _activeRoomId = roomId;
      _syncedRoomId = null;
    });
    _syncTimers();
  }

  void _syncTimers() {
    if (!_isAppActive || _activeRoomId == null) {
      _pauseTimers();
      return;
    }
    _startLocalPlaybackTicker();
    _startRemotePollTimer();
  }

  void _pauseTimers() {
    _localPlaybackTimer?.cancel();
    _localPlaybackTimer = null;
    _remotePollTimer?.cancel();
    _remotePollTimer = null;
  }

  void _startLocalPlaybackTicker() {
    _localPlaybackTimer?.cancel();
    _localPlaybackTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_isPlaying && _isAppActive && mounted) {
        final maxSec = math.max(60, _roomDurationSeconds);
        setState(() {
          _currentSeconds = (_currentSeconds + 1) % maxSec;
        });
      }
    });
  }

  void _startRemotePollTimer() {
    _remotePollTimer?.cancel();
    if (_activeRoomId == null || !_isAppActive) {
      _remotePollTimer = null;
      return;
    }
    _remotePollTimer = Timer.periodic(const Duration(seconds: 6), (_) {
      final rid = _activeRoomId;
      if (!mounted || !_isAppActive || rid == null) return;
      final notifier = ref.read(watchPartyRoomDetailProvider(rid).notifier);
      if (!notifier.isWsConnected) {
        notifier.fetchRoom();
      }
    });
  }

  void _syncFromRoom(WatchPartyRoomModel room, {required bool canControlPlayback}) {
    if (room.isClosed) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final rid = _activeRoomId;
        final reason = rid != null
            ? ref.read(watchPartyRoomDetailProvider(rid).notifier).evictionNotice
            : null;
        _setActiveRoom(null);
        ref.invalidate(watchPartyRoomsProvider);
        InAppNotification.warning(context, reason ?? 'This watch party room has closed.');
      });
      return;
    }

    if (room.messages.length > _lastSeenMessageCount) {
      final prevCount = _lastSeenMessageCount;
      _lastSeenMessageCount = room.messages.length;
      if (prevCount > 0 && !_showScrollToBottom) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _jumpToLatestChat());
      }
    }

    final dur = math.max(60, room.durationSeconds);
    final isInitialRoomSync = _syncedRoomId != room.id;
    final drift = (room.currentTimestampSeconds - _currentSeconds).abs();
    final needsSync = isInitialRoomSync ||
        dur != _roomDurationSeconds ||
        (!canControlPlayback && (room.isPlaying != _isPlaying || drift >= 3));
    if (!needsSync) return;
    _syncedRoomId = room.id;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() {
        _roomDurationSeconds = dur;
        _currentSeconds = room.currentTimestampSeconds.clamp(0, dur);
        _isPlaying = room.isPlaying;
      });
    });
  }

  @override
  void dispose() {
    _lifecycleListener.dispose();
    _pauseTimers();
    _chatScrollController.removeListener(_onChatScroll);
    _chatController.dispose();
    _chatScrollController.dispose();
    super.dispose();
  }

  void _onChatScroll() {
    if (!_chatScrollController.hasClients) return;
    final pos = _chatScrollController.position;
    final show = pos.maxScrollExtent - pos.pixels > 90;
    if (show != _showScrollToBottom && mounted) {
      setState(() => _showScrollToBottom = show);
    }
  }

  void _jumpToLatestChat() {
    if (!_chatScrollController.hasClients) return;
    _chatScrollController.animateTo(
      _chatScrollController.position.maxScrollExtent,
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
    );
  }

  String _formatTime(int seconds) {
    final m = (seconds ~/ 60).toString().padLeft(2, '0');
    final s = (seconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  Future<void> _sendMessage([String? quickReaction]) async {
    final user = ref.read(currentUserProvider);
    if (user == null) {
      InAppNotification.info(context, 'Please sign in to chat in the watch party.');
      context.push(AppRoutes.login);
      return;
    }
    final roomId = _activeRoomId;
    if (roomId == null) return;
    final text = (quickReaction ?? _chatController.text).trim();
    final mediaUrl = quickReaction == null ? _pendingMediaUrl : null;
    final mediaType = quickReaction == null ? _pendingMediaType : null;
    final animeId = quickReaction == null ? _pendingAnime?.id : null;
    if (text.isEmpty && mediaUrl == null && animeId == null) return;

    if (quickReaction == null) {
      _chatController.clear();
      setState(() {
        _pendingMediaUrl = null;
        _pendingMediaType = null;
        _pendingAnime = null;
      });
    }
    final err = await ref
        .read(watchPartyRoomDetailProvider(roomId).notifier)
        .sendChatMessage(
          text,
          _currentSeconds,
          mediaUrl: mediaUrl,
          mediaType: mediaType,
          linkedAnimeId: animeId,
        );
    if (!mounted) return;
    if (err != null) {
      InAppNotification.error(context, err);
      return;
    }

    Future.delayed(const Duration(milliseconds: 100), () {
      if (!mounted) return;
      if (_chatScrollController.hasClients) {
        _chatScrollController.animateTo(
          _chatScrollController.position.maxScrollExtent + 60,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _openCreateRoomDialog() async {
    final user = ref.read(currentUserProvider);
    if (user == null) {
      InAppNotification.info(context, 'Please sign in to host a watch party room.');
      context.push(AppRoutes.login);
      return;
    }

    final trending = ref.read(discoverBundleProvider).valueOrNull?.trending ?? const <AnimeModel>[];
    AnimeModel? selectedAnime = trending.isNotEmpty ? trending.first : null;
    final titleCtrl = TextEditingController(
      text: selectedAnime != null ? '${selectedAnime.displayTitle} Watchalong' : 'Evening Watch Party',
    );
    final epCtrl = TextEditingController(text: '1');
    final ytCtrl = TextEditingController();
    int durationSeconds = 1440;
    final embedsEnabled = ref.read(featureFlagsProvider).isWatchPartyEmbedsEnabled;
    bool creating = false;

    final created = await AniDialog.show<WatchPartyRoomModel>(
      context: context,
      icon: Symbols.group_work,
      title: 'Host Watch Party Room',
      maxWidth: 440,
      child: StatefulBuilder(
        builder: (ctx, setModalState) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AniTextField(
              controller: titleCtrl,
              labelText: 'Room Title',
              hintText: 'Frieren Episode 1 Watchalong',
              prefixIcon: Symbols.tv,
            ),
            const SizedBox(height: 12),
            InkWell(
              borderRadius: AniSurfaceStyle.panelBorderRadiusOf(context),
              onTap: () async {
                final picked = await AnimeCatalogPickerDialog.show(
                  ctx,
                  ref,
                  title: 'Choose Watch Party Anime',
                  initialSuggestions: trending.take(10).toList(),
                );
                if (picked != null) {
                  setModalState(() {
                    selectedAnime = picked;
                    if (titleCtrl.text.trim().isEmpty ||
                        titleCtrl.text.endsWith('Watchalong') ||
                        titleCtrl.text == 'Evening Watch Party') {
                      titleCtrl.text = '${picked.displayTitle} Watchalong';
                    }
                  });
                }
              },
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: AppSurfaces.panelDecoration(ctx, radius: 12),
                child: Row(
                  children: [
                    Icon(Symbols.movie_filter, size: 18, color: Theme.of(ctx).colorScheme.primary),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Selected Anime',
                            style: Theme.of(ctx).textTheme.labelSmall?.copyWith(
                              color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                            ),
                          ),
                          Text(
                            selectedAnime?.displayTitle ?? 'Tap to search anime...',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(ctx).textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Icon(Symbols.search, size: 18),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            AniTextField(
              controller: epCtrl,
              labelText: 'Episode Number',
              keyboardType: TextInputType.number,
              prefixIcon: Symbols.format_list_numbered,
            ),
            const SizedBox(height: 12),
            Text(
              'Episode / Stream Length',
              style: Theme.of(ctx).textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final opt in const [
                  (label: '12 min', sec: 720),
                  (label: '24 min', sec: 1440),
                  (label: '45 min', sec: 2700),
                  (label: '90 min', sec: 5400),
                ])
                  ChoiceChip(
                    label: Text(opt.label, style: const TextStyle(fontSize: 12)),
                    selected: durationSeconds == opt.sec,
                    onSelected: (_) => setModalState(() => durationSeconds = opt.sec),
                  ),
              ],
            ),
            if (embedsEnabled) ...[
              const SizedBox(height: 12),
              AniTextField(
                controller: ytCtrl,
                labelText: 'YouTube Companion URL (Optional)',
                hintText: 'https://youtu.be/... for trailers/OP watchalongs',
                prefixIcon: Symbols.smart_display,
              ),
            ],
          ],
        ),
      ),
      actionsBuilder: (dialogCtx) => [
        AniButton.ghost(
          onPressed: () => AniDialog.pop<WatchPartyRoomModel>(dialogCtx),
          label: 'Cancel',
        ),
        AniButton.primary(
          icon: Symbols.add,
          label: 'Create Room',
          onPressed: () async {
            if (creating) return;
            final title = titleCtrl.text.trim();
            final anime = selectedAnime;
            final ep = int.tryParse(epCtrl.text.trim()) ?? 1;
            final ytRaw = ytCtrl.text.trim();
            if (title.length < 3) {
              InAppNotification.warning(dialogCtx, 'Room title must be at least 3 characters.');
              return;
            }
            if (anime == null) {
              InAppNotification.warning(dialogCtx, 'Please select an anime for the watch party.');
              return;
            }
            creating = true;
            try {
              final res = await ref.read(dioProvider).post(
                '/community/watch-party/rooms',
                data: {
                  'anime_id': anime.id,
                  'episode_number': ep > 0 ? ep : 1,
                  'room_title': title,
                  'duration_seconds': durationSeconds,
                  if (embedsEnabled && ytRaw.isNotEmpty) 'companion_youtube_url': ytRaw,
                },
              );
              final room = WatchPartyRoomModel.fromJson(res.data as Map<String, dynamic>);
              if (!dialogCtx.mounted) return;
              AniDialog.pop<WatchPartyRoomModel>(dialogCtx, room);
            } on DioException catch (e) {
              creating = false;
              final detail = (e.response?.data is Map) ? (e.response?.data['detail']?.toString()) : null;
              if (dialogCtx.mounted) {
                InAppNotification.error(dialogCtx, detail ?? 'Failed to create watch party room.');
              }
            } catch (_) {
              creating = false;
              if (dialogCtx.mounted) {
                InAppNotification.error(dialogCtx, 'Failed to create watch party room.');
              }
            }
          },
        ),
      ],
    );

    Future.delayed(const Duration(milliseconds: 300), () {
      titleCtrl.dispose();
      epCtrl.dispose();
      ytCtrl.dispose();
    });

    if (created != null && mounted) {
      ref.invalidate(watchPartyRoomsProvider);
      _setActiveRoom(created.id);
    }
  }

  Future<void> _closeRoom(WatchPartyRoomModel room) async {
    final confirmed = await AniDialog.confirm(
      context: context,
      icon: Symbols.close,
      title: 'End Watch Party Room?',
      message: 'Close "${room.roomTitle}" for all viewers?',
      confirmLabel: 'End Room',
      isDestructive: true,
    );
    if (!confirmed || !mounted) return;
    final err = await ref.read(watchPartyActionsProvider.notifier).closeRoom(room.id);
    if (!mounted) return;
    if (err == null) {
      if (_activeRoomId == room.id) {
        _setActiveRoom(null);
      }
      InAppNotification.success(context, 'Watch party room closed');
    } else {
      InAppNotification.error(context, err);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final allRoomsState = ref.watch(watchPartyRoomsProvider);
    final currentUser = ref.watch(currentUserProvider);

    final rooms = allRoomsState.valueOrNull ?? const <WatchPartyRoomModel>[];
    final activeId = _activeRoomId;
    final roomState = activeId != null
        ? ref.watch(watchPartyRoomDetailProvider(activeId))
        : null;

    return Scaffold(
      appBar: AppBar(
        centerTitle: false,
        title: LayoutBuilder(
          builder: (context, constraints) => Row(
            children: [
              if (constraints.maxWidth >= 64) ...[
                Icon(
                  Symbols.group_work,
                  color: AppColors.adaptAccent(context, Colors.amber),
                  size: 22,
                ),
                const SizedBox(width: 8),
              ],
              Flexible(
                child: Text(
                  context.l10n.communityWatchPartyTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
        ),
        actions: [
          if (activeId != null)
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: MediaQuery.sizeOf(context).width < 460
                  ? IconButton(
                      tooltip: 'Lobby',
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints.tightFor(width: 36, height: 36),
                      icon: const Icon(Symbols.grid_view, size: 19),
                      onPressed: () => _setActiveRoom(null),
                    )
                  : AniButton.ghost(
                      size: AniButtonSize.small,
                      icon: Symbols.grid_view,
                      label: 'Lobby',
                      onPressed: () => _setActiveRoom(null),
                    ),
            ),
          if (rooms.length > 1 && activeId != null)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: MediaQuery.sizeOf(context).width < 460 ? 96 : 190,
                ),
                child: AniDropdown<String>(
                  value: rooms.any((r) => r.id == activeId) ? activeId : rooms.first.id,
                  prefixIcon: Symbols.meeting_room,
                  menuAlign: Alignment.centerRight,
                  menuMinWidth: 220,
                  height: 34,
                  items: rooms
                      .map(
                        (r) => AniDropdownItem<String>(
                          value: r.id,
                          label: r.roomTitle,
                          icon: Symbols.tv,
                        ),
                      )
                      .toList(),
                  onChanged: (newId) {
                    _setActiveRoom(newId);
                  },
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: MediaQuery.sizeOf(context).width < 420
                ? IconButton.filledTonal(
                    tooltip: 'Host Room',
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints.tightFor(width: 36, height: 36),
                    icon: const Icon(Symbols.add, size: 18),
                    onPressed: _openCreateRoomDialog,
                  )
                : AniButton.tonal(
                    size: AniButtonSize.small,
                    icon: Symbols.add,
                    label: 'Host Room',
                    onPressed: _openCreateRoomDialog,
                  ),
          ),
        ],
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: AniSurfaceStyle.maxContentWidthOf(context),
          ),
          child: activeId == null
              ? allRoomsState.when(
                  loading: () => const Padding(
                    padding: EdgeInsets.all(AppSpacing.xl),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                  error: (err, _) => ErrorStateWidget.fromError(
                    error: err,
                    subject: 'watch party rooms',
                    onRetry: () => ref.invalidate(watchPartyRoomsProvider),
                  ),
                  data: (list) {
                    if (list.isEmpty) {
                      return EmptyStateWidget(
                        icon: Symbols.group_work,
                        title: 'No Active Watch Parties',
                        message:
                            'Start a synchronized watch party room to watch episodes and share live reactions.',
                        action: AniButton.primary(
                          icon: Symbols.add,
                          label: 'Host Watch Party',
                          onPressed: _openCreateRoomDialog,
                        ),
                      );
                    }
                    return _buildLobbyView(context, list, currentUser);
                  },
                )
              : roomState!.when(
                  loading: () => const Padding(
                    padding: EdgeInsets.all(AppSpacing.xl),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                  error: (err, _) => ErrorStateWidget.fromError(
                    error: err,
                    subject: 'watch party room',
                    onRetry: () => ref.invalidate(watchPartyRoomDetailProvider(activeId)),
                  ),
                  data: (room) {
                    final flags = ref.watch(featureFlagsProvider);
                    final isCoHost = currentUser != null &&
                        room.coHostHandles.any(
                          (h) => h.toLowerCase() == currentUser.username.toLowerCase(),
                        );
                    final isPrimaryHost = currentUser != null &&
                        (currentUser.username == room.hostHandle || currentUser.isAdmin);
                    final canControlPlayback = isPrimaryHost || isCoHost;
                    _syncFromRoom(room, canControlPlayback: canControlPlayback);
                    final coverUrl = room.animeCover;
                    final liveAccent = AppColors.adaptAccent(context, const Color(0xFFEF4444));
                    final maxDur = math.max(60, room.durationSeconds);

                    final playerHeaderCard = GlassContainer(
                      width: double.infinity,
                      enableBlur: false,
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Expanded(
                                child: Wrap(
                                  spacing: AppSpacing.sm,
                                  runSpacing: AppSpacing.xs,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: liveAccent.withValues(alpha: 0.14),
                                        borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Container(
                                            width: 6,
                                            height: 6,
                                            decoration: BoxDecoration(
                                              color: liveAccent,
                                              shape: BoxShape.circle,
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          Flexible(
                                            child: Text(
                                              'SYNCED LIVE COMPANION',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                color: liveAccent,
                                                fontSize: 9.5,
                                                fontWeight: FontWeight.w800,
                                                letterSpacing: 0.5,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    ConstrainedBox(
                                      constraints: const BoxConstraints(maxWidth: 140),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            Symbols.person,
                                            size: 14,
                                            color: colorScheme.onSurfaceVariant,
                                          ),
                                          const SizedBox(width: 4),
                                          Flexible(
                                            child: Text(
                                              '${room.memberCount} watching',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 12,
                                                color: colorScheme.onSurfaceVariant,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (MediaQuery.sizeOf(context).width < 520)
                                PopupMenuButton<String>(
                                  tooltip: 'Room Actions',
                                  icon: const Icon(Symbols.more_vert, size: 19),
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints.tightFor(width: 32, height: 32),
                                  onSelected: (choice) {
                                    switch (choice) {
                                      case 'sync':
                                        ref.read(watchPartyRoomDetailProvider(activeId).notifier).fetchRoom();
                                        break;
                                      case 'mod':
                                        _openRoomModerationDialog(room, isPrimaryHost: isPrimaryHost);
                                        break;
                                      case 'end':
                                        _closeRoom(room);
                                        break;
                                      case 'report':
                                        showCommunityReportSheet(
                                          context,
                                          ref,
                                          targetType: 'watch_party',
                                          targetId: room.id,
                                          targetTitle: room.roomTitle,
                                          activeRoute: AppRoutes.watchParty,
                                        );
                                        break;
                                    }
                                  },
                                  itemBuilder: (_) => [
                                    const PopupMenuItem(
                                      value: 'sync',
                                      child: ListTile(
                                        dense: true,
                                        contentPadding: EdgeInsets.zero,
                                        leading: Icon(Symbols.refresh, size: 18),
                                        title: Text('Sync now'),
                                      ),
                                    ),
                                    if (canControlPlayback)
                                      const PopupMenuItem(
                                        value: 'mod',
                                        child: ListTile(
                                          dense: true,
                                          contentPadding: EdgeInsets.zero,
                                          leading: Icon(Symbols.admin_panel_settings, size: 18),
                                          title: Text('Co-Hosts & Moderation'),
                                        ),
                                      ),
                                    if (currentUser != null && flags.isCommunityReportingEnabled)
                                      const PopupMenuItem(
                                        value: 'report',
                                        child: ListTile(
                                          dense: true,
                                          contentPadding: EdgeInsets.zero,
                                          leading: Icon(Symbols.flag, size: 18),
                                          title: Text('Report Room'),
                                        ),
                                      ),
                                    if (isPrimaryHost)
                                      PopupMenuItem(
                                        value: 'end',
                                        child: ListTile(
                                          dense: true,
                                          contentPadding: EdgeInsets.zero,
                                          leading: Icon(Symbols.delete_outline, size: 18, color: colorScheme.error),
                                          title: Text('End Room', style: TextStyle(color: colorScheme.error)),
                                        ),
                                      ),
                                  ],
                                )
                              else ...[
                                IconButton(
                                  tooltip: 'Sync now',
                                  constraints: const BoxConstraints.tightFor(width: 32, height: 32),
                                  padding: EdgeInsets.zero,
                                  visualDensity: VisualDensity.compact,
                                  icon: const Icon(Symbols.refresh, size: 18),
                                  onPressed: () => ref
                                      .read(watchPartyRoomDetailProvider(activeId).notifier)
                                      .fetchRoom(),
                                ),
                                if (canControlPlayback)
                                  IconButton(
                                    tooltip: 'Co-Hosts & Moderation',
                                    constraints: const BoxConstraints.tightFor(width: 32, height: 32),
                                    padding: EdgeInsets.zero,
                                    visualDensity: VisualDensity.compact,
                                    icon: Icon(Symbols.admin_panel_settings, size: 18, color: colorScheme.primary),
                                    onPressed: () => _openRoomModerationDialog(
                                      room,
                                      isPrimaryHost: isPrimaryHost,
                                    ),
                                  ),
                                if (isPrimaryHost)
                                  IconButton(
                                    tooltip: 'End Room',
                                    constraints: const BoxConstraints.tightFor(width: 32, height: 32),
                                    padding: EdgeInsets.zero,
                                    visualDensity: VisualDensity.compact,
                                    icon: Icon(Symbols.delete_outline, size: 18, color: colorScheme.error),
                                    onPressed: () => _closeRoom(room),
                                  ),
                                if (currentUser != null && flags.isCommunityReportingEnabled)
                                  IconButton(
                                    tooltip: 'Report Room',
                                    constraints: const BoxConstraints.tightFor(width: 32, height: 32),
                                    padding: EdgeInsets.zero,
                                    visualDensity: VisualDensity.compact,
                                    icon: Icon(Symbols.flag, size: 17, color: colorScheme.onSurfaceVariant),
                                    onPressed: () => showCommunityReportSheet(
                                      context,
                                      ref,
                                      targetType: 'watch_party',
                                      targetId: room.id,
                                      targetTitle: room.roomTitle,
                                      activeRoute: AppRoutes.watchParty,
                                    ),
                                  ),
                              ],
                            ],
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              ClipRRect(
                                borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(context, compact: true),
                                child: SizedBox(
                                  width: 58,
                                  height: 82,
                                  child: (coverUrl != null && coverUrl.isNotEmpty)
                                      ? AniNetworkImage(
                                          imageUrl: coverUrl,
                                          memCacheWidth: 180,
                                          fit: BoxFit.cover,
                                          showRetryOnError: false,
                                          errorWidget: Container(
                                            color: colorScheme.surfaceContainerHighest,
                                            child: const Icon(Symbols.movie),
                                          ),
                                        )
                                      : Container(
                                          color: colorScheme.surfaceContainerHighest,
                                          child: const Icon(Symbols.movie),
                                        ),
                                ),
                              ),
                              const SizedBox(width: AppSpacing.md),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      room.roomTitle,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: colorScheme.onSurface,
                                        fontSize: 15,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    InkWell(
                                      onTap: () => GuardedNavigation.openUserProfile(
                                        context,
                                        ref,
                                        identifier: room.hostHandle,
                                      ),
                                      child: Text(
                                        'Hosted by @${room.hostHandle} · Episode ${room.episodeNumber}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: colorScheme.onSurfaceVariant,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.md),

                          // Scrubber progress slider & controls
                          Row(
                            children: [
                              IconButton(
                                tooltip: canControlPlayback
                                    ? (_isPlaying ? 'Pause synchronized playback' : 'Resume synchronized playback')
                                    : 'Only the host (@${room.hostHandle}) controls room playback',
                                visualDensity: VisualDensity.compact,
                                icon: Icon(
                                  _isPlaying ? Symbols.pause_circle : Symbols.play_circle,
                                  color: canControlPlayback
                                      ? colorScheme.primary
                                      : colorScheme.onSurfaceVariant.withValues(alpha: 0.5),
                                  size: 28,
                                ),
                                onPressed: canControlPlayback
                                    ? () async {
                                        final nextPlay = !_isPlaying;
                                        setState(() => _isPlaying = nextPlay);
                                        final err = await ref
                                            .read(watchPartyRoomDetailProvider(activeId).notifier)
                                            .syncPlayback(nextPlay, _currentSeconds);
                                        if (err != null && context.mounted) {
                                          InAppNotification.error(context, err);
                                        }
                                        }
                                      : () => InAppNotification.info(
                                            context,
                                            'Only host @${room.hostHandle} can control playback.',
                                          ),
                                ),
                              Text(
                                _formatTime(_currentSeconds),
                                style: TextStyle(
                                  color: colorScheme.onSurface,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12.5,
                                  fontFeatures: const [FontFeature.tabularFigures()],
                                ),
                              ),
                              Expanded(
                                child: SliderTheme(
                                  data: SliderTheme.of(context).copyWith(
                                    trackHeight: 4,
                                    thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                                  ),
                                  child: Slider(
                                    value: _currentSeconds.toDouble().clamp(0, maxDur.toDouble()),
                                    max: maxDur.toDouble(),
                                    onChanged: canControlPlayback
                                        ? (val) => setState(() => _currentSeconds = val.round())
                                        : null,
                                    onChangeEnd: canControlPlayback
                                        ? (val) async {
                                            final err = await ref
                                                .read(watchPartyRoomDetailProvider(activeId).notifier)
                                                .syncPlayback(_isPlaying, val.round());
                                            if (err != null && context.mounted) {
                                              InAppNotification.error(context, err);
                                            }
                                          }
                                        : null,
                                  ),
                                ),
                              ),
                              Text(
                                _formatTime(maxDur),
                                style: TextStyle(
                                  color: colorScheme.onSurfaceVariant,
                                  fontSize: 11.5,
                                  fontFeatures: const [FontFeature.tabularFigures()],
                                ),
                              ),
                            ],
                          ),
                          if (room.companionYoutubeId != null && flags.isWatchPartyEmbedsEnabled) ...[
                            const SizedBox(height: AppSpacing.md),
                            YouTubeEmbedPlayer(
                              videoId: room.companionYoutubeId!,
                              startSeconds: _currentSeconds,
                              caption: 'Synced YouTube Companion',
                            ),
                          ],
                        ],
                      ),
                    );

                    final chatPane = GlassContainer(
                      enableBlur: false,
                      padding: EdgeInsets.zero,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(
                              AppSpacing.md,
                              10,
                              AppSpacing.md,
                              8,
                            ),
                            child: Row(
                              children: [
                                Icon(Symbols.chat_bubble, size: 16, color: colorScheme.primary),
                                const SizedBox(width: AppSpacing.sm),
                                Text(
                                  'Live Chat (${room.messages.length})',
                                  style: theme.textTheme.labelLarge?.copyWith(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const Spacer(),
                                Text(
                                  _formatTime(_currentSeconds),
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: colorScheme.onSurfaceVariant,
                                    fontFeatures: const [FontFeature.tabularFigures()],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Divider(height: 1, color: colorScheme.outlineVariant.withValues(alpha: 0.22)),
                          Expanded(
                            child: LayoutBuilder(
                              builder: (context, chatConstraints) {
                                final maxBubbleWidth = math.max(
                                  180.0,
                                  chatConstraints.maxWidth * 0.76,
                                );
                                return Stack(
                                  children: [
                                    if (room.messages.isEmpty)
                                      Center(
                                        child: Padding(
                                          padding: const EdgeInsets.all(AppSpacing.lg),
                                          child: Text(
                                            'No reactions yet — drop a reaction synced to ${_formatTime(_currentSeconds)}!',
                                            textAlign: TextAlign.center,
                                            style: theme.textTheme.bodyMedium?.copyWith(
                                              color: colorScheme.onSurfaceVariant,
                                            ),
                                          ),
                                        ),
                                      )
                                    else
                                      ListView.builder(
                                        controller: _chatScrollController,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: AppSpacing.md,
                                          vertical: AppSpacing.md,
                                        ),
                                        itemCount: room.messages.length,
                                        itemBuilder: (context, index) {
                                          final msg = room.messages[index];
                                          final prevSame = index > 0 &&
                                              room.messages[index - 1].userHandle == msg.userHandle;
                                          final nextSame = index + 1 < room.messages.length &&
                                              room.messages[index + 1].userHandle == msg.userHandle;
                                          final isSelf = currentUser != null &&
                                              currentUser.username == msg.userHandle;

                                          return _WatchPartyChatBubble(
                                            msg: msg,
                                            formattedTime: _formatTime(msg.timestampSeconds),
                                            isSelf: isSelf,
                                            prevSameSender: prevSame,
                                            nextSameSender: nextSame,
                                            maxBubbleWidth: maxBubbleWidth,
                                            onTapProfile: () =>
                                                GuardedNavigation.openUserProfile(
                                              context,
                                              ref,
                                              identifier: msg.userHandle,
                                            ),
                                            onJumpTimestamp: canControlPlayback
                                                ? () async {
                                                    setState(() => _currentSeconds = msg.timestampSeconds.clamp(0, maxDur));
                                                    await ref
                                                        .read(watchPartyRoomDetailProvider(activeId).notifier)
                                                        .syncPlayback(_isPlaying, _currentSeconds);
                                                  }
                                                : null,
                                          );
                                        },
                                      ),
                                    if (_showScrollToBottom && room.messages.isNotEmpty)
                                      Positioned(
                                        right: AppSpacing.md,
                                        bottom: AppSpacing.sm,
                                        child: Tooltip(
                                          message: 'Jump to latest messages',
                                          child: InkWell(
                                            borderRadius: BorderRadius.circular(AppRadius.pill),
                                            onTap: _jumpToLatestChat,
                                            child: Container(
                                              padding: const EdgeInsets.symmetric(
                                                horizontal: 10,
                                                vertical: 5,
                                              ),
                                              decoration: BoxDecoration(
                                                color: colorScheme.primary,
                                                borderRadius: BorderRadius.circular(AppRadius.pill),
                                                boxShadow: AppShadows.elevation1(context),
                                              ),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Icon(
                                                    Symbols.arrow_downward,
                                                    size: 13,
                                                    color: colorScheme.onPrimary,
                                                  ),
                                                  const SizedBox(width: 4),
                                                  Text(
                                                    'Latest',
                                                    style: TextStyle(
                                                      fontSize: 11,
                                                      fontWeight: FontWeight.w700,
                                                      color: colorScheme.onPrimary,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                  ],
                                );
                              },
                            ),
                          ),
                          Divider(height: 1, color: colorScheme.outlineVariant.withValues(alpha: 0.22)),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(
                              AppSpacing.md,
                              8,
                              AppSpacing.md,
                              10,
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                SizedBox(
                                  height: 28,
                                  child: ListView.separated(
                                    scrollDirection: Axis.horizontal,
                                    itemCount: 5,
                                    separatorBuilder: (_, _) => const SizedBox(width: 6),
                                    itemBuilder: (context, idx) {
                                      const reactions = [
                                        'Sakuga!',
                                        'Pain',
                                        'Plot Twist',
                                        'Peak Cinema',
                                        'HYPE',
                                      ];
                                      return AniFilterChip(
                                        label: reactions[idx],
                                        height: 26,
                                        onTap: () => _sendMessage(reactions[idx]),
                                      );
                                    },
                                  ),
                                ),
                                const SizedBox(height: 8),
                                if (ref.watch(
                                  featureFlagsProvider.select((f) => f.isCommunityGifChatEnabled),
                                ))
                                  ChatPendingAttachmentPreview(
                                    mediaUrl: _pendingMediaUrl,
                                    mediaType: _pendingMediaType,
                                    anime: _pendingAnime,
                                    onClearMedia: () => setState(() {
                                      _pendingMediaUrl = null;
                                      _pendingMediaType = null;
                                    }),
                                    onClearAnime: () => setState(() => _pendingAnime = null),
                                  ),
                                Container(
                                  padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
                                  decoration: BoxDecoration(
                                    color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.42),
                                    borderRadius: AniSurfaceStyle.panelBorderRadiusOf(context),
                                    border: Border.all(
                                      color: colorScheme.outlineVariant.withValues(alpha: 0.28),
                                    ),
                                  ),
                                  child: Row(
                                    crossAxisAlignment: CrossAxisAlignment.center,
                                    children: [
                                      Expanded(
                                        child: AniInputScrollGuard(
                                          child: TextField(
                                            controller: _chatController,
                                            scrollPhysics: aniInputScrollPhysics,
                                            style: theme.textTheme.bodyMedium?.copyWith(
                                              color: colorScheme.onSurface,
                                              fontSize: 13,
                                            ),
                                            onSubmitted: (_) => _sendMessage(),
                                            decoration:
                                                aniBorderlessInputDecoration(
                                              contentPadding:
                                                  const EdgeInsets.symmetric(
                                                      vertical: 7),
                                              hintText:
                                                  'Share reaction at ${_formatTime(_currentSeconds)}...',
                                              hintStyle: TextStyle(
                                                fontSize: 12.5,
                                                color: colorScheme.onSurfaceVariant
                                                    .withValues(alpha: 0.7),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                      if (ref.watch(
                                        featureFlagsProvider
                                            .select((f) => f.isCommunityGifChatEnabled),
                                      )) ...[
                                        Tooltip(
                                          message: 'Attach Animated GIF',
                                          child: InkWell(
                                            borderRadius: AniSurfaceStyle.buttonBorderRadiusOf(
                                              context,
                                              compact: true,
                                            ),
                                            onTap: () async {
                                              if (ref.read(currentUserProvider) == null) {
                                                InAppNotification.info(
                                                  context,
                                                  'Please sign in to send GIFs in Watch Party chat.',
                                                );
                                                return;
                                              }
                                              final picked =
                                                  await ChatMediaAttachmentSheet.pickGifOrImage(
                                                context,
                                                ref,
                                              );
                                              if (picked?.mediaUrl != null && mounted) {
                                                setState(() {
                                                  _pendingMediaUrl = picked!.mediaUrl;
                                                  _pendingMediaType = picked.mediaType;
                                                });
                                              }
                                            },
                                            child: Padding(
                                              padding: const EdgeInsets.all(6),
                                              child: Icon(
                                                Symbols.gif_box,
                                                size: 19,
                                                color: _pendingMediaUrl != null
                                                    ? colorScheme.primary
                                                    : colorScheme.onSurfaceVariant,
                                              ),
                                            ),
                                          ),
                                        ),
                                        Tooltip(
                                          message: 'Share Anime Card',
                                          child: InkWell(
                                            borderRadius: AniSurfaceStyle.buttonBorderRadiusOf(
                                              context,
                                              compact: true,
                                            ),
                                            onTap: () async {
                                              if (ref.read(currentUserProvider) == null) {
                                                InAppNotification.info(
                                                  context,
                                                  'Please sign in to share anime in chat.',
                                                );
                                                return;
                                              }
                                              final picked =
                                                  await ChatMediaAttachmentSheet.pickAnimeSnippet(
                                                context,
                                                ref,
                                              );
                                              if (picked != null && mounted) {
                                                setState(() => _pendingAnime = picked);
                                              }
                                            },
                                            child: Padding(
                                              padding: const EdgeInsets.all(6),
                                              child: Icon(
                                                Symbols.movie,
                                                size: 18,
                                                color: _pendingAnime != null
                                                    ? colorScheme.primary
                                                    : colorScheme.onSurfaceVariant,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                      const SizedBox(width: 4),
                                      Tooltip(
                                        message: 'Send reaction',
                                        child: Material(
                                          color: colorScheme.primary,
                                          borderRadius: AniSurfaceStyle.buttonBorderRadiusOf(
                                            context,
                                            compact: true,
                                          ),
                                          child: InkWell(
                                            borderRadius: AniSurfaceStyle.buttonBorderRadiusOf(
                                              context,
                                              compact: true,
                                            ),
                                            onTap: () => _sendMessage(),
                                            child: SizedBox(
                                              width: AppDimensions.controlSm,
                                              height: AppDimensions.controlSm,
                                              child: Center(
                                                child: Icon(
                                                  Symbols.send,
                                                  size: 16,
                                                  color: colorScheme.onPrimary,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );

                    return LayoutBuilder(
                      builder: (context, roomConstraints) {
                        final isSplit = roomConstraints.maxWidth >= AppBreakpoints.compactDesktop;
                        if (isSplit) {
                          final playerColWidth = roomConstraints.maxWidth >= 1200 ? 400.0 : 340.0;
                          return Padding(
                            padding: const EdgeInsets.all(AppSpacing.md),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                SizedBox(
                                  width: playerColWidth,
                                  child: SingleChildScrollView(
                                    child: playerHeaderCard,
                                  ),
                                ),
                                const SizedBox(width: AppSpacing.md),
                                Expanded(child: chatPane),
                              ],
                            ),
                          );
                        }

                        return Padding(
                          padding: const EdgeInsets.fromLTRB(
                            AppSpacing.md,
                            AppSpacing.sm,
                            AppSpacing.md,
                            AppSpacing.md,
                          ),
                          child: Column(
                            children: [
                              playerHeaderCard,
                              const SizedBox(height: AppSpacing.sm),
                              Expanded(child: chatPane),
                            ],
                          ),
                        );
                      },
                    );
                  },
                ),
        ),
      ),
    );
  }

  Widget _buildLobbyView(
    BuildContext context,
    List<WatchPartyRoomModel> rooms,
    dynamic currentUser,
  ) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return RefreshIndicator(
      onRefresh: () async => ref.invalidate(watchPartyRoomsProvider),
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const CommunityActivityStrip(activeId: 'watch_party'),
          GlassContainer(
            gradient: AppSurfaces.cardGradient(context, accentColor: colorScheme.primary),
            padding: const EdgeInsets.all(18),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Watch Party Lobby (${rooms.length} Live)',
                        style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Join a synchronized episode room or host your own watchalong.',
                        style: theme.textTheme.bodySmall?.copyWith(color: colorScheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                IconButton(
                  tooltip: 'Refresh Rooms',
                  icon: const Icon(Symbols.refresh),
                  onPressed: () => ref.invalidate(watchPartyRoomsProvider),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          ...rooms.map((room) {
            final canManage = currentUser != null &&
                (currentUser.username == room.hostHandle || currentUser.isAdmin == true);
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: InkWell(
                borderRadius: AniSurfaceStyle.cardBorderRadiusOf(context),
                onTap: () => _setActiveRoom(room.id),
                child: GlassContainer(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      ClipRRect(
                        borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(context, compact: true),
                        child: SizedBox(
                          width: 54,
                          height: 76,
                          child: (room.animeCover != null && room.animeCover!.isNotEmpty)
                              ? AniNetworkImage(
                                  imageUrl: room.animeCover!,
                                  memCacheWidth: 162,
                                  fit: BoxFit.cover,
                                  showRetryOnError: false,
                                  errorWidget: Container(
                                    color: colorScheme.surfaceContainerHighest,
                                    child: const Icon(Symbols.movie),
                                  ),
                                )
                              : Container(
                                  color: colorScheme.surfaceContainerHighest,
                                  child: const Icon(Symbols.movie),
                                ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              room.roomTitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${room.animeTitle} · Ep ${room.episodeNumber}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall,
                            ),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              children: [
                                Text(
                                  '@${room.hostHandle}',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: colorScheme.primary,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  '${room.memberCount} watching',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                                ),
                                Text(
                                  room.isPlaying ? 'PLAYING' : 'PAUSED',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                    color: room.isPlaying
                                        ? AppColors.adaptAccent(context, const Color(0xFF10B981))
                                        : AppColors.adaptAccent(context, const Color(0xFFF59E0B)),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (canManage)
                        IconButton(
                          tooltip: 'End Room',
                          icon: Icon(Symbols.delete_outline, size: 18, color: colorScheme.error),
                          onPressed: () => _closeRoom(room),
                        ),
                      AniButton.tonal(
                        size: AniButtonSize.small,
                        label: 'Join',
                        onPressed: () => _setActiveRoom(room.id),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
        ],
      ),
    );
  }
  Future<void> _openRoomModerationDialog(
    WatchPartyRoomModel room, {
    required bool isPrimaryHost,
  }) async {
    final handleCtrl = TextEditingController();
    await AniDialog.show<void>(
      context: context,
      icon: Symbols.admin_panel_settings,
      title: 'Room Co-Hosts & Moderation',
      maxWidth: 440,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AniTextField(
            controller: handleCtrl,
            labelText: 'Participant @username',
            hintText: 'Enter username handle...',
            prefixIcon: Symbols.person,
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (isPrimaryHost)
                AniButton.tonal(
                  size: AniButtonSize.small,
                  icon: Symbols.person_add,
                  label: 'Add Co-Host',
                  onPressed: () async {
                    final u = handleCtrl.text.trim();
                    if (u.isEmpty) return;
                    final err = await ref
                        .read(watchPartyRoomDetailProvider(room.id).notifier)
                        .manageCoHost(u, 'add');
                    if (!mounted) return;
                    if (err == null) {
                      InAppNotification.success(context, '@$u added as co-host.');
                      handleCtrl.clear();
                    } else {
                      InAppNotification.error(context, err);
                    }
                  },
                ),
              AniButton.outline(
                size: AniButtonSize.small,
                customColor: Theme.of(context).colorScheme.error,
                icon: Symbols.block,
                label: 'Kick & Ban',
                onPressed: () async {
                  final u = handleCtrl.text.trim();
                  if (u.isEmpty) return;
                  final err = await ref
                      .read(watchPartyRoomDetailProvider(room.id).notifier)
                      .kickParticipant(u, ban: true);
                  if (!mounted) return;
                  if (err == null) {
                    InAppNotification.info(context, 'Removed @$u from watch party.');
                    handleCtrl.clear();
                  } else {
                    InAppNotification.error(context, err);
                  }
                },
              ),
            ],
          ),
          if (room.coHostHandles.isNotEmpty) ...[
            const SizedBox(height: 14),
            Text(
              'Active Co-Hosts',
              style: Theme.of(context).textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: room.coHostHandles.map((ch) {
                return InputChip(
                  label: Text('@$ch'),
                  onDeleted: isPrimaryHost
                      ? () async {
                          await ref
                              .read(watchPartyRoomDetailProvider(room.id).notifier)
                              .manageCoHost(ch, 'remove');
                        }
                      : null,
                );
              }).toList(),
            ),
          ],
        ],
      ),
      actionsBuilder: (dialogCtx) => [
        AniButton.ghost(
          label: 'Done',
          onPressed: () => AniDialog.pop<void>(dialogCtx),
        ),
      ],
    );
    Future.delayed(const Duration(milliseconds: 250), handleCtrl.dispose);
  }
}

class _WatchPartyChatBubble extends StatelessWidget {
  final WatchPartyChatMessageModel msg;
  final String formattedTime;
  final bool isSelf;
  final bool prevSameSender;
  final bool nextSameSender;
  final double maxBubbleWidth;
  final VoidCallback? onTapProfile;
  final VoidCallback? onJumpTimestamp;

  const _WatchPartyChatBubble({
    required this.msg,
    required this.formattedTime,
    required this.isSelf,
    required this.prevSameSender,
    required this.nextSameSender,
    required this.maxBubbleWidth,
    this.onTapProfile,
    this.onJumpTimestamp,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final baseR = Radius.circular(AniSurfaceStyle.panelRadiusOf(context));
    const tightR = Radius.circular(4);

    final borderRadius = isSelf
        ? BorderRadius.only(
            topLeft: baseR,
            bottomLeft: baseR,
            topRight: prevSameSender ? tightR : baseR,
            bottomRight: nextSameSender ? tightR : baseR,
          )
        : BorderRadius.only(
            topRight: baseR,
            bottomRight: baseR,
            topLeft: prevSameSender ? tightR : baseR,
            bottomLeft: nextSameSender ? tightR : baseR,
          );

    return Padding(
      padding: EdgeInsets.only(top: prevSameSender ? 3 : 10),
      child: Align(
        alignment: isSelf ? Alignment.centerRight : Alignment.centerLeft,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxBubbleWidth),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
            decoration: BoxDecoration(
              color: isSelf
                  ? cs.primary.withValues(alpha: isDark ? 0.22 : 0.14)
                  : cs.surfaceContainerHighest.withValues(alpha: 0.45),
              borderRadius: borderRadius,
              border: Border.all(
                color: isSelf
                    ? cs.primary.withValues(alpha: 0.34)
                    : cs.outlineVariant.withValues(alpha: 0.22),
              ),
            ),
            child: Column(
              crossAxisAlignment: isSelf ? CrossAxisAlignment.end : CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!prevSameSender) ...[
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: InkWell(
                          onTap: onTapProfile,
                          child: Text(
                            isSelf ? 'You' : '@${msg.userHandle}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: isSelf ? cs.primary : cs.onSurface,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      InkWell(
                        borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                        onTap: onJumpTimestamp,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                          decoration: BoxDecoration(
                            color: cs.primary.withValues(alpha: 0.12),
                            borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                          ),
                          child: Text(
                            formattedTime,
                            style: TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w700,
                              color: cs.primary,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                ],
                if (msg.message.trim().isNotEmpty)
                  Text(
                    msg.message,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: cs.onSurface,
                      fontSize: 13,
                      height: 1.35,
                    ),
                  ),
                if (msg.mediaUrl != null) ...[
                  if (msg.message.trim().isNotEmpty) const SizedBox(height: 6),
                  InkWell(
                    borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(context, compact: true),
                    onTap: () => showPostMediaLightbox(
                      context,
                      slides: [
                        PostMediaSlide(
                          id: 'wp_media_${msg.id}',
                          kind: msg.mediaType ?? PostMediaSlide.inferMediaKind(msg.mediaUrl!),
                          url: msg.mediaUrl!,
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(context, compact: true),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 240, maxHeight: 190),
                        child: Stack(
                          children: [
                            AniNetworkImage(
                              imageUrl: msg.mediaUrl!,
                              fit: BoxFit.contain,
                              showRetryOnError: false,
                            ),
                            if (msg.mediaType == 'gif')
                              Positioned(
                                left: 6,
                                bottom: 6,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: Colors.black.withValues(alpha: 0.72),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: const Text(
                                    'GIF',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
                if (msg.linkedAnime != null) ...[
                  if (msg.message.trim().isNotEmpty || msg.mediaUrl != null)
                    const SizedBox(height: 8),
                  SharedAnimeEmbedCard(
                    anime: msg.linkedAnime!,
                    accentColor: cs.primary,
                    compact: true,
                    headerLabel: 'SHARED ANIME',
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
