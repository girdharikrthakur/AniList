import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:anitrack/core/errors/app_error_handler.dart';
import 'package:anitrack/core/providers/feature_flags_provider.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/core/theme/app_transitions.dart';
import 'package:anitrack/features/discover/providers/vibe_search_provider.dart';
import 'package:anitrack/shared/design_system/design_system.dart';

class ConversationalVibeSheet extends ConsumerStatefulWidget {
  const ConversationalVibeSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showAniModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => const ConversationalVibeSheet(),
    );
  }

  @override
  ConsumerState<ConversationalVibeSheet> createState() => _ConversationalVibeSheetState();
}

class _ConversationalVibeSheetState extends ConsumerState<ConversationalVibeSheet> {
  final TextEditingController _promptController = TextEditingController();
  final Set<String> _selectedMoodTags = {};
  final double _intensity = 0.5;

  final List<Map<String, dynamic>> _vibePresets = [
    {
      'label': 'Rainy Lo-Fi Cyberpunk',
      'icon': Symbols.nightlife,
      'prompt': 'rainy lo-fi neon dystopian cyberpunk thriller with hackers and androids',
      'tags': ['cyberpunk', 'dark', 'neon'],
    },
    {
      'label': 'Warm Cafe & Found Family',
      'icon': Symbols.coffee,
      'prompt': 'wholesome cozy coffee shop with heartwarming found family dynamics',
      'tags': ['cozy', 'warm', 'wholesome'],
    },
    {
      'label': 'High Adrenaline Battles',
      'icon': Symbols.bolt,
      'prompt': 'high adrenaline tournament hype battles and impossible power escalations',
      'tags': ['adrenaline', 'hype', 'fight'],
    },
    {
      'label': 'Dark Psychological Intrigue',
      'icon': Symbols.psychology,
      'prompt': 'twisted psychological mind games, detective conspiracies, and morally gray antiheroes',
      'tags': ['dark', 'psychological', 'mystery'],
    },
    {
      'label': 'Bittersweet Tearjerker',
      'icon': Symbols.water_drop,
      'prompt': 'emotional bittersweet romance with tragedy, beautiful soundtracks, and poignant endings',
      'tags': ['melancholy', 'sad', 'romance'],
    },
  ];

  @override
  void dispose() {
    _promptController.dispose();
    super.dispose();
  }

