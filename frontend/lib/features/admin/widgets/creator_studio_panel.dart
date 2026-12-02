import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/features/admin/models/admin_models.dart';
import 'package:anitrack/features/admin/providers/admin_provider.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/error_state.dart';
import 'package:anitrack/shared/widgets/loading_shimmer.dart';

class CreatorStudioPanel extends ConsumerStatefulWidget {
  const CreatorStudioPanel({super.key});

  @override
  ConsumerState<CreatorStudioPanel> createState() => _CreatorStudioPanelState();
}

class _CreatorStudioPanelState extends ConsumerState<CreatorStudioPanel> {
  final GlobalKey _cardBoundaryKey = GlobalKey();
  String _selectedTone = 'analytical';
  int _selectedPlatformTab = 0; // 0: YT, 1: Shorts/Reels, 2: X & IG, 3: Stat Card
  bool _verticalStatCard = true; // true = 9:16 Reels/Shorts, false = 16:9 YT Banner
  bool _generatingPack = false;
  bool _exportingPng = false;
  CreatorOpportunityModel? _selectedOpportunity;
  ContentPackModel? _pack;

  static const _tones = [
    ('analytical', 'Analytical'),
    ('hype', 'Hype'),
    ('storytelling', 'Storytelling'),
    ('debate', 'Debate'),
  ];

  Future<void> _generateForOpportunity(CreatorOpportunityModel op) async {
    setState(() {
      _selectedOpportunity = op;
      _generatingPack = true;
    });
    final res = await ref.read(adminActionsProvider.notifier).generateContentPack(
          opportunityType: op.opportunityType,
          animeId: op.animeId,
          topicQuery: op.animeId == null ? op.title : null,
          creatorTone: _selectedTone,
        );
    if (!mounted) return;
    setState(() {
      _generatingPack = false;
      if (res != null) _pack = res;
    });
    if (res == null) {
      AniToast.error(
        context,
        ref.read(adminActionsProvider.notifier).lastError ?? 'Failed to build content pack',
      );
    }
  }

