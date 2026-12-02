import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_breakpoints.dart';
import 'package:anitrack/core/constants/app_spacing.dart';
import 'package:anitrack/core/router/guarded_navigation.dart';
import 'package:anitrack/core/utils/external_url_launcher.dart';
import 'package:anitrack/features/anime_detail/models/voice_actor_model.dart';
import 'package:anitrack/features/anime_detail/providers/voice_actor_provider.dart';
import 'package:anitrack/shared/models/anime_model.dart';
import 'package:anitrack/shared/widgets/anime_grid_delegate.dart';
import 'package:anitrack/shared/widgets/empty_state.dart';
import 'package:anitrack/shared/widgets/error_state.dart';
import 'package:anitrack/shared/widgets/glass_container.dart';
import 'package:anitrack/shared/widgets/loading_shimmer.dart';
import 'package:anitrack/shared/widgets/score_badge.dart';

class VoiceActorDetailScreen extends ConsumerStatefulWidget {
  final String identifier;
  final String? initialName;
  final String? initialImage;

  const VoiceActorDetailScreen({
    super.key,
    required this.identifier,
    this.initialName,
    this.initialImage,
  });

  @override
  ConsumerState<VoiceActorDetailScreen> createState() => _VoiceActorDetailScreenState();
}

class _VoiceActorDetailScreenState extends ConsumerState<VoiceActorDetailScreen> {
  bool _bioExpanded = false;