  void _triggerSearch(String prompt, List<String> tags) {
    if (!ref.read(featureFlagsProvider).isVibeSearchEnabled) return;
    if (prompt.trim().isEmpty && tags.isEmpty) return;
    ref.read(vibeSearchProvider.notifier).searchVibe(
      prompt: prompt,
      moodTags: tags,
      intensity: _intensity,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isVibeEnabled = ref.watch(featureFlagsProvider).isVibeSearchEnabled;
    final vibeState = ref.watch(vibeSearchProvider);
    final mediaQuery = MediaQuery.of(context);

    return DraggableScrollableSheet(
      initialChildSize: 0.85,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) {
        return Container(
          decoration: BoxDecoration(
            color: colorScheme.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            children: [
              // Sheet handle
              Center(
                child: Container(
                  margin: const EdgeInsets.only(top: 12, bottom: 8),
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: colorScheme.onSurfaceVariant.withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),

              // Header
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [colorScheme.primary, colorScheme.tertiary],
                        ),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(Symbols.psychology, color: colorScheme.onPrimary, size: 20),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Conversational Vibe Search',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            'Describe any mood, aesthetic, or feeling in your own words',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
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
              ),
              const Divider(height: 1),

              // Scrollable body
              Expanded(
                child: ListView(
                  controller: scrollController,
                  padding: EdgeInsets.only(
                    left: 20,
                    right: 20,
                    top: 16,
                    bottom: mediaQuery.viewInsets.bottom + 24,
                  ),
                  children: [
                    if (!isVibeEnabled)
                      Container(
                        margin: const EdgeInsets.only(bottom: 16),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(
                          color: colorScheme.errorContainer.withValues(alpha: 0.5),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: colorScheme.error.withValues(alpha: 0.3)),
                        ),
                        child: Row(
                          children: [
                            Icon(Symbols.info, color: colorScheme.error, size: 20),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'Conversational Vibe Search is currently disabled by administrator.',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colorScheme.onErrorContainer,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),

                    // Search bar
                    Container(
                      decoration: BoxDecoration(
                        color: colorScheme.surfaceContainerHighest.withValues(alpha: isVibeEnabled ? 0.5 : 0.2),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: colorScheme.primary.withValues(alpha: isVibeEnabled ? 0.3 : 0.1),
                          width: 1,
                        ),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                      child: Row(
                        children: [
                          Icon(Symbols.magic_button, size: 22, color: isVibeEnabled ? null : colorScheme.outline),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextField(
                              controller: _promptController,
                              enabled: isVibeEnabled,
                              style: const TextStyle(fontSize: 14),
                              decoration: InputDecoration(
                                hintText: isVibeEnabled
                                    ? 'e.g., "rainy cyberpunk detective thriller"...'
                                    : 'Vibe search disabled',
                                border: InputBorder.none,
                                isDense: true,
                              ),
                              onSubmitted: isVibeEnabled
                                  ? (val) => _triggerSearch(val, _selectedMoodTags.toList())
                                  : null,
                            ),
                          ),
                          if (_promptController.text.isNotEmpty && isVibeEnabled)
                            IconButton(
                              icon: const Icon(Symbols.clear, size: 18),
                              onPressed: () {
                                _promptController.clear();
                                setState(() {});
                              },
                            ),
                          AniButton.tonal(
                            size: AniButtonSize.small,
                            label: 'Find',
                            icon: Symbols.search,
                            onPressed: isVibeEnabled
                                ? () => _triggerSearch(
                                      _promptController.text,
                                      _selectedMoodTags.toList(),
                                    )
                                : null,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Quick Vibe Presets (UI-DEF-03: Smooth collapse when keyboard is active)
                    AnimatedCrossFade(
                      duration: const Duration(milliseconds: 200),
                      crossFadeState: mediaQuery.viewInsets.bottom > 100
                          ? CrossFadeState.showSecond
                          : CrossFadeState.showFirst,
                      firstChild: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Curated Aesthetic Vibes',
                            style: theme.textTheme.labelMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: _vibePresets.map((preset) {
                              return ActionChip(
                                avatar: Icon(preset['icon'] as IconData, size: 16),
                                label: Text(
                                  preset['label'] as String,
                                  style: const TextStyle(fontSize: 12),
                                ),
                                onPressed: isVibeEnabled
                                    ? () {
                                        _promptController.text = preset['prompt'] as String;
                                        _selectedMoodTags.clear();
                                        _selectedMoodTags.addAll((preset['tags'] as List<String>));
                                        setState(() {});
                                        _triggerSearch(
                                          preset['prompt'] as String,
                                          preset['tags'] as List<String>,
                                        );
                                      }
                                    : null,
                              );
                            }).toList(),
                          ),
                        ],
                      ),
                      secondChild: const SizedBox.shrink(),
                    ),
                    const SizedBox(height: 20),

                    // Results view
                    vibeState.when(
                      data: (response) {
                        if (response == null) {
                          return Center(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 40),
                              child: Column(
                                children: [
                                  Icon(Symbols.radar, size: 48, color: colorScheme.outline),
                                  const SizedBox(height: 12),
                                  Text(
                                    'Type an aesthetic prompt or pick a preset above',
                                    style: TextStyle(color: colorScheme.onSurfaceVariant),
                                  ),
                                ],
                              ),
                            ),
                          );
                        }

                        if (response.results.isEmpty) {
                          return Center(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 32),
                              child: Text(
                                'No atmospheric matches found for "${response.interpretedVibe}". Try adjusting your prompt.',
                                textAlign: TextAlign.center,
                                style: TextStyle(color: colorScheme.onSurfaceVariant),
                              ),
                            ),
                          );
                        }

                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(
                                  'Top Atmospheric Matches (${response.results.length})',
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const Spacer(),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: colorScheme.primaryContainer,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Text(
                                    response.interpretedVibe,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: colorScheme.onPrimaryContainer,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),

                            ...response.results.map((r) {
                              final anime = r.anime;
                              return Container(
                                margin: const EdgeInsets.only(bottom: 12),
                                decoration: BoxDecoration(
                                  color: colorScheme.surfaceContainerLow,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: colorScheme.outlineVariant.withValues(alpha: 0.4),
                                  ),
                                ),
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(14),
                                  onTap: () {
                                    Navigator.of(context).pop();
                                    context.push(AppRoutes.animeDetailRoute(anime.id));
                                  },
                                  child: Padding(
                                    padding: const EdgeInsets.all(12),
                                    child: Row(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        // Poster thumbnail
                                        ClipRRect(
                                          borderRadius: BorderRadius.circular(8),
                                          child: SizedBox(
                                            width: 60,
                                            height: 85,
                                            child: CachedNetworkImage(
                                              imageUrl: anime.coverImageMedium ?? '',
                                              fit: BoxFit.cover,
                                              errorWidget: (_, _, _) => Container(
                                                color: colorScheme.surfaceContainerHighest,
                                                child: const Icon(Symbols.movie, size: 24),
                                              ),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 14),

                                        // Anime metadata & vibe reasons
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Row(
                                                children: [
                                                  Expanded(
                                                    child: Text(
                                                      anime.displayTitle,
                                                      maxLines: 1,
                                                      overflow: TextOverflow.ellipsis,
                                                      style: theme.textTheme.titleSmall?.copyWith(
                                                        fontWeight: FontWeight.bold,
                                                      ),
                                                    ),
                                                  ),
                                                  Container(
                                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                    decoration: BoxDecoration(
                                                      color: Colors.green.withValues(alpha: 0.15),
                                                      borderRadius: BorderRadius.circular(6),
                                                    ),
                                                    child: Text(
                                                      '${r.matchScore}% Match',
                                                      style: const TextStyle(
                                                        fontSize: 10,
                                                        fontWeight: FontWeight.bold,
                                                        color: Colors.green,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                              const SizedBox(height: 4),
                                              Text(
                                                r.vibeDescriptor,
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w600,
                                                  color: colorScheme.primary,
                                                ),
                                              ),
                                              const SizedBox(height: 6),
                                              Wrap(
                                                spacing: 6,
                                                runSpacing: 4,
                                                children: r.reasons.map((reason) {
                                                  return Container(
                                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                    decoration: BoxDecoration(
                                                      color: colorScheme.surfaceContainerHighest,
                                                      borderRadius: BorderRadius.circular(4),
                                                    ),
                                                    child: Text(
                                                      reason,
                                                      style: TextStyle(
                                                        fontSize: 10,
                                                        color: colorScheme.onSurfaceVariant,
                                                      ),
                                                    ),
                                                  );
                                                }).toList(),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            }),
                          ],
                        );
                      },
                      loading: () => const Center(
                        child: Padding(
                          padding: EdgeInsets.symmetric(vertical: 40),
                          child: CircularProgressIndicator(),
                        ),
                      ),
                      error: (err, _) => Center(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 32),
                          child: Text(
                            AppErrorFormatter.friendlyMessage(err, fallbackSubject: 'vibe search'),
                            style: TextStyle(color: colorScheme.error),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
