import 'dart:async';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_breakpoints.dart';
import 'package:anitrack/core/l10n/app_locale.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/core/theme/app_colors.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/community/models/watch_party_model.dart';
import 'package:anitrack/features/community/providers/watch_party_provider.dart';
import 'package:anitrack/features/discover/providers/discover_providers.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/models/anime_model.dart';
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
  bool _isPlaying = false;
  bool _isAppActive = true;

  @override
  void initState() {
    super.initState();
    _activeRoomId = widget.initialRoomId;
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
        setState(() {
          _currentSeconds = (_currentSeconds + 1) % (24 * 60);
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
      ref.read(watchPartyRoomDetailProvider(rid).notifier).fetchRoom();
    });
  }

  void _syncFromRoom(WatchPartyRoomModel room, {required bool canControlPlayback}) {
    final isInitialRoomSync = _syncedRoomId != room.id;
    final drift = (room.currentTimestampSeconds - _currentSeconds).abs();
    final needsSync = isInitialRoomSync ||
        (!canControlPlayback && (room.isPlaying != _isPlaying || drift >= 3));
    if (!needsSync) return;
    _syncedRoomId = room.id;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() {
        _currentSeconds = room.currentTimestampSeconds.clamp(0, 24 * 60);
        _isPlaying = room.isPlaying;
      });
    });
  }

  @override
  void dispose() {
    _lifecycleListener.dispose();
    _pauseTimers();
    _chatController.dispose();
    _chatScrollController.dispose();
    super.dispose();
  }

  String _formatTime(int seconds) {
    final m = (seconds ~/ 60).toString().padLeft(2, '0');
    final s = (seconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  Future<void> _sendMessage([String? quickReaction]) async {
    final user = ref.read(currentUserProvider);
    if (user == null) {
      AniToast.info(context, 'Please sign in to chat in the watch party.');
      context.push(AppRoutes.login);
      return;
    }
    final roomId = _activeRoomId;
    if (roomId == null) return;
    final text = quickReaction ?? _chatController.text.trim();
    if (text.isEmpty) return;

    if (quickReaction == null) _chatController.clear();
    final err = await ref
        .read(watchPartyRoomDetailProvider(roomId).notifier)
        .sendChatMessage(text, _currentSeconds);
    if (!mounted) return;
    if (err != null) {
      AniToast.error(context, err);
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
      AniToast.info(context, 'Please sign in to host a watch party room.');
      context.push(AppRoutes.login);
      return;
    }

    final trending = ref.read(discoverBundleProvider).valueOrNull?.trending ?? const <AnimeModel>[];
    AnimeModel? selectedAnime = trending.isNotEmpty ? trending.first : null;
    final titleCtrl = TextEditingController(
      text: selectedAnime != null ? '${selectedAnime.displayTitle} Watchalong' : 'Evening Watch Party',
    );
    final epCtrl = TextEditingController(text: '1');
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
              borderRadius: BorderRadius.circular(12),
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
            if (title.length < 3) {
              AniToast.warning(dialogCtx, 'Room title must be at least 3 characters.');
              return;
            }
            if (anime == null) {
              AniToast.warning(dialogCtx, 'Please select an anime for the watch party.');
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
                },
              );
              final room = WatchPartyRoomModel.fromJson(res.data as Map<String, dynamic>);
              if (!dialogCtx.mounted) return;
              AniDialog.pop<WatchPartyRoomModel>(dialogCtx, room);
            } on DioException catch (e) {
              creating = false;
              final detail = (e.response?.data is Map) ? (e.response?.data['detail']?.toString()) : null;
              if (dialogCtx.mounted) {
                AniToast.error(dialogCtx, detail ?? 'Failed to create watch party room.');
              }
            } catch (_) {
              creating = false;
              if (dialogCtx.mounted) {
                AniToast.error(dialogCtx, 'Failed to create watch party room.');
              }
            }
          },
        ),
      ],
    );

    Future.delayed(const Duration(milliseconds: 300), () {
      titleCtrl.dispose();
      epCtrl.dispose();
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
      AniToast.success(context, 'Watch party room closed');
    } else {
      AniToast.error(context, err);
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
        title: Row(
          children: [
            Icon(
              Symbols.group_work,
              color: AppColors.adaptAccent(context, Colors.amber),
              size: 22,
            ),
            const SizedBox(width: 8),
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
        actions: [
          if (activeId != null)
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: AniButton.ghost(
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
                  maxWidth: MediaQuery.sizeOf(context).width < 460 ? 120 : 190,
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
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: AppBreakpoints.maxContentWidth),
          child: activeId == null
              ? allRoomsState.when(
                  loading: () => const Center(child: CircularProgressIndicator()),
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
                  loading: () => const Center(child: CircularProgressIndicator()),
                  error: (err, _) => ErrorStateWidget.fromError(
                    error: err,
                    subject: 'watch party room',
                    onRetry: () => ref.invalidate(watchPartyRoomDetailProvider(activeId)),
                  ),
                  data: (room) {
                    final canControlPlayback = currentUser != null &&
                        (currentUser.username == room.hostHandle || currentUser.isAdmin);
                    _syncFromRoom(room, canControlPlayback: canControlPlayback);
                    final coverUrl = room.animeCover;

                    return Column(
                      children: [
                        // 1. Synced Companion Video & Timeline Header Card
                        Padding(
                          padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
                          child: GlassContainer(
                            width: double.infinity,
                            borderRadius: BorderRadius.circular(18),
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              children: [
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(10),
                                      child: SizedBox(
                                        width: 60,
                                        height: 84,
                                        child: (coverUrl != null && coverUrl.isNotEmpty)
                                            ? CachedNetworkImage(
                                                imageUrl: coverUrl,
                                                fit: BoxFit.cover,
                                                errorWidget: (_, _, _) => Container(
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
                                          Row(
                                            children: [
                                              Flexible(
                                                child: Container(
                                                  padding: const EdgeInsets.symmetric(
                                                    horizontal: 8,
                                                    vertical: 3,
                                                  ),
                                                  decoration: BoxDecoration(
                                                    color: Colors.redAccent.withValues(alpha: 0.14),
                                                    borderRadius: BorderRadius.circular(8),
                                                  ),
                                                  child: Row(
                                                    mainAxisSize: MainAxisSize.min,
                                                    children: [
                                                      Container(
                                                        width: 6,
                                                        height: 6,
                                                        decoration: const BoxDecoration(
                                                          color: Colors.redAccent,
                                                          shape: BoxShape.circle,
                                                        ),
                                                      ),
                                                      const SizedBox(width: 6),
                                                      const Flexible(
                                                        child: Text(
                                                          'SYNCED LIVE COMPANION',
                                                          maxLines: 1,
                                                          overflow: TextOverflow.ellipsis,
                                                          style: TextStyle(
                                                            color: Colors.redAccent,
                                                            fontSize: 9,
                                                            fontWeight: FontWeight.w900,
                                                            letterSpacing: 0.5,
                                                          ),
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              Icon(
                                                Symbols.person,
                                                size: 16,
                                                color: colorScheme.onSurfaceVariant,
                                              ),
                                              const SizedBox(width: 4),
                                              Text(
                                                '${room.memberCount} watching',
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  color: colorScheme.onSurfaceVariant,
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 6),
                                          Text(
                                            room.roomTitle,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              color: colorScheme.onSurface,
                                              fontSize: 15,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            'Hosted by @${room.hostHandle} · Episode ${room.episodeNumber}',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              color: colorScheme.onSurfaceVariant,
                                              fontSize: 12,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: 'Sync now',
                                      visualDensity: VisualDensity.compact,
                                      icon: const Icon(Symbols.refresh, size: 18),
                                      onPressed: () => ref
                                          .read(watchPartyRoomDetailProvider(activeId).notifier)
                                          .fetchRoom(),
                                    ),
                                    if (canControlPlayback)
                                      IconButton(
                                        tooltip: 'End Room',
                                        visualDensity: VisualDensity.compact,
                                        icon: Icon(Symbols.delete_outline, size: 18, color: colorScheme.error),
                                        onPressed: () => _closeRoom(room),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 12),

                                // Scrubber progress slider & controls
                                Row(
                                  children: [
                                    Tooltip(
                                      message: canControlPlayback
                                          ? (_isPlaying ? 'Pause synchronized playback' : 'Resume synchronized playback')
                                          : 'Only the host (@${room.hostHandle}) controls room playback',
                                      child: IconButton(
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
                                                  AniToast.error(context, err);
                                                }
                                              }
                                            : () => AniToast.info(
                                                  context,
                                                  'Only host @${room.hostHandle} can control playback.',
                                                ),
                                      ),
                                    ),
                                    Text(
                                      _formatTime(_currentSeconds),
                                      style: TextStyle(
                                        color: colorScheme.onSurface,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 13,
                                      ),
                                    ),
                                    Expanded(
                                      child: SliderTheme(
                                        data: SliderTheme.of(context).copyWith(
                                          trackHeight: 4,
                                          thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                                        ),
                                        child: Slider(
                                          value: _currentSeconds.toDouble().clamp(0, 24 * 60),
                                          max: 24 * 60,
                                          onChanged: canControlPlayback
                                              ? (val) => setState(() => _currentSeconds = val.round())
                                              : null,
                                          onChangeEnd: canControlPlayback
                                              ? (val) async {
                                                  final err = await ref
                                                      .read(watchPartyRoomDetailProvider(activeId).notifier)
                                                      .syncPlayback(_isPlaying, val.round());
                                                  if (err != null && context.mounted) {
                                                    AniToast.error(context, err);
                                                  }
                                                }
                                              : null,
                                        ),
                                      ),
                                    ),
                                    Text(
                                      '24:00',
                                      style: TextStyle(
                                        color: colorScheme.onSurfaceVariant,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),

                        // 2. Real-time Live Reaction Feed
                        Expanded(
                          child: room.messages.isEmpty
                              ? Center(
                                  child: Text(
                                    'No reactions yet — drop a reaction synced to ${_formatTime(_currentSeconds)}!',
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      color: colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                )
                              : ListView.builder(
                                  controller: _chatScrollController,
                                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                                  itemCount: room.messages.length,
                                  itemBuilder: (context, index) {
                                    final msg = room.messages[index];
                                    return Padding(
                                      padding: const EdgeInsets.symmetric(vertical: 6),
                                      child: Row(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                              vertical: 2,
                                            ),
                                            decoration: BoxDecoration(
                                              color: colorScheme.surfaceContainerHighest,
                                              borderRadius: BorderRadius.circular(6),
                                            ),
                                            child: Text(
                                              _formatTime(msg.timestampSeconds),
                                              style: TextStyle(
                                                fontSize: 10,
                                                fontWeight: FontWeight.bold,
                                                color: colorScheme.primary,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: RichText(
                                              text: TextSpan(
                                                style: theme.textTheme.bodyMedium,
                                                children: [
                                                  TextSpan(
                                                    text: '${msg.userHandle}: ',
                                                    style: const TextStyle(
                                                      fontWeight: FontWeight.bold,
                                                      fontSize: 13,
                                                    ),
                                                  ),
                                                  TextSpan(
                                                    text: msg.message,
                                                    style: const TextStyle(fontSize: 13),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    );
                                  },
                                ),
                        ),

                        // 3. Quick Reaction Tags & Chat Input Bar
                        Padding(
                          padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                          child: GlassContainer(
                            borderRadius: BorderRadius.circular(18),
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                            child: Column(
                              children: [
                                SingleChildScrollView(
                                  scrollDirection: Axis.horizontal,
                                  child: Row(
                                    children: ['Sakuga!', 'Pain', 'Plot Twist', 'Peak Cinema', 'HYPE']
                                        .map((r) {
                                      return Padding(
                                        padding: const EdgeInsets.only(right: 8, bottom: 6),
                                        child: ActionChip(
                                          label: Text(r, style: const TextStyle(fontSize: 11)),
                                          onPressed: () => _sendMessage(r),
                                        ),
                                      );
                                    }).toList(),
                                  ),
                                ),
                                Row(
                                  children: [
                                    Expanded(
                                      child: AniTextField(
                                        controller: _chatController,
                                        hintText:
                                            'Share reaction at ${_formatTime(_currentSeconds)}...',
                                        onSubmitted: (_) => _sendMessage(),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    IconButton.filled(
                                      tooltip: 'Send reaction',
                                      icon: const Icon(Symbols.send, size: 18),
                                      onPressed: () => _sendMessage(),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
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
          GlassContainer(
            borderRadius: BorderRadius.circular(18),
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
                borderRadius: BorderRadius.circular(16),
                onTap: () => _setActiveRoom(room.id),
                child: GlassContainer(
                  borderRadius: BorderRadius.circular(16),
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: SizedBox(
                          width: 54,
                          height: 76,
                          child: (room.animeCover != null && room.animeCover!.isNotEmpty)
                              ? CachedNetworkImage(
                                  imageUrl: room.animeCover!,
                                  memCacheWidth: 162,
                                  memCacheHeight: 228,
                                  fit: BoxFit.cover,
                                  errorWidget: (_, _, _) => Container(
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
                                    color: room.isPlaying ? Colors.greenAccent : Colors.amber,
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
}