  @override
  Widget build(BuildContext context) {
    final vaAsync = ref.watch(voiceActorDetailProvider(widget.identifier));

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.initialName ?? 'Voice Actor Profile',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh Profile',
            icon: const Icon(Symbols.refresh),
            onPressed: () => ref.invalidate(voiceActorDetailProvider(widget.identifier)),
          ),
        ],
      ),
      body: vaAsync.when(
        data: (va) => _buildContent(context, va),
        loading: () => _buildLoading(context),
        error: (err, _) => ErrorStateWidget.fromError(
          error: err,
          subject: 'voice actor',
          targetType: 'voice_actor',
          targetId: widget.identifier,
          targetTitle: widget.initialName ?? widget.identifier,
          onRetry: () => ref.invalidate(voiceActorDetailProvider(widget.identifier)),
        ),
      ),
    );
  }

  Widget _buildLoading(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: AppBreakpoints.maxContentWidth),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const SizedBox(height: 24),
              ShimmerBox(
                width: 120,
                height: 120,
                borderRadius: BorderRadius.circular(60),
              ),
              const SizedBox(height: 16),
              ShimmerBox(width: 220, height: 26, borderRadius: BorderRadius.circular(8)),
              const SizedBox(height: 8),
              ShimmerBox(width: 140, height: 16, borderRadius: BorderRadius.circular(6)),
              const SizedBox(height: 24),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
                    return GridView.builder(
                      gridDelegate: AnimeGridDelegate.posterGrid(
                        maxWidth: constraints.maxWidth,
                        textScale: textScale,
                        targetExtent: 130.0,
                        horizontalPadding: 0,
                        crossAxisSpacing: constraints.maxWidth < 600 ? 8 : 12,
                        mainAxisSpacing: 12,
                        minColumns: 3,
                        maxColumns: 8,
                        extraBottomExtent: 28.0,
                      ),
                      itemCount: 8,
                      itemBuilder: (_, _) => const ShimmerAnimeCard(),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildContent(BuildContext context, VoiceActorDetailModel va) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final screenW = MediaQuery.of(context).size.width;
    final isMobile = screenW < AppBreakpoints.tablet;

    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(voiceActorDetailProvider(widget.identifier));
      },
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: AppBreakpoints.maxContentWidth),
          child: ListView(
            padding: EdgeInsets.symmetric(
              horizontal: isMobile ? AppSpacing.md : AppSpacing.lg,
              vertical: AppSpacing.md,
            ),
            children: [
              // Header Profile Card
              _buildProfileHeader(context, va, isMobile),
              const SizedBox(height: 24),

              // Roles & Filmography Section Header
              Row(
                children: [
                  Icon(Symbols.movie_filter, size: 22, color: colorScheme.primary),
                  const SizedBox(width: 8),
                  Text(
                    'Voiced Roles & Works (${va.roles.length})',
                    style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              if (va.roles.isEmpty)
                const EmptyStateWidget(
                  icon: Symbols.mic_off,
                  title: 'No Recorded Roles',
                  message: 'No voiced roles currently cataloged for this artist.',
                )
              else
                _buildRolesGrid(context, va.roles, isMobile),

              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildProfileHeader(BuildContext context, VoiceActorDetailModel va, bool isMobile) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final photoUrl = va.imageUrl ?? widget.initialImage;

    return GlassContainer(
      padding: EdgeInsets.all(isMobile ? 16 : 24),
      borderRadius: BorderRadius.circular(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Voice Actor Photo
          Container(
            width: isMobile ? 110 : 130,
            height: isMobile ? 110 : 130,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: colorScheme.primary.withValues(alpha: 0.6), width: 3),
              boxShadow: [
                BoxShadow(
                  color: colorScheme.primary.withValues(alpha: 0.25),
                  blurRadius: 20,
                  spreadRadius: 2,
                ),
              ],
            ),
            child: ClipOval(
              child: photoUrl != null
                  ? CachedNetworkImage(
                      imageUrl: photoUrl,
                      fit: BoxFit.cover,
                      placeholder: (_, _) => Container(color: colorScheme.surfaceContainerHighest),
                      errorWidget: (_, _, _) => _buildAvatarFallback(colorScheme, va.nameFull),
                    )
                  : _buildAvatarFallback(colorScheme, va.nameFull),
            ),
          ),
          const SizedBox(height: 16),

          // Name Full & Native Kanji
          Text(
            va.nameFull,
            style: (isMobile ? theme.textTheme.headlineSmall : theme.textTheme.headlineMedium)?.copyWith(
              fontWeight: FontWeight.bold,
            ),
            textAlign: TextAlign.center,
          ),
          if (va.nameNative != null && va.nameNative!.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              va.nameNative!,
              style: theme.textTheme.titleSmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
                letterSpacing: 1.2,
              ),
              textAlign: TextAlign.center,
            ),
          ],
          const SizedBox(height: 14),

          // Biographical Badges Row
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              _buildBadge(
                context,
                icon: Symbols.record_voice_over,
                label: '${va.language} (Voice)',
                color: colorScheme.primary,
              ),
              if (va.age != null)
                _buildBadge(
                  context,
                  icon: Symbols.cake,
                  label: '${va.age} yrs',
                  color: colorScheme.secondary,
                ),
              if (va.dateOfBirth != null)
                _buildBadge(
                  context,
                  icon: Symbols.calendar_month,
                  label: va.dateOfBirth!,
                  color: colorScheme.tertiary,
                ),
              if (va.hometown != null)
                _buildBadge(
                  context,
                  icon: Symbols.location_on,
                  label: va.hometown!,
                  color: colorScheme.outline,
                ),
              if (va.favorites != null && va.favorites! > 0)
                _buildBadge(
                  context,
                  icon: Symbols.favorite,
                  label: '${va.favorites} favorites',
                  color: Colors.pinkAccent,
                ),
            ],
          ),

          // Social Media Links Row
          if (va.socialLinks.isNotEmpty) ...[
            const SizedBox(height: 16),
            const Divider(height: 24, thickness: 0.5),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Symbols.share, size: 16, color: colorScheme.onSurfaceVariant),
                const SizedBox(width: 6),
                Text(
                  'Official Profiles & Socials',
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: va.socialLinks.map((link) => _buildSocialPill(context, link)).toList(),
            ),
          ],

          // Biography Section
          () {
            final formattedBio = _formatBio(va.bio);
            if (formattedBio == null) return const SizedBox.shrink();
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 16),
                const Divider(height: 24, thickness: 0.5),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Biography',
                    style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  formattedBio,
                  maxLines: _bioExpanded ? null : 4,
                  overflow: _bioExpanded ? TextOverflow.visible : TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    height: 1.5,
                    color: colorScheme.onSurface.withValues(alpha: 0.85),
                  ),
                ),
                if (formattedBio.length > 200) ...[
                  const SizedBox(height: 4),
                  InkWell(
                    onTap: () => setState(() => _bioExpanded = !_bioExpanded),
                    borderRadius: BorderRadius.circular(4),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
                      child: Text(
                        _bioExpanded ? 'Show Less' : 'Read Full Bio...',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: colorScheme.primary,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            );
          }(),
        ],
      ),
    );
  }

  String? _formatBio(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;

    var clean = raw.replaceAll(RegExp(r'~!.*?~!', dotAll: true), '');

    // Filter pure markdown link lines (e.g. [Profile](url) | [Twitter](url) | [Blog](url))
    final linkLinePattern = RegExp(r'^\s*(?:\[[^\]]+\]\([^\)]+\)\s*(?:[|/•·-]\s*)?)+$');
    final pureTextLinkPattern = RegExp(r'^\s*(?:(?:Profile|Twitter|X|Blog|Website|Official Site|Agency|Instagram|YouTube|AniList Profile)\s*(?:[|/•·-]\s*)?)+$', caseSensitive: false);
    final dollarPattern = RegExp(r"^\s*(?:(?:\$1|\$')\s*(?:[|/•·-]\s*)?)+$");

    final lines = clean.split('\n');
    final keptLines = <String>[];
    for (final line in lines) {
      final trimmed = line.trim();
      if (trimmed.isEmpty) {
        if (keptLines.isNotEmpty && keptLines.last.isNotEmpty) {
          keptLines.add('');
        }
        continue;
      }
      if (linkLinePattern.hasMatch(trimmed) ||
          pureTextLinkPattern.hasMatch(trimmed) ||
          dollarPattern.hasMatch(trimmed)) {
        continue;
      }
      if (trimmed == '|' || trimmed == '-' || trimmed == "''" || trimmed == "\$'") continue;
      keptLines.add(line);
    }
    clean = keptLines.join('\n');

    // Convert in-text markdown links like [Saki Nakajima](url) to Saki Nakajima
    // Using replaceAllMapped so capture group 1 is resolved correctly (NOT literal '$1')
    clean = clean.replaceAllMapped(
      RegExp(r'\[([^\]]+)\]\([^)]+\)'),
      (match) => match.group(1)?.trim() ?? '',
    );

    // Clean formatting markers, potential residual placeholder tokens, and extra whitespace
    clean = clean
        .replaceAll(RegExp(r'<[^>]+>'), '')
        .replaceAll(RegExp(r'[*_]{2}'), '')
        .replaceAll(RegExp(r'\$1\b'), '')
        .replaceAll(RegExp(r'^\s*\|\s*', multiLine: true), '')
        .replaceAll(RegExp(r'\s*\|\s*$', multiLine: true), '')
        .replaceAll(RegExp(r'\n{3,}'), '\n\n')
        .trim();

    return clean.isNotEmpty ? clean : null;
  }

  Widget _buildAvatarFallback(ColorScheme colorScheme, String name) {
    return Container(
      color: colorScheme.surfaceContainerHighest,
      child: Center(
        child: Text(
          name.isNotEmpty ? name[0] : 'V',
          style: TextStyle(
            fontSize: 40,
            fontWeight: FontWeight.bold,
            color: colorScheme.primary,
          ),
        ),
      ),
    );
  }

  Widget _buildBadge(
    BuildContext context, {
    required IconData icon,
    required String label,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSocialPill(BuildContext context, VoiceActorSocialLinkModel link) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    IconData getIcon(String? iconType) {
      final low = (iconType ?? link.site).toLowerCase();
      if (low.contains('twitter') || low.contains('x')) return Symbols.public;
      if (low.contains('instagram')) return Symbols.photo_camera;
      if (low.contains('youtube')) return Symbols.play_circle;
      if (low.contains('blog') || low.contains('article')) return Symbols.article;
      if (low.contains('anilist')) return Symbols.auto_stories;
      return Symbols.link;
    }

    return ActionChip(
      avatar: Icon(getIcon(link.icon), size: 16, color: colorScheme.primary),
      label: Text(
        link.site,
        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
      ),
      backgroundColor: colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
      side: BorderSide(color: colorScheme.outlineVariant.withValues(alpha: 0.4)),
      onPressed: () async {
        await safeLaunchExternalUrl(link.url, context: context);
      },
    );
  }

  Widget _buildRolesGrid(BuildContext context, List<VoiceActorRoleItemModel> roles, bool isMobile) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final textScale = MediaQuery.textScalerOf(context).scale(1.0);
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: AnimeGridDelegate.posterGrid(
            maxWidth: constraints.maxWidth,
            textScale: textScale,
            targetExtent: 130.0,
            horizontalPadding: 0,
            crossAxisSpacing: constraints.maxWidth < 600 ? 8 : 12,
            mainAxisSpacing: 12,
            minColumns: 3,
            maxColumns: 8,
            extraBottomExtent: 28.0,
          ),
          itemCount: roles.length,
          itemBuilder: (context, index) {
            final role = roles[index];
            return _buildRoleCard(context, role);
          },
        );
      },
    );
  }

  Widget _buildRoleCard(BuildContext context, VoiceActorRoleItemModel role) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return InkWell(
      onTap: () {
        if (role.animeId != null && role.animeId! > 0) {
          final partialAnime = AnimeModel(
            id: role.animeId!,
            anilistId: role.anilistId,
            titleRomaji: role.animeTitle,
            titleEnglish: role.animeTitle,
            coverImageLarge: role.animeCover,
            coverImageMedium: role.animeCover,
            format: role.format,
            seasonYear: role.year,
            avgScore: role.score,
          );
          context.push('/anime/${role.animeId}', extra: partialAnime);
        } else if (role.anilistId != null && role.anilistId! > 0) {
          GuardedNavigation.openAnimeDetailByAnilistId(
            context,
            ref,
            anilistId: role.anilistId!,
          );
        } else {
          // If neither ID is available, search for title
          context.push('/search?q=${Uri.encodeComponent(role.animeTitle)}');
        }
      },
      borderRadius: BorderRadius.circular(12),
      child: Container(
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: colorScheme.outlineVariant.withValues(alpha: 0.2)),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Poster with Overlays (exact 2:3 ratio)
            AspectRatio(
              aspectRatio: 2 / 3,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  role.animeCover != null
                      ? CachedNetworkImage(
                          imageUrl: role.animeCover!,
                          fit: BoxFit.cover,
                          placeholder: (_, _) => Container(color: colorScheme.surfaceContainerHighest),
                          errorWidget: (_, _, _) => Container(color: colorScheme.surfaceContainerHighest),
                        )
                      : Container(color: colorScheme.surfaceContainerHighest),

                  // Format Badge (e.g. TV, MOVIE)
                  if (role.format != null)
                    Positioned(
                      top: 6,
                      left: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.75),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          role.format!,
                          style: const TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),

                  // Score Badge
                  if (role.score != null)
                    Positioned(
                      bottom: 6,
                      right: 6,
                      child: ScoreBadge(score: role.score, size: 22),
                    ),

                  // Year Badge
                  if (role.year != null)
                    Positioned(
                      bottom: 6,
                      left: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.7),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          '${role.year}',
                          style: const TextStyle(fontSize: 9, color: Colors.white),
                        ),
                      ),
                    ),
                ],
              ),
            ),

            // Card Bottom Details (Anime Title + Character Voiced Pill)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    // Anime Title
                    Text(
                      role.animeTitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                        height: 1.15,
                        fontSize: 11,
                      ),
                    ),

                    // Character Voiced Pill
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2.5),
                      decoration: BoxDecoration(
                        color: colorScheme.primaryContainer.withValues(alpha: 0.35),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Row(
                        children: [
                          if (role.characterImage != null) ...[
                            Semantics(
                              label: 'Character avatar: ${role.characterName}',
                              image: true,
                              child: ClipOval(
                                child: SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CachedNetworkImage(
                                    imageUrl: role.characterImage!,
                                    fit: BoxFit.cover,
                                    errorWidget: (_, _, _) => const Icon(Symbols.person, size: 10),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),
                          ] else
                            Icon(Symbols.person, size: 11, color: colorScheme.primary),
                          const SizedBox(width: 2),
                          Expanded(
                            child: Text(
                              role.characterName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w600,
                                color: colorScheme.onPrimaryContainer,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