  Future<void> _copyText(String text, String label) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) {
      AniToast.success(context, '$label copied to clipboard');
    }
  }

  String _formatFullMarkdown(ContentPackModel pack) {
    final buf = StringBuffer()
      ..writeln('# ${pack.headline}')
      ..writeln('Best Posting Window: ${pack.bestPostWindow}')
      ..writeln('Stats: ${pack.statCallouts.join(" · ")}')
      ..writeln()
      ..writeln('## YouTube Video Titles')
      ..writeln(pack.youtube.titles.map((t) => '- $t').join('\n'))
      ..writeln()
      ..writeln('### 60s Intro Hook')
      ..writeln(pack.youtube.hook60s)
      ..writeln()
      ..writeln('### Chapters')
      ..writeln(pack.youtube.outlineChapters.join('\n'))
      ..writeln()
      ..writeln('## YouTube Shorts / Reels / TikTok Script')
      ..writeln('Hook (0-3s): ${pack.shortForm.hook3s}')
      ..writeln(pack.shortForm.bodyBeats.join('\n'))
      ..writeln('CTA: ${pack.shortForm.ctaOutro}')
      ..writeln('Hashtags: ${pack.shortForm.hashtags.join(" ")}')
      ..writeln()
      ..writeln('## X / Threads')
      ..writeln(pack.social.xThread.join('\n\n'))
      ..writeln()
      ..writeln('## Instagram Carousel')
      ..writeln(pack.social.instagramCarousel.join('\n'));
    return buf.toString();
  }

  Future<void> _exportStatCardPng() async {
    if (_exportingPng) return;
    final boundary =
        _cardBoundaryKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (boundary == null) {
      AniToast.warning(context, 'Switch to the Stat Card tab before exporting');
      return;
    }
    setState(() => _exportingPng = true);
    try {
      final image = await boundary.toImage(pixelRatio: 2.5);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) {
        throw StateError('Failed to encode card image');
      }
      final bytes = byteData.buffer.asUint8List();
      final slug = (_pack?.animeTitle ?? 'anitrack_card')
          .toLowerCase()
          .replaceAll(RegExp(r'[^a-z0-9]+'), '_');
      final savedPath = await FilePicker.saveFile(
        dialogTitle: 'Export Shareable Anime Stat Card',
        fileName: '${slug}_${_verticalStatCard ? "9x16" : "16x9"}.png',
        bytes: bytes,
      );
      if (!mounted) return;
      if (kIsWeb) {
        AniToast.success(context, 'Downloaded graphic card PNG!');
      } else if (savedPath != null && savedPath.isNotEmpty) {
        AniToast.success(context, 'Saved graphic card PNG!');
      } else {
        AniToast.info(context, 'Export canceled.');
      }
    } catch (e) {
      if (mounted) {
        AniToast.error(context, 'Export failed. Please check storage permissions and try again.');
      }
    } finally {
      if (mounted) setState(() => _exportingPng = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final opsAsync = ref.watch(creatorOpportunitiesProvider);
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return opsAsync.when(
      loading: () => const ShimmerAdminOverviewSkeleton(),
      error: (err, _) => ErrorStateWidget.fromError(
        error: err,
        subject: 'creator opportunities',
        onRetry: () => ref.invalidate(creatorOpportunitiesProvider),
      ),
      data: (data) {
        return SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Audience Timing & Summary Header
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      cs.primary.withValues(alpha: 0.16),
                      cs.surfaceContainerHighest.withValues(alpha: 0.45),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: cs.primary.withValues(alpha: 0.3)),
                ),
                child: Wrap(
                  spacing: 16,
                  runSpacing: 12,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Symbols.campaign, color: cs.primary),
                            const SizedBox(width: 8),
                            Text(
                              'YouTube & Social Creator Studio',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          data.audienceSummary,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                    Chip(
                      avatar: Icon(Symbols.schedule, size: 16, color: cs.primary),
                      label: Text('Peak Window: ${data.peakPostingWindow}'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Tone Selector + Radar Header
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    'Content Opportunity Radar',
                    style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(width: 8),
                  ..._tones.map((t) {
                    final selected = _selectedTone == t.$1;
                    return ChoiceChip(
                      label: Text(t.$2),
                      selected: selected,
                      onSelected: (_) {
                        setState(() => _selectedTone = t.$1);
                        if (_selectedOpportunity != null) {
                          _generateForOpportunity(_selectedOpportunity!);
                        }
                      },
                    );
                  }),
                ],
              ),
              const SizedBox(height: 12),

              if (data.opportunities.isEmpty)
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(20),
                    child: Text('No content opportunities found yet — add catalog titles or search traffic first.'),
                  ),
                )
              else
                LayoutBuilder(
                  builder: (context, constraints) {
                    final count = (constraints.maxWidth / 320).floor().clamp(1, 3);
                    final cardWidth = constraints.maxWidth < 650
                        ? double.infinity
                        : ((constraints.maxWidth - (count - 1) * 12) / count).floorToDouble();
                    return Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: data.opportunities.map((op) {
                        final isSelected = _selectedOpportunity?.opportunityId == op.opportunityId;
                        return SizedBox(
                          width: cardWidth,
                          child: Card(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                          side: BorderSide(
                            color: isSelected ? cs.primary : cs.outlineVariant.withValues(alpha: 0.4),
                            width: isSelected ? 1.8 : 1,
                          ),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: cs.primary.withValues(alpha: 0.14),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      op.badgeLabel,
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.bold,
                                        color: cs.primary,
                                      ),
                                    ),
                                  ),
                                  const Spacer(),
                                  Text(
                                    'Score ${op.opportunityScore.toStringAsFixed(0)}',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Text(
                                op.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                op.hookAngle,
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                              ),
                              const SizedBox(height: 10),
                              AniButton.tonal(
                                size: AniButtonSize.small,
                                icon: Symbols.magic_button,
                                label: _generatingPack && isSelected
                                    ? 'Building...'
                                    : 'Generate YT & Social Pack',
                                onPressed: _generatingPack ? null : () => _generateForOpportunity(op),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                );
              },
            ),

              if (_pack != null) ...[
                const SizedBox(height: 20),
                _buildPackWorkspace(context, _pack!),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildPackWorkspace(BuildContext context, ContentPackModel pack) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final tabs = const ['YouTube Video', 'Shorts / Reels', 'X & IG Carousel', 'Shareable Card'];

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 10,
              runSpacing: 10,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      pack.headline,
                      style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                    ),
                    Text(
                      pack.statCallouts.join(' · '),
                      style: theme.textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                    ),
                  ],
                ),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final isMobile = constraints.maxWidth < 600;
                    if (isMobile) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          AniButton.outline(
                            isFullWidth: true,
                            size: AniButtonSize.small,
                            icon: Symbols.content_copy,
                            label: 'Copy Full Pack',
                            onPressed: () => _copyText(_formatFullMarkdown(pack), 'Full Markdown pack'),
                          ),
                          const SizedBox(height: 8),
                          AniButton.primary(
                            isFullWidth: true,
                            size: AniButtonSize.small,
                            icon: Symbols.edit_note,
                            label: 'Open in AniTrack Post Studio',
                            onPressed: () => context.push(
                              AppRoutes.postEditor,
                              extra: <String, dynamic>{
                                'postType': 'news',
                                'title': pack.anitrackPostTitle,
                                'body': pack.anitrackPostBody,
                                'categoryTag': 'Announcement',
                                'linkedAnimeId': pack.animeId,
                                'linkedAnimeTitle': pack.animeTitle,
                              },
                            ),
                          ),
                        ],
                      );
                    }
                    return Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        AniButton.outline(
                          size: AniButtonSize.small,
                          icon: Symbols.content_copy,
                          label: 'Copy Full Pack',
                          onPressed: () => _copyText(_formatFullMarkdown(pack), 'Full Markdown pack'),
                        ),
                        AniButton.primary(
                          size: AniButtonSize.small,
                          icon: Symbols.edit_note,
                          label: 'Open in AniTrack Post Studio',
                          onPressed: () => context.push(
                            AppRoutes.postEditor,
                            extra: <String, dynamic>{
                              'postType': 'news',
                              'title': pack.anitrackPostTitle,
                              'body': pack.anitrackPostBody,
                              'categoryTag': 'Announcement',
                              'linkedAnimeId': pack.animeId,
                              'linkedAnimeTitle': pack.animeTitle,
                            },
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ],
            ),
            const SizedBox(height: 12),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: List.generate(tabs.length, (i) {
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(tabs[i]),
                      selected: _selectedPlatformTab == i,
                      onSelected: (_) => setState(() => _selectedPlatformTab = i),
                    ),
                  );
                }),
              ),
            ),
            const Divider(height: 22),
            switch (_selectedPlatformTab) {
              0 => _buildYouTubeTab(context, pack.youtube),
              1 => _buildShortsTab(context, pack.shortForm),
              2 => _buildSocialTab(context, pack.social),
              _ => _buildStatCardTab(context, pack),
            },
          ],
        ),
      ),
    );
  }

  Widget _buildYouTubeTab(BuildContext context, YouTubePackModel yt) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _copyableBlock(context, 'CTR Title Options', yt.titles.join('\n')),
        _copyableBlock(context, 'Thumbnail Text Overlay', yt.thumbnailText),
        _copyableBlock(context, '60-Second Opening Hook', yt.hook60s),
        _copyableBlock(context, 'Video Chapters', yt.outlineChapters.join('\n')),
        _copyableBlock(context, 'Video Description', yt.description),
        _copyableBlock(context, 'YouTube Tags', yt.tags.join(', ')),
      ],
    );
  }

  Widget _buildShortsTab(BuildContext context, ShortFormScriptModel sf) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _copyableBlock(context, '0–3s Viral Hook', sf.hook3s),
        _copyableBlock(context, 'Shot-by-Shot Beat Sheet', sf.bodyBeats.join('\n\n')),
        _copyableBlock(context, 'On-Screen Caption Cues', sf.onScreenCaptions.join('\n')),
        _copyableBlock(context, 'CTA & Hashtags', '${sf.ctaOutro}\n\n${sf.hashtags.join(" ")}'),
      ],
    );
  }

  Widget _buildSocialTab(BuildContext context, SocialThreadPackModel social) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _copyableBlock(context, 'X / Threads Post Sequence', social.xThread.join('\n\n')),
        _copyableBlock(context, 'Instagram Carousel Slides', social.instagramCarousel.join('\n')),
        _copyableBlock(
          context,
          'Engagement Poll',
          '${social.pollQuestion}\n${social.pollOptions.map((o) => "• $o").join("\n")}',
        ),
      ],
    );
  }

  Widget _buildStatCardTab(BuildContext context, ContentPackModel pack) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final imgUrl = _verticalStatCard
        ? (pack.coverImage ?? pack.bannerImage)
        : (pack.bannerImage ?? pack.coverImage);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            ChoiceChip(
              label: const Text('9:16 Shorts / Story'),
              selected: _verticalStatCard,
              onSelected: (_) => setState(() => _verticalStatCard = true),
            ),
            ChoiceChip(
              label: const Text('16:9 YouTube Thumbnail'),
              selected: !_verticalStatCard,
              onSelected: (_) => setState(() => _verticalStatCard = false),
            ),
            AniButton.primary(
              size: AniButtonSize.small,
              icon: Symbols.download,
              isLoading: _exportingPng,
              label: 'Export PNG Card',
              onPressed: _exportingPng ? null : _exportStatCardPng,
            ),
          ],
        ),
        const SizedBox(height: 16),
        Center(
          child: RepaintBoundary(
            key: _cardBoundaryKey,
            child: Container(
              width: _verticalStatCard ? 280 : 460,
              height: _verticalStatCard ? 460 : 260,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    const Color(0xFF0F172A),
                    cs.primary.withValues(alpha: 0.72),
                    const Color(0xFF020617),
                  ],
                ),
              ),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (imgUrl != null && imgUrl.isNotEmpty)
                    Opacity(
                      opacity: 0.32,
                      child: CachedNetworkImage(
                        imageUrl: imgUrl,
                        fit: BoxFit.cover,
                        memCacheWidth: 600,
                        memCacheHeight: 400,
                        errorWidget: (_, _, _) => const SizedBox.shrink(),
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: cs.primary,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            pack.youtube.thumbnailText,
                            style: TextStyle(
                              color: cs.onPrimary,
                              fontWeight: FontWeight.w800,
                              fontSize: 11,
                              letterSpacing: 0.8,
                            ),
                          ),
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              pack.animeTitle ?? pack.headline,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 22,
                                fontWeight: FontWeight.w900,
                                height: 1.15,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: pack.statCallouts
                                  .map(
                                    (s) => Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.black.withValues(alpha: 0.55),
                                        borderRadius: BorderRadius.circular(6),
                                        border: Border.all(
                                          color: Colors.white.withValues(alpha: 0.22),
                                        ),
                                      ),
                                      child: Text(
                                        s,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  )
                                  .toList(),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              'AniTrack Audience Data',
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.72),
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _copyableBlock(BuildContext context, String label, String content) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: cs.primary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Copy $label',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Symbols.content_copy, size: 16),
                onPressed: () => _copyText(content, label),
              ),
            ],
          ),
          const SizedBox(height: 4),
          SelectableText(content, style: theme.textTheme.bodySmall),
        ],
      ),
    );
  }
}
