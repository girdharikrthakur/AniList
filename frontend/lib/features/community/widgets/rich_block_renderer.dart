import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/theme/app_theme.dart';
import 'package:anitrack/core/theme/app_transitions.dart';
import 'package:anitrack/core/utils/external_url_launcher.dart';
import 'package:anitrack/features/community/models/community_models.dart';
import 'package:anitrack/features/community/widgets/og_link_preview_card.dart';
import 'package:anitrack/features/community/widgets/poll_block_widget.dart';
import 'package:anitrack/features/community/widgets/post_media_carousel.dart';
import 'package:anitrack/features/community/widgets/post_video_player.dart';
import 'package:anitrack/features/community/widgets/shared_anime_embed_card.dart';
import 'package:anitrack/features/community/widgets/spoiler_media_shield.dart';
import 'package:anitrack/features/community/widgets/youtube_embed_player.dart';
import 'package:anitrack/shared/widgets/ani_network_image.dart';
import 'package:anitrack/shared/widgets/glass_container.dart';

Color resolvePostAccentColor(String accent, ColorScheme cs) {
  return switch (accent) {
    'cyan' => const Color(0xFF06B6D4),
    'amber' => const Color(0xFFF59E0B),
    'rose' => const Color(0xFFF43F5E),
    'emerald' => const Color(0xFF10B981),
    _ => cs.primary,
  };
}

TextStyle applyPostFontStyle(TextStyle? base, String fontStyle) {
  final resolved = base ?? const TextStyle(fontSize: 15, height: 1.6);
  return switch (fontStyle) {
    'serif' => GoogleFonts.lora(textStyle: resolved),
    'mono' => GoogleFonts.jetBrainsMono(textStyle: resolved),
    _ => resolved,
  };
}

class RichBlockRenderer extends StatelessWidget {
  final List<ContentBlockModel> blocks;
  final PostStyleModel style;
  final String fallbackBody;
  final List<PollModel> polls;

