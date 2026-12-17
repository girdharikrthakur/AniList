import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_spacing.dart';
import 'package:anitrack/core/l10n/app_locale.dart';
import 'package:anitrack/core/theme/app_transitions.dart';
import 'package:anitrack/features/anime_detail/models/anime_detail_model.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/ani_network_image.dart';
import 'package:anitrack/shared/widgets/glass_container.dart';

class CastDetailsModal extends StatefulWidget {
  final List<CharacterModel> characters;
  final List<String> availableLanguages;
  final String animeTitle;

  const CastDetailsModal({
    super.key,
    required this.characters,
    required this.availableLanguages,
    required this.animeTitle,
  });

  static void show(
    BuildContext context, {
    required List<CharacterModel> characters,
    required List<String> availableLanguages,
    required String animeTitle,
  }) {
    showAniDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.7),
      blurSigma: 14.0,
      builder: (_) => CastDetailsModal(
        characters: characters,
        availableLanguages: availableLanguages,
        animeTitle: animeTitle,
      ),
    );
  }

  @override
  State<CastDetailsModal> createState() => _CastDetailsModalState();
}

class _CastDetailsModalState extends State<CastDetailsModal> {
  String _searchQuery = '';
  String _selectedRole = 'ALL';
  late String _selectedLanguage;

  @override
  void initState() {
    super.initState();
    // Default to Japanese if available, else first available, else 'Japanese'
    if (widget.availableLanguages.contains('Japanese')) {
      _selectedLanguage = 'Japanese';
    } else if (widget.availableLanguages.isNotEmpty) {
      _selectedLanguage = widget.availableLanguages.first;
    } else {
      _selectedLanguage = 'Japanese';
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    // Filter characters
    final filtered = widget.characters.where((c) {
      if (_selectedRole != 'ALL' && c.role.toUpperCase() != _selectedRole) {
        return false;
      }
      if (_searchQuery.trim().isNotEmpty) {
        final q = _searchQuery.toLowerCase();
        final matchesChar = c.nameFull.toLowerCase().contains(q) ||
            (c.nameNative != null && c.nameNative!.toLowerCase().contains(q));
        final matchesVa = c.voiceActors.any(
            (v) => v.nameFull.toLowerCase().contains(q));
        if (!matchesChar && !matchesVa) return false;
      }
      return true;
    }).toList();

    final modalCard = ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 860, maxHeight: 720),
          child: GlassContainer(
            borderRadius: AniSurfaceStyle.dialogBorderRadiusOf(context),
            tier: GlassSurfaceTier.overlay,
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: colorScheme.primary.withValues(alpha: 0.15),
                        borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(
                          context,
                          compact: true,
                        ),
                      ),
                      child: Icon(Symbols.groups, color: colorScheme.primary, size: 22),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Full Cast & Characters',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            '${widget.characters.length} characters in ${widget.animeTitle}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Symbols.close),
                      tooltip: 'Close',
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // Search & Role Filters
                LayoutBuilder(
                  builder: (context, constraints) {
                    final roleChips = Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        AniFilterChip(
                          label: 'All',
                          isSelected: _selectedRole == 'ALL',
                          onTap: () => setState(() => _selectedRole = 'ALL'),
                        ),
                        AniFilterChip(
                          label: 'Main',
                          isSelected: _selectedRole == 'MAIN',
                          onTap: () => setState(() => _selectedRole = 'MAIN'),
                        ),
                        AniFilterChip(
                          label: 'Supporting',
                          isSelected: _selectedRole == 'SUPPORTING',
                          onTap: () => setState(() => _selectedRole = 'SUPPORTING'),
                        ),
                      ],
                    );

                    final searchField = AniTextField(
                      hintText: 'Search characters or voice actors...',
                      prefixIcon: Symbols.search,
                      showClearButton: true,
                      height: 36,
                      onChanged: (val) => setState(() => _searchQuery = val),
                    );

