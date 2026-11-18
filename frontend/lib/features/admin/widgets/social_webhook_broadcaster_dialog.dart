import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/shared/design_system/design_system.dart';

class SocialWebhookBroadcasterDialog extends ConsumerStatefulWidget {
  const SocialWebhookBroadcasterDialog({super.key});

  static Future<void> show(BuildContext context) {
    return showDialog(
      context: context,
      builder: (context) => Dialog(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 580),
          child: const SocialWebhookBroadcasterDialog(),
        ),
      ),
    );
  }

  @override
  ConsumerState<SocialWebhookBroadcasterDialog> createState() => _SocialWebhookBroadcasterDialogState();
}

class _SocialWebhookBroadcasterDialogState extends ConsumerState<SocialWebhookBroadcasterDialog> {
  final TextEditingController _titleController = TextEditingController(text: 'AniTrack Premiere Spotlight');
  final TextEditingController _messageController = TextEditingController(
    text: 'A new episode has just aired and is trending on AniTrack! Check out ratings and community reactions now.',
  );
  bool _discordEnabled = true;
  bool _telegramEnabled = true;
  bool _testMode = true;
  bool _isBroadcasting = false;
  List<Map<String, dynamic>>? _lastResults;
  String? _errorMessage;

  @override
  void dispose() {
    _titleController.dispose();
    _messageController.dispose();
    super.dispose();
  }

  Future<void> _dispatchBroadcast() async {
    final title = _titleController.text.trim();
    final message = _messageController.text.trim();
    if (title.isEmpty || message.isEmpty) return;

    final platforms = <String>[];
    if (_discordEnabled) platforms.add('discord');
    if (_telegramEnabled) platforms.add('telegram');
    if (platforms.isEmpty) return;

    setState(() {
      _isBroadcasting = true;
      _errorMessage = null;
      _lastResults = null;
    });

    try {
      final dio = ref.read(dioProvider);
      final res = await dio.post(
        '/admin/webhooks/broadcast',
        data: {
          'title': title,
          'message': message,
          'target_platforms': platforms,
          'test_mode': _testMode,
        },
      );
      final data = res.data as Map<String, dynamic>;
      final rawResults = (data['results'] as List<dynamic>?) ?? [];
      setState(() {
        _lastResults = rawResults.map((e) => e as Map<String, dynamic>).toList();
      });
    } catch (e) {
      setState(() {
        _errorMessage = e.toString();
      });
    } finally {
      if (mounted) setState(() => _isBroadcasting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(Symbols.campaign, color: colorScheme.onPrimaryContainer, size: 24),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Social Webhook Broadcaster',
                      style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                    ),
                    Text(
                      'Dispatch rich embeds & announcements to Discord & Telegram',
                      style: theme.textTheme.bodySmall?.copyWith(color: colorScheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Symbols.close),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Divider(),
          const SizedBox(height: 16),

          Text('Broadcast Headline', style: theme.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          TextField(
            controller: _titleController,
            decoration: InputDecoration(
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            ),
          ),
          const SizedBox(height: 14),

          Text('Announcement Message', style: theme.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          TextField(
            controller: _messageController,
            maxLines: 3,
            decoration: InputDecoration(
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
              contentPadding: const EdgeInsets.all(12),
            ),
          ),
          const SizedBox(height: 14),

          Row(
            children: [
              FilterChip(
                avatar: const Icon(Symbols.forum, size: 16),
                label: const Text('Discord Webhook'),
                selected: _discordEnabled,
                onSelected: (val) => setState(() => _discordEnabled = val),
              ),
              const SizedBox(width: 10),
              FilterChip(
                avatar: const Icon(Symbols.send, size: 16),
                label: const Text('Telegram Channel'),
                selected: _telegramEnabled,
                onSelected: (val) => setState(() => _telegramEnabled = val),
              ),
              const Spacer(),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Test Mode', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                  const SizedBox(width: 6),
                  Switch.adaptive(
                    value: _testMode,
                    onChanged: (val) => setState(() => _testMode = val),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),

          if (_lastResults != null) ...[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.green.withValues(alpha: 0.4)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Symbols.check_circle, color: Colors.green, size: 18),
                      SizedBox(width: 8),
                      Text('Broadcast Complete', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ..._lastResults!.map((r) {
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(
                        children: [
                          Text('• ${r['platform']}: ', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12)),
                          Expanded(
                            child: Text(
                              '${r['status']} (${r['detail']})',
                              style: TextStyle(fontSize: 12, color: colorScheme.onSurfaceVariant),
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                ],
              ),
            ),
            const SizedBox(height: 16),
          ],

          if (_errorMessage != null) ...[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: colorScheme.errorContainer,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(_errorMessage!, style: TextStyle(color: colorScheme.onErrorContainer, fontSize: 12)),
            ),
            const SizedBox(height: 16),
          ],

          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              AniButton.ghost(
                onPressed: () => Navigator.of(context).pop(),
                label: 'Close',
              ),
              const SizedBox(width: 12),
              AniButton(
                label: _testMode ? 'Simulate Broadcast' : 'Dispatch Live Broadcast',
                icon: Symbols.rocket_launch,
                isLoading: _isBroadcasting,
                onPressed: _dispatchBroadcast,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