  const RichBlockRenderer({
    super.key,
    required this.blocks,
    required this.style,
    this.fallbackBody = '',
    this.polls = const [],
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final accentColor = resolvePostAccentColor(style.accent, cs);

    if (blocks.isEmpty) {
      return SelectableText(
        fallbackBody,
        style: applyPostFontStyle(
          theme.textTheme.bodyLarge?.copyWith(fontSize: 15, height: 1.65),
          style.fontStyle,
        ),
      );
    }

    final widgets = <Widget>[];
    int idx = 0;
    while (idx < blocks.length) {
      final blk = blocks[idx];
      // Group consecutive gallery/carousel media blocks when multiple images/videos follow directly
      if (blk.type == 'gallery' ||
          blk.type == 'video' ||
          (blk.type == 'image' &&
              idx + 1 < blocks.length &&
              (blocks[idx + 1].type == 'image' ||
                  blocks[idx + 1].type == 'video' ||
                  blocks[idx + 1].type == 'gallery'))) {
        final run = <ContentBlockModel>[];
        while (idx < blocks.length &&
            (blocks[idx].type == 'image' ||
                blocks[idx].type == 'video' ||
                blocks[idx].type == 'gallery')) {
          run.add(blocks[idx]);
          idx++;
        }
        final slides = extractMediaSlidesFromBlocks(run).take(10).toList();
        if (slides.isNotEmpty) {
          widgets.add(PostMediaCarousel(
            slides: slides,
            accentColor: accentColor,
            spoilerShield: style.spoilerShield,
            spoilerLabel: style.spoilerLabel,
          ));
        }
      } else {
        widgets.add(_buildBlock(context, blk, accentColor));
        idx++;
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (int i = 0; i < widgets.length; i++) ...[
          widgets[i],
          if (i < widgets.length - 1) const SizedBox(height: 16),
        ],
      ],
    );
  }

  Widget _buildBlock(BuildContext context, ContentBlockModel block, Color accentColor) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final align = switch (block.align) {
      'center' => TextAlign.center,
      'right' => TextAlign.right,
      _ => TextAlign.left,
    };

    switch (block.type) {
      case 'heading':
        final baseStyle = switch (block.level) {
          1 => theme.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800),
          3 => theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          _ => theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
        };
        return Container(
          padding: const EdgeInsets.only(left: 12),
          decoration: BoxDecoration(
            border: Border(left: BorderSide(color: accentColor, width: 3.5)),
          ),
          child: SelectableText(
            block.text ?? '',
            textAlign: align,
            style: applyPostFontStyle(baseStyle, style.fontStyle),
          ),
        );

      case 'quote':
        final qColor = block.accent != null
            ? resolvePostAccentColor(block.accent!, cs)
            : accentColor;
        return Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: qColor.withValues(alpha: 0.08),
            borderRadius: AniSurfaceStyle.panelBorderRadiusOf(context),
            border: Border(left: BorderSide(color: qColor, width: 4)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Symbols.format_quote, color: qColor, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: SelectableText.rich(
                  _parseInlineFormattedText(
                    block.text ?? '',
                    applyPostFontStyle(
                      theme.textTheme.bodyLarge?.copyWith(
                        fontSize: 15,
                        height: 1.55,
                        fontStyle: FontStyle.italic,
                      ),
                      style.fontStyle,
                    ),
                    cs,
                  ),
                ),
              ),
            ],
          ),
        );

      case 'spoiler':
        return _SpoilerBlockCard(
          title: block.title?.isNotEmpty == true ? block.title! : 'Spoiler Warning (Tap to Reveal)',
          text: block.text ?? '',
          accentColor: accentColor,
          fontStyle: style.fontStyle,
        );

      case 'image':
        final resolvedUrl = resolveCommunityMediaUrl(block.url);
        if (resolvedUrl == null) return const SizedBox.shrink();
        final double? ratio = switch (block.aspectRatio) {
          '16:9' => 16 / 9,
          '4:3' => 4 / 3,
          '1:1' => 1.0,
          _ => null,
        };
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              button: true,
              image: true,
              label: block.caption ?? 'Open image preview',
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  onTap: () => _showFullImage(context, resolvedUrl, block.caption),
                  child: ClipRRect(
                    borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(context),
                    child: SpoilerMediaShield(
                      enabled: style.spoilerShield,
                      label: style.spoilerLabel,
                      accentColor: accentColor,
                      child: ratio != null
                          ? AspectRatio(
                              aspectRatio: ratio,
                              child: AniNetworkImage(
                                imageUrl: resolvedUrl,
                                memCacheWidth: 960,
                                fit: BoxFit.cover,
                                showRetryOnError: false,
                                errorWidget: _brokenImagePlaceholder(cs),
                              ),
                            )
                          : ConstrainedBox(
                              constraints: const BoxConstraints(maxHeight: 520),
                              child: AniNetworkImage(
                                imageUrl: resolvedUrl,
                                memCacheWidth: 960,
                                fit: BoxFit.contain,
                                showRetryOnError: false,
                                errorWidget: _brokenImagePlaceholder(cs),
                              ),
                            ),
                    ),
                  ),
                ),
          ),
        ),
            if (block.caption != null && block.caption!.trim().isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6, left: 4),
                child: Text(
                  block.caption!,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                ),
              ),
          ],
        );

      case 'youtube':
        final vid = block.videoId ?? extractYouTubeId(block.url);
        if (vid == null || vid.isEmpty) return const SizedBox.shrink();
        return SpoilerMediaShield(
          enabled: style.spoilerShield,
          label: style.spoilerLabel,
          accentColor: accentColor,
          borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(context),
          child: YouTubeEmbedPlayer(
            videoId: vid,
            url: block.url,
            caption: block.caption,
            startSeconds: block.startSeconds,
          ),
        );

      case 'anime_card':
        if (block.animeId == null) return const SizedBox.shrink();
        return SharedAnimeEmbedCard(
          anime: LinkedAnimeSnippetModel(
            id: block.animeId!,
            titleRomaji: block.animeTitle ?? 'Anime #${block.animeId}',
            titleEnglish: block.animeTitle,
            coverImageLarge: block.animeCover,
            avgScore: block.animeScore,
            format: block.attributes?['format']?.toString(),
            season: block.attributes?['season']?.toString(),
            seasonYear: (block.attributes?['season_year'] as num?)?.toInt(),
            episodes: (block.attributes?['episodes'] as num?)?.toInt(),
            status: block.attributes?['status']?.toString(),
            genres: (block.attributes?['genres'] as List<dynamic>? ?? const [])
                .map((e) => e.toString())
                .toList(),
            shortDescription: block.attributes?['short_description']?.toString(),
          ),
          accentColor: accentColor,
          headerLabel: 'REFERENCED ANIME',
        );

      case 'embed':
        final preview = OgLinkPreviewModel.fromBlock(block);
        if (preview == null) return const SizedBox.shrink();
        return OgLinkPreviewCard(
          preview: preview,
          accentColor: accentColor,
        );

      case 'video':
        final vidUrl = resolveCommunityMediaUrl(block.url);
        if (vidUrl == null) return const SizedBox.shrink();
        return SpoilerMediaShield(
          enabled: style.spoilerShield,
          label: style.spoilerLabel,
          accentColor: accentColor,
          borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(context),
          child: PostVideoPlayer(
            videoUrl: vidUrl,
            posterUrl: block.attributes?['poster']?.toString(),
            caption: block.caption,
          ),
        );

      case 'gallery':
        final slides = extractMediaSlidesFromBlocks([block]).take(10).toList();
        if (slides.isEmpty) return const SizedBox.shrink();
        return PostMediaCarousel(
          slides: slides,
          accentColor: accentColor,
          spoilerShield: style.spoilerShield,
          spoilerLabel: style.spoilerLabel,
        );

      case 'rating_card':
        final scores = block.scores ?? const {};
        if (scores.isEmpty) return const SizedBox.shrink();
        return Container(
          padding: const EdgeInsets.all(16),
          decoration: AppSurfaces.panelDecoration(context),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Symbols.analytics, size: 18, color: accentColor),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      block.title?.isNotEmpty == true ? block.title! : 'Scorecard Breakdown',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              for (final entry in scores.entries) ...[
                Row(
                  children: [
                    ConstrainedBox(
                      constraints: const BoxConstraints(minWidth: 72, maxWidth: 112),
                      child: Text(
                        entry.key,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: LinearProgressIndicator(
                          minHeight: 8,
                          value: (entry.value / 10).clamp(0.0, 1.0),
                          color: accentColor,
                          backgroundColor: cs.outlineVariant.withValues(alpha: 0.35),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      '${entry.value.toStringAsFixed(1)}/10',
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: accentColor,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
              ],
            ],
          ),
        );

      case 'code':
      case 'code_block':
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: AppSurfaces.panelDecoration(context, radius: 12),
          child: SelectableText(
            block.text ?? '',
            style: GoogleFonts.jetBrainsMono(
              fontSize: 13,
              color: cs.onSurface,
              height: 1.55,
            ),
          ),
        );

      case 'divider':
        return Divider(color: cs.outlineVariant.withValues(alpha: 0.6), height: 20);

      case 'poll':
        if (polls.isEmpty) return const SizedBox.shrink();
        final match = polls.firstWhere(
          (p) => block.pollId != null && p.id == block.pollId,
          orElse: () => polls.first,
        );
        return PollBlockWidget(poll: match, accentColor: accentColor);

      default:
        return SelectableText.rich(
          _parseInlineFormattedText(
            block.text ?? '',
            applyPostFontStyle(
              theme.textTheme.bodyLarge?.copyWith(fontSize: 15, height: 1.65),
              style.fontStyle,
            ),
            cs,
          ),
          textAlign: align,
        );
    }
  }

  static TextSpan _parseInlineFormattedText(String input, TextStyle base, ColorScheme cs) {
    final pattern = RegExp(
      r'(\*\*[^*]+\*\*|\*[^*]+\*|`[^`]+`|\|\|[^|]+\|\||\[[^\]]+\]\(https?://[^\s)]+\))',
    );
    final children = <InlineSpan>[];
    int last = 0;
    for (final m in pattern.allMatches(input)) {
      if (m.start > last) {
        children.add(TextSpan(text: input.substring(last, m.start)));
      }
      final token = m.group(0)!;
      if (token.startsWith('**') && token.endsWith('**')) {
        children.add(TextSpan(
          text: token.substring(2, token.length - 2),
          style: const TextStyle(fontWeight: FontWeight.w700),
        ));
      } else if (token.startsWith('*') && token.endsWith('*')) {
        children.add(TextSpan(
          text: token.substring(1, token.length - 1),
          style: const TextStyle(fontStyle: FontStyle.italic),
        ));
      } else if (token.startsWith('`') && token.endsWith('`')) {
        children.add(TextSpan(
          text: token.substring(1, token.length - 1),
          style: GoogleFonts.jetBrainsMono(
            backgroundColor: cs.surfaceContainerHighest,
            fontSize: (base.fontSize ?? 15) * 0.9,
          ),
        ));
      } else if (token.startsWith('||') && token.endsWith('||')) {
        children.add(TextSpan(
          text: ' [Spoiler: ${token.substring(2, token.length - 2)}] ',
          style: TextStyle(
            color: cs.error,
            backgroundColor: cs.errorContainer.withValues(alpha: 0.3),
            fontWeight: FontWeight.w600,
          ),
        ));
      } else if (token.startsWith('[')) {
        final sep = token.indexOf('](');
        if (sep > 1 && token.endsWith(')')) {
          final label = token.substring(1, sep);
          final rawUrl = token.substring(sep + 2, token.length - 1);
          final uri = Uri.tryParse(rawUrl);
          if (uri != null &&
              (uri.scheme.toLowerCase() == 'https' || uri.scheme.toLowerCase() == 'http')) {
            children.add(WidgetSpan(
              alignment: PlaceholderAlignment.baseline,
              baseline: TextBaseline.alphabetic,
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  onTap: () => safeLaunchExternalUri(uri),
                  child: Text(
                    label,
                    style: base.copyWith(
                      color: cs.primary,
                      decoration: TextDecoration.underline,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ));
          } else {
            children.add(TextSpan(text: label));
          }
        } else {
          children.add(TextSpan(text: token));
        }
      }
      last = m.end;
    }
    if (last < input.length) {
      children.add(TextSpan(text: input.substring(last)));
    }
    return TextSpan(style: base, children: children);
  }

  Widget _brokenImagePlaceholder(ColorScheme cs) {
    return Container(
      height: 160,
      color: cs.surfaceContainerHighest,
      alignment: Alignment.center,
      child: Icon(Symbols.broken_image, size: 36, color: cs.onSurfaceVariant),
    );
  }

  void _showFullImage(BuildContext context, String url, String? caption) {
    showAniDialog(
      context: context,
      blurSigma: 14.0,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.black.withValues(alpha: 0.92),
        insetPadding: const EdgeInsets.all(24),
        child: Stack(
          children: [
            Center(
              child: InteractiveViewer(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: AniNetworkImage(
                        imageUrl: url,
                        memCacheWidth: 1440,
                        fit: BoxFit.contain,
                        errorWidget: Icon(
                          Symbols.broken_image,
                          size: 48,
                          color: Colors.white70,
                        ),
                      ),
                    ),
                    if (caption != null && caption.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.all(12),
                        child: Text(caption, style: const TextStyle(color: Colors.white70)),
                      ),
                  ],
                ),
              ),
            ),
            Positioned(
              top: 8,
              right: 8,
              child: IconButton(
                tooltip: 'Close',
                icon: const Icon(Symbols.close, color: Colors.white),
                onPressed: () => Navigator.of(ctx, rootNavigator: true).pop(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SpoilerBlockCard extends StatefulWidget {
  final String title;
  final String text;
  final Color accentColor;
  final String fontStyle;

  const _SpoilerBlockCard({
    required this.title,
    required this.text,
    required this.accentColor,
    required this.fontStyle,
  });

  @override
  State<_SpoilerBlockCard> createState() => _SpoilerBlockCardState();
}

class _SpoilerBlockCardState extends State<_SpoilerBlockCard> {
  bool _revealed = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final panelRadius = AniSurfaceStyle.panelBorderRadiusOf(context);
    return InkWell(
      borderRadius: panelRadius,
      onTap: () => setState(() => _revealed = !_revealed),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: cs.errorContainer.withValues(alpha: _revealed ? 0.16 : 0.28),
          borderRadius: panelRadius,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  _revealed ? Symbols.visibility : Symbols.visibility_off,
                  size: 18,
                  color: cs.error,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    widget.title,
                    style: theme.textTheme.labelLarge?.copyWith(color: cs.error),
                  ),
                ),
                Text(
                  _revealed ? 'Hide' : 'Reveal',
                  style: theme.textTheme.labelSmall?.copyWith(color: cs.error),
                ),
              ],
            ),
            if (_revealed) ...[
              const SizedBox(height: 8),
              SelectableText.rich(
                RichBlockRenderer._parseInlineFormattedText(
                  widget.text,
                  applyPostFontStyle(theme.textTheme.bodyMedium, widget.fontStyle),
                  cs,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
