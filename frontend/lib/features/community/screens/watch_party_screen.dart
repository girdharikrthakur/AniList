import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/features/community/providers/watch_party_provider.dart';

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
  late String _activeRoomId;
  final TextEditingController _chatController = TextEditingController();
  final ScrollController _chatScrollController = ScrollController();
  Timer? _localPlaybackTimer;
  int _currentSeconds = 420;
  bool _isPlaying = true;

  @override
  void initState() {
    super.initState();
    _activeRoomId = widget.initialRoomId ?? 'room_1';
    _startLocalPlaybackTicker();
  }

  void _startLocalPlaybackTicker() {
    _localPlaybackTimer?.cancel();
    _localPlaybackTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_isPlaying && mounted) {
        setState(() {
          _currentSeconds = (_currentSeconds + 1) % (24 * 60);
        });
      }
    });
  }

  @override
  void dispose() {
    _localPlaybackTimer?.cancel();
    _chatController.dispose();
    _chatScrollController.dispose();
    super.dispose();
  }

  String _formatTime(int seconds) {
    final m = (seconds ~/ 60).toString().padLeft(2, '0');
    final s = (seconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  void _sendMessage([String? quickReaction]) {
    final text = quickReaction ?? _chatController.text.trim();
    if (text.isEmpty) return;
    ref.read(watchPartyRoomDetailProvider(_activeRoomId).notifier).sendChatMessage(
          text,
          _currentSeconds,
        );
    if (quickReaction == null) _chatController.clear();

    Future.delayed(const Duration(milliseconds: 100), () {
      if (_chatScrollController.hasClients) {
        _chatScrollController.animateTo(
          _chatScrollController.position.maxScrollExtent + 60,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final roomState = ref.watch(watchPartyRoomDetailProvider(_activeRoomId));
    final allRoomsState = ref.watch(watchPartyRoomsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Row(
          children: [
            Icon(Symbols.group_work, color: Colors.amber, size: 22),
            SizedBox(width: 8),
            Text('Synced Watch Party Room', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          ],
        ),
        actions: [
          allRoomsState.when(
            data: (rooms) {
              if (rooms.length <= 1) return const SizedBox.shrink();
              return Padding(
                padding: const EdgeInsets.only(right: 12),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: rooms.any((r) => r.id == _activeRoomId) ? _activeRoomId : rooms.first.id,
                    icon: const Icon(Symbols.meeting_room, size: 18),
                    items: rooms.map((r) {
                      return DropdownMenuItem<String>(
                        value: r.id,
                        child: Text(
                          r.roomTitle,
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                        ),
                      );
                    }).toList(),
                    onChanged: (newId) {
                      if (newId != null && newId != _activeRoomId) {
                        setState(() {
                          _activeRoomId = newId;
                        });
                      }
                    },
                  ),
                ),
              );
            },
            loading: () => const SizedBox.shrink(),
            error: (_, _) => const SizedBox.shrink(),
          ),
        ],
      ),
      body: roomState.when(
        data: (room) {
          return Column(
            children: [
              // 1. Synced Companion Video & Timeline Header Card
              Container(
                width: double.infinity,
                decoration: BoxDecoration(
                  color: const Color(0xFF0F0F1A),
                  border: Border(
                    bottom: BorderSide(
                      color: colorScheme.outlineVariant.withValues(alpha: 0.3),
                    ),
                  ),
                ),
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Cover thumbnail
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: SizedBox(
                            width: 60,
                            height: 84,
                            child: CachedNetworkImage(
                              imageUrl: room.animeCover ?? '',
                              fit: BoxFit.cover,
                              errorWidget: (_, _, _) => Container(color: Colors.black26),
                            ),
                          ),
                        ),
                        const SizedBox(width: 14),

                        // Room details & sync status
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: Colors.redAccent.withValues(alpha: 0.2),
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(color: Colors.redAccent.withValues(alpha: 0.5)),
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
                                        const Text(
                                          'SYNCED LIVE COMPANION',
                                          style: TextStyle(
                                            color: Colors.redAccent,
                                            fontSize: 9,
                                            fontWeight: FontWeight.w900,
                                            letterSpacing: 0.5,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const Spacer(),
                                  Icon(Symbols.person, size: 16, color: colorScheme.onSurfaceVariant),
                                  const SizedBox(width: 4),
                                  Text(
                                    '${room.memberCount} watching',
                                    style: TextStyle(fontSize: 12, color: colorScheme.onSurfaceVariant),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                room.roomTitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Hosted by @${room.hostHandle} • Episode ${room.episodeNumber}',
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    // Scrubber progress slider & controls
                    Row(
                      children: [
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          icon: Icon(_isPlaying ? Symbols.pause_circle : Symbols.play_circle, color: colorScheme.primary, size: 28),
                          onPressed: () {
                            setState(() => _isPlaying = !_isPlaying);
                            ref.read(watchPartyRoomDetailProvider(_activeRoomId).notifier).syncPlayback(_isPlaying, _currentSeconds);
                          },
                        ),
                        Text(
                          _formatTime(_currentSeconds),
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                        ),
                        Expanded(
                          child: SliderTheme(
                            data: SliderTheme.of(context).copyWith(
                              trackHeight: 4,
                              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                            ),
                            child: Slider(
                              value: _currentSeconds.toDouble(),
                              max: 24 * 60,
                              onChanged: (val) {
                                setState(() => _currentSeconds = val.round());
                              },
                              onChangeEnd: (val) {
                                ref.read(watchPartyRoomDetailProvider(_activeRoomId).notifier).syncPlayback(_isPlaying, val.round());
                              },
                            ),
                          ),
                        ),
                        const Text(
                          '24:00',
                          style: TextStyle(color: Colors.white54, fontSize: 12),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              // 2. Real-time Live Reaction Feed
              Expanded(
                child: ListView.builder(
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
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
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
                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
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

              // 3. Quick Reaction Emojis & Chat Input Bar
              Container(
                decoration: BoxDecoration(
                  color: colorScheme.surface,
                  border: Border(
                    top: BorderSide(
                      color: colorScheme.outlineVariant.withValues(alpha: 0.3),
                    ),
                  ),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                child: Column(
                  children: [
                    // Quick Reaction Tags
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: ['Sakuga!', 'Pain', 'Plot Twist', 'Peak Cinema', 'HYPE'].map((r) {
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

                    // Chat Input
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _chatController,
                            decoration: InputDecoration(
                              hintText: 'Share reaction at ${_formatTime(_currentSeconds)}...',
                              hintStyle: const TextStyle(fontSize: 13),
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(24)),
                              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                            ),
                            onSubmitted: (_) => _sendMessage(),
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton.filled(
                          icon: const Icon(Symbols.send, size: 18),
                          onPressed: () => _sendMessage(),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(child: Text('Failed to load watch party room: $err')),
      ),
    );
  }
}