                    if (constraints.maxWidth < 560) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          searchField,
                          const SizedBox(height: 10),
                          roleChips,
                        ],
                      );
                    }

                    return Row(
                      children: [
                        Expanded(child: searchField),
                        const SizedBox(width: 12),
                        roleChips,
                      ],
                    );
                  },
                ),

                // Voice Actor Language filter (Only shown if more than 1 language exists)
                if (widget.availableLanguages.length > 1) ...[
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Icon(Symbols.translate, size: 15, color: colorScheme.onSurfaceVariant),
                      Text(
                        'Voice Actor Language:',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                          fontSize: 11,
                        ),
                      ),
                      ...widget.availableLanguages.map((lang) {
                        final isSel = _selectedLanguage.toLowerCase() == lang.toLowerCase();
                        return AniFilterChip(
                          label: lang,
                          isSelected: isSel,
                          onTap: () => setState(() => _selectedLanguage = lang),
                        );
                      }),
                    ],
                  ),
                ],

                const SizedBox(height: 14),
              const Divider(height: 1, thickness: 0.5),
              const SizedBox(height: 14),

              // Character & VA List
              Expanded(
                child: AniContentSwitcher(
                  animateSize: false,
                  child: KeyedSubtree(
                    key: ValueKey('$_selectedRole|$_selectedLanguage|$_searchQuery'),
                    child: filtered.isEmpty
                        ? Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Symbols.person_search,
                                    size: 48,
                                    color: colorScheme.onSurfaceVariant.withValues(alpha: 0.5)),
                                const SizedBox(height: 12),
                                Text(context.l10n.castNoMatchingCharacters,
                                    style: theme.textTheme.titleSmall?.copyWith(
                                        color: colorScheme.onSurfaceVariant)),
                              ],
                            ),
                          )
                        : LayoutBuilder(
                            builder: (context, modalConstraints) {
                              final w = modalConstraints.maxWidth;
                              final isNarrowCols = w < 860;
                              final cols = isNarrowCols ? 3 : (w / 320).floor().clamp(3, 5);
                              return GridView.builder(
                                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: cols,
                                  mainAxisExtent: isNarrowCols ? 148 : 96,
                                  mainAxisSpacing: isNarrowCols ? 8 : 10,
                                  crossAxisSpacing: isNarrowCols ? 8 : 12,
                                ),
                                itemCount: filtered.length,
                                itemBuilder: (context, index) {
                                  final char = filtered[index];
                                  final vaMatch = char.voiceActors.where(
                                    (v) => v.language.toLowerCase() == _selectedLanguage.toLowerCase(),
                                  );
                                  final va = vaMatch.isNotEmpty
                                      ? vaMatch.first
                                      : (char.voiceActors.isNotEmpty ? char.voiceActors.first : null);

                                  if (isNarrowCols) {
                                    return Container(
                                      padding: const EdgeInsets.all(7),
                                      decoration: AppSurfaces.cardDecoration(
                                        context,
                                        radius: AniSurfaceStyle.panelRadiusOf(context),
                                      ),
                                      child: Column(
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        children: [
                                          ClipRRect(
                                            borderRadius: BorderRadius.circular(AppRadius.pill),
                                            child: SizedBox(
                                              width: 48,
                                              height: 48,
                                              child: char.imageUrl != null
                                                  ? AniNetworkImage(
                                                      imageUrl: char.imageUrl!,
                                                      memCacheWidth: 144,
                                                      fit: BoxFit.cover,
                                                      showRetryOnError: false,
                                                      placeholder: Container(color: colorScheme.surfaceContainerHighest),
                                                      errorWidget: const Center(
                                                        child: Icon(Symbols.person, size: 20),
                                                      ),
                                                    )
                                                  : const Center(child: Icon(Symbols.person, size: 20)),
                                            ),
                                          ),
                                          const SizedBox(height: 6),
                                          Text(
                                            char.nameFull,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            textAlign: TextAlign.center,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.bold,
                                              fontSize: 11,
                                            ),
                                          ),
                                          Text(
                                            char.role.toUpperCase(),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 9,
                                              fontWeight: FontWeight.w700,
                                              color: char.role.toUpperCase() == 'MAIN'
                                                  ? colorScheme.primary
                                                  : colorScheme.onSurfaceVariant,
                                            ),
                                          ),
                                          if (va != null) ...[
                                            const SizedBox(height: 2),
                                            Text(
                                              va.nameFull,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              textAlign: TextAlign.center,
                                              style: TextStyle(
                                                fontSize: 9.5,
                                                color: colorScheme.onSurfaceVariant,
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    );
                                  }

                                  return Container(
                            padding: const EdgeInsets.all(8),
                            decoration: AppSurfaces.cardDecoration(context, radius: 12),
                            child: Row(
                              children: [
                                // Character Image
                                ClipRRect(
                                  borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(
                                    context,
                                    compact: true,
                                  ),
                                  child: Container(
                                    width: 54,
                                    height: double.infinity,
                                    color: colorScheme.surfaceContainerHighest,
                                    child: char.imageUrl != null
                                        ? AniNetworkImage(
                                            imageUrl: char.imageUrl!,
                                            memCacheWidth: 162,
                                            fit: BoxFit.cover,
                                            showRetryOnError: false,
                                            placeholder: Container(color: colorScheme.surfaceContainerHighest),
                                            errorWidget: const Center(
                                              child: Icon(Symbols.person, size: 24),
                                            ),
                                          )
                                        : const Center(child: Icon(Symbols.person, size: 24)),
                                  ),
                                ),
                                const SizedBox(width: 10),

                                // Character info
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Text(
                                        char.nameFull,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 12.5,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      if (char.nameNative != null)
                                        Text(
                                          char.nameNative!,
                                          style: TextStyle(
                                            fontSize: 10,
                                            color: colorScheme.onSurfaceVariant.withValues(alpha: 0.75),
                                          ),
                                          maxLines: 2,
                                          softWrap: true,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      const SizedBox(height: 4),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                                        decoration: BoxDecoration(
                                          color: char.role.toUpperCase() == 'MAIN'
                                              ? colorScheme.primary.withValues(alpha: 0.15)
                                              : colorScheme.surfaceContainerHighest,
                                          borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                                        ),
                                        child: Text(
                                          char.role.toUpperCase(),
                                          style: TextStyle(
                                            fontSize: 9,
                                            fontWeight: FontWeight.bold,
                                            color: char.role.toUpperCase() == 'MAIN'
                                                ? colorScheme.primary
                                                : colorScheme.onSurfaceVariant,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),

                                // Voice Actor info (Right)
                                if (va != null) ...[
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.end,
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        Text(
                                          va.nameFull,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w600,
                                            fontSize: 11.5,
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          textAlign: TextAlign.right,
                                        ),
                                        Text(
                                          va.language,
                                          style: TextStyle(
                                            fontSize: 9.5,
                                            color: colorScheme.onSurfaceVariant,
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          textAlign: TextAlign.right,
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  ClipOval(
                                    child: Container(
                                      width: 40,
                                      height: 40,
                                      color: colorScheme.surfaceContainerHighest,
                                      child: va.imageUrl != null
                                          ? AniNetworkImage(
                                              imageUrl: va.imageUrl!,
                                              memCacheWidth: 120,
                                              fit: BoxFit.cover,
                                              showRetryOnError: false,
                                              placeholder: Container(color: colorScheme.surfaceContainerHighest),
                                              errorWidget: const Center(
                                                child: Icon(Symbols.mic, size: 18),
                                              ),
                                            )
                                          : const Center(child: Icon(Symbols.mic, size: 18)),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          );
                        },
                      );
                    },
                  ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: modalCard,
    );
  }
}
