import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_spacing.dart';
import 'package:anitrack/core/l10n/anime_search_matcher.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/core/providers/user_preferences_provider.dart';
import 'package:anitrack/core/router/guarded_navigation.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/core/theme/app_colors.dart';
import 'package:anitrack/features/search/providers/search_provider.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/models/anime_model.dart';
import 'package:anitrack/shared/widgets/ani_network_image.dart';
import 'package:anitrack/shared/widgets/glass_container.dart';

/// Floating command-palette quick search overlay for instant anime lookup,
/// keyboard navigation (Up/Down/Enter/Esc), and deep jump to full filters.
class AnimeSearchCommandPalette extends ConsumerStatefulWidget {
  final BuildContext hostContext;

  const AnimeSearchCommandPalette({
    super.key,
    required this.hostContext,
  });

  static bool _isOpen = false;

  static Future<void> show(BuildContext context) async {
    if (_isOpen) return;
    _isOpen = true;
    try {
      await showGeneralDialog<void>(
        context: context,
        barrierDismissible: true,
        barrierLabel: 'Dismiss quick anime search',
        barrierColor: Colors.black.withValues(alpha: 0.56),
        transitionDuration: const Duration(milliseconds: 160),
        pageBuilder: (dialogCtx, _, _) {
          return AnimeSearchCommandPalette(hostContext: context);
        },
        transitionBuilder: (_, anim, _, child) {
          final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutCubic);
          return FadeTransition(
            opacity: curved,
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.97, end: 1.0).animate(curved),
              child: child,
            ),
          );
        },
      );
    } finally {
      _isOpen = false;
    }
  }

  @override
  ConsumerState<AnimeSearchCommandPalette> createState() =>
      _AnimeSearchCommandPaletteState();
}

class _AnimeSearchCommandPaletteState
    extends ConsumerState<AnimeSearchCommandPalette> {
  final TextEditingController _controller = TextEditingController();
  final FocusNode _inputFocusNode = FocusNode();
  final ScrollController _listScrollController = ScrollController();

  Timer? _debounce;
  CancelToken? _cancelToken;
  int _requestGeneration = 0;
  int _selectedIndex = 0;
  bool _isRefining = false;
  List<AnimeModel> _results = const [];

  @override
  void initState() {
    super.initState();
    _loadInitialQuickPicks();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _inputFocusNode.requestFocus();
        ref.read(quickIndexProvider);
      }
    });
  }

  void _loadInitialQuickPicks() {
    final notifier = ref.read(searchProvider.notifier);
    _results = notifier.quickSearchLocal('', limit: 8);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _cancelToken?.cancel('Palette closed');
    _controller.dispose();
    _inputFocusNode.dispose();
    _listScrollController.dispose();
    super.dispose();
  }

  void _onQueryChanged(String raw) {
    final query = SearchNotifier.normalizeQuery(raw);
    _debounce?.cancel();
    _cancelToken?.cancel('Superseded');
    final gen = ++_requestGeneration;

    final local = ref.read(searchProvider.notifier).quickSearchLocal(
          query,
          limit: query.isEmpty ? 8 : 10,
        );

    final shouldRefineRemote = query.length >= 3 || (query.length >= 2 && local.isEmpty);
    setState(() {
      _results = local;
      _selectedIndex = 0;
      _isRefining = shouldRefineRemote;
    });

    if (!shouldRefineRemote) {
      return;
    }

    _debounce = Timer(const Duration(milliseconds: 300), () async {
      final token = CancelToken();
      _cancelToken = token;
      try {
        final dio = ref.read(dioProvider);
        final filter18Plus = ref.read(userPreferencesProvider).filter18Plus;
        final res = await dio.get(
          '/search',
          queryParameters: {
            'q': query,
            'per_page': 8,
            'filter_18_plus': filter18Plus,
            if (local.isEmpty) 'force_online': true,
          },
          cancelToken: token,
        );
        if (!mounted || gen != _requestGeneration) return;
        final data = res.data;
        final rawItems = (data is Map ? data['items'] : null) as List<dynamic>? ?? const [];
        final remote = rawItems
            .whereType<Map>()
            .map((m) => AnimeModel.fromJson(Map<String, dynamic>.from(m)))
            .where((a) => !filter18Plus || !a.is18Plus)
            .toList();
        final combined = SearchNotifier.dedupeAnimeResults([
          ...local,
          ...remote,
        ]);
        combined.sort((a, b) {
          final sa = AnimeSearchMatcher.scoreQuickIndexMatch(
            a,
            query,
            allowFuzzyTitle: true,
          );
          final sb = AnimeSearchMatcher.scoreQuickIndexMatch(
            b,
            query,
            allowFuzzyTitle: true,
          );
          final cmp = sb.compareTo(sa);
          if (cmp != 0) return cmp;
          return (b.popularity ?? 0).compareTo(a.popularity ?? 0);
        });
        final topCombined = combined.take(10).toList();
        setState(() {
          _results = topCombined;
          if (_selectedIndex >= topCombined.length) {
            _selectedIndex = 0;
          }
          _isRefining = false;
        });
      } on DioException catch (e) {
        if (e.type == DioExceptionType.cancel || !mounted || gen != _requestGeneration) {
          return;
        }
        setState(() => _isRefining = false);
      } catch (_) {
        if (!mounted || gen != _requestGeneration) return;
        setState(() => _isRefining = false);
      }
    });
  }

  void _openAnime(AnimeModel anime) {
    final query = _controller.text.trim();
    if (query.isNotEmpty) {
      ref.read(recentSearchesProvider.notifier).addSearch(query);
    }
    Navigator.of(context).pop();
    if (!widget.hostContext.mounted) return;
    if (GoRouter.maybeOf(widget.hostContext) != null) {
      GuardedNavigation.openAnimeDetail(
        widget.hostContext,
        ref,
        animeId: anime.id,
        initialAnime: anime,
      );
    }
  }

  void _openFullSearchPage({bool forceOnline = false}) {
    final query = _controller.text.trim();
    Navigator.of(context).pop();
    if (!widget.hostContext.mounted) return;
    if (query.isNotEmpty) {
      if (forceOnline) {
        ref.read(searchProvider.notifier).submitSearch(query, forceOnline: true);
      } else {
        ref.read(searchProvider.notifier).onQueryChanged(query);
      }
    }
    final router = GoRouter.maybeOf(widget.hostContext);
    if (router != null) {
      router.go(AppRoutes.search);
      ref.read(searchFocusRequestProvider.notifier).state++;
    }
  }

  void _moveSelection(int delta) {
    if (_results.isEmpty) return;
    setState(() {
      _selectedIndex = (_selectedIndex + delta).clamp(0, _results.length - 1);
    });
  }

  void _activateSelection() {
    if (_results.isNotEmpty &&
        _selectedIndex >= 0 &&
        _selectedIndex < _results.length) {
      _openAnime(_results[_selectedIndex]);
      return;
    }
    if (_controller.text.trim().isNotEmpty) {
      _openFullSearchPage(forceOnline: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AsyncValue<List<AnimeModel>>>(quickIndexProvider, (_, next) {
      if (!mounted || !next.hasValue) return;
      final q = SearchNotifier.normalizeQuery(_controller.text);
      final refreshed = ref.read(searchProvider.notifier).quickSearchLocal(
            q,
            limit: q.isEmpty ? 8 : 10,
          );
      setState(() {
        _results = refreshed;
        if (_selectedIndex >= _results.length) {
          _selectedIndex = 0;
        }
      });
    });
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final recent = ref.watch(recentSearchesProvider);
    final media = MediaQuery.of(context);
    final query = _controller.text.trim();

    // Contrasted tonal tiers for distinct separation across dark & light presets.
    final shellBg = isDark
        ? Color.alphaBlend(
            cs.surfaceContainerLow.withValues(alpha: 0.90),
            theme.scaffoldBackgroundColor,
          )
        : cs.surface;
    final headerFooterBg = isDark
        ? cs.surfaceContainer
        : cs.surfaceContainerLow;
    final dividerColor = cs.outlineVariant.withValues(
      alpha: isDark ? 0.45 : 0.34,
    );

    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            Navigator.of(context).pop(),
        const SingleActivator(LogicalKeyboardKey.arrowDown): () =>
            _moveSelection(1),
        const SingleActivator(LogicalKeyboardKey.arrowUp): () =>
            _moveSelection(-1),
        const SingleActivator(LogicalKeyboardKey.enter): _activateSelection,
      },
      child: Material(
        type: MaterialType.transparency,
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, viewportConstraints) {
              final maxViewportWidth = viewportConstraints.maxWidth.isFinite
                  ? viewportConstraints.maxWidth
                  : media.size.width;
              final maxViewportHeight = viewportConstraints.maxHeight.isFinite
                  ? viewportConstraints.maxHeight
                  : media.size.height;
              final isCompact = maxViewportWidth < 560;
              final availableHeight = (maxViewportHeight -
                      media.viewInsets.bottom -
                      (isCompact ? 36 : 84))
                  .clamp(240.0, 640.0);

              return Align(
                alignment: Alignment.topCenter,
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    isCompact ? 12 : 24,
                    isCompact ? 16 : 48,
                    isCompact ? 12 : 24,
                    16,
                  ),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: 720,
                      maxHeight: availableHeight,
                    ),
                child: Container(
                  key: const Key('anime_search_command_palette'),
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: shellBg,
                    borderRadius: AniSurfaceStyle.dialogBorderRadiusOf(context),
                    border: Border.all(
                      color: isDark
                          ? cs.outlineVariant.withValues(alpha: 0.58)
                          : cs.outlineVariant.withValues(alpha: 0.48),
                      width: 1.25,
                    ),
                    boxShadow: AppShadows.elevation2(context),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Distinct Contrasted Search Header Band
                      Container(
                        color: headerFooterBg,
                        padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
                        child: Row(
                          children: [
                            Container(
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                color: cs.primary.withValues(
                                  alpha: isDark ? 0.18 : 0.12,
                                ),
                                borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                                border: Border.all(
                                  color: cs.primary.withValues(alpha: 0.36),
                                ),
                              ),
                              child: Icon(
                                Symbols.search,
                                size: 18,
                                color: cs.primary,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: AniInputScrollGuard(
                                child: TextField(
                                  key: const Key('command_palette_search_input'),
                                  controller: _controller,
                                  focusNode: _inputFocusNode,
                                  autofocus: true,
                                  textInputAction: TextInputAction.search,
                                  scrollPhysics: aniInputScrollPhysics,
                                  style: theme.textTheme.bodyLarge?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                  onChanged: _onQueryChanged,
                                  onSubmitted: (_) => _activateSelection(),
                                  decoration: aniBorderlessInputDecoration(
                                    contentPadding:
                                        const EdgeInsets.symmetric(vertical: 6),
                                    hintText:
                                        'Search anime by title, studio, or genre...',
                                    hintStyle:
                                        theme.textTheme.bodyMedium?.copyWith(
                                      color: cs.onSurfaceVariant
                                          .withValues(alpha: 0.72),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            if (_isRefining)
                              Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: Text(
                                  'Refining...',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: cs.primary,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            if (query.isNotEmpty)
                              IconButton(
                                tooltip: 'Clear search',
                                visualDensity: VisualDensity.compact,
                                icon: const Icon(Symbols.close, size: 18),
                                onPressed: () {
                                  _controller.clear();
                                  _onQueryChanged('');
                                  _inputFocusNode.requestFocus();
                                },
                              )
                            else if (!isCompact)
                              const _PaletteKeyBadge(label: 'ESC'),
                          ],
                        ),
                      ),
                      Divider(height: 1, color: dividerColor),

                      // Contrasted Recent Searches Band when query is empty
                      if (query.isEmpty && recent.isNotEmpty) ...[
                        Container(
                          color: isDark
                              ? cs.surfaceContainerLow.withValues(alpha: 0.65)
                              : cs.surfaceContainerLowest,
                          padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Symbols.history,
                                        size: 14,
                                        color: cs.primary,
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        'RECENT SEARCHES',
                                        style:
                                            theme.textTheme.labelSmall?.copyWith(
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: 0.7,
                                          color: cs.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ),
                                  InkWell(
                                    borderRadius:
                                        AniSurfaceStyle.badgeBorderRadiusOf(
                                            context),
                                    onTap: () => ref
                                        .read(recentSearchesProvider.notifier)
                                        .clearAll(),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 2,
                                      ),
                                      child: Text(
                                        'Clear',
                                        style:
                                            theme.textTheme.labelSmall?.copyWith(
                                          color: cs.primary,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: [
                                  for (final term in recent.take(6))
                                    AniFilterChip(
                                      label: term,
                                      height: 26,
                                      onTap: () {
                                        _controller.text = term;
                                        _controller.selection =
                                            TextSelection.collapsed(
                                          offset: term.length,
                                        );
                                        _onQueryChanged(term);
                                      },
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        Divider(height: 1, color: dividerColor),
                      ],

                      // Results Area
                      Flexible(
                        child: _results.isEmpty
                            ? Padding(
                                padding: const EdgeInsets.all(AppSpacing.xl),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      query.isEmpty
                                          ? Symbols.travel_explore
                                          : Symbols.search_off,
                                      size: 32,
                                      color: cs.onSurfaceVariant
                                          .withValues(alpha: 0.7),
                                    ),
                                    const SizedBox(height: AppSpacing.sm),
                                    Text(
                                      query.isEmpty
                                          ? 'Type to jump directly to any anime'
                                          : 'No instant matches for "$query"',
                                      textAlign: TextAlign.center,
                                      style: theme.textTheme.titleSmall?.copyWith(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      query.isEmpty
                                          ? 'Use Up/Down to pick and Enter to open details, or launch full filters below.'
                                          : 'Press Enter or tap Full Search to search the complete catalog and online sources.',
                                      textAlign: TextAlign.center,
                                      style: theme.textTheme.bodySmall?.copyWith(
                                        color: cs.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                              )
                            : ListView.builder(
                                controller: _listScrollController,
                                shrinkWrap: true,
                                padding: const EdgeInsets.fromLTRB(
                                  12,
                                  10,
                                  12,
                                  10,
                                ),
                                itemCount: _results.length,
                                itemBuilder: (context, index) {
                                  final anime = _results[index];
                                  final isSelected = index == _selectedIndex;
                                  return _PaletteAnimeRow(
                                    anime: anime,
                                    compact: isCompact,
                                    selected: isSelected,
                                    onHover: () {
                                      if (_selectedIndex != index) {
                                        setState(() => _selectedIndex = index);
                                      }
                                    },
                                    onTap: () => _openAnime(anime),
                                  );
                                },
                              ),
                      ),

                      Divider(height: 1, color: dividerColor),
                      // Distinct Contrasted Footer Strip
                      Container(
                        color: headerFooterBg,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: isCompact
                                  ? Text(
                                      '${_results.length} quick matches',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.labelSmall?.copyWith(
                                        color: cs.onSurfaceVariant,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    )
                                  : Wrap(
                                      spacing: 12,
                                      runSpacing: 4,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      children: [
                                        Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            const _PaletteKeyBadge(
                                              label: 'Up/Down',
                                            ),
                                            const SizedBox(width: 5),
                                            Text(
                                              'Navigate',
                                              style: theme.textTheme.labelSmall
                                                  ?.copyWith(
                                                color: cs.onSurfaceVariant,
                                              ),
                                            ),
                                          ],
                                        ),
                                        Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            const _PaletteKeyBadge(
                                              label: 'Enter',
                                            ),
                                            const SizedBox(width: 5),
                                            Text(
                                              'Open',
                                              style: theme.textTheme.labelSmall
                                                  ?.copyWith(
                                                color: cs.onSurfaceVariant,
                                              ),
                                            ),
                                          ],
                                        ),
                                        Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            const _PaletteKeyBadge(
                                              label: 'Esc',
                                            ),
                                            const SizedBox(width: 5),
                                            Text(
                                              'Close',
                                              style: theme.textTheme.labelSmall
                                                  ?.copyWith(
                                                color: cs.onSurfaceVariant,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                            ),
                            const SizedBox(width: 12),
                            AniButton.primary(
                              key: const Key('command_palette_full_search_btn'),
                              size: AniButtonSize.small,
                              icon: Symbols.tune,
                              label: query.isEmpty
                                  ? 'Full Search'
                                  : 'Filter "$query"',
                              onPressed: _openFullSearchPage,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
            },
          ),
        ),
      ),
    );
  }
}

class _PaletteKeyBadge extends StatelessWidget {
  final String label;

  const _PaletteKeyBadge({required this.label});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: isDark ? cs.surfaceContainerHigh : cs.surface,
        borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
        border: Border.all(
          color: cs.outlineVariant.withValues(alpha: isDark ? 0.55 : 0.45),
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w800,
          color: cs.onSurface,
        ),
      ),
    );
  }
}

class _PaletteMetaBadge extends StatelessWidget {
  final String label;
  final bool subtleAccent;

  const _PaletteMetaBadge({
    required this.label,
    this.subtleAccent = false,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: subtleAccent
            ? cs.primary.withValues(alpha: isDark ? 0.16 : 0.11)
            : (isDark
                ? cs.surfaceContainerHighest.withValues(alpha: 0.72)
                : cs.surfaceContainer),
        borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
        border: Border.all(
          color: subtleAccent
              ? cs.primary.withValues(alpha: 0.35)
              : cs.outlineVariant.withValues(alpha: isDark ? 0.35 : 0.30),
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: subtleAccent ? cs.primary : cs.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _PaletteAnimeRow extends StatelessWidget {
  final AnimeModel anime;
  final bool compact;
  final bool selected;
  final VoidCallback onHover;
  final VoidCallback onTap;

  const _PaletteAnimeRow({
    required this.anime,
    required this.compact,
    required this.selected,
    required this.onHover,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final cover = anime.coverImageLarge ?? anime.coverImageMedium ?? '';
    final coverWidth = compact ? 48.0 : 56.0;
    final coverHeight = compact ? 68.0 : 80.0;

    final rawScore = anime.avgScore != null
        ? (anime.avgScore! > 10 ? anime.avgScore! / 10 : anime.avgScore!)
        : null;
    final scoreText = rawScore?.toStringAsFixed(1);
    final scoreColor = rawScore == null
        ? cs.primary
        : AppColors.adaptAccent(
            context,
            rawScore >= 7.5
                ? AppColors.highRating
                : (rawScore >= 6.0 ? AppColors.midRating : AppColors.lowRating),
          );

    final rowBg = selected
        ? Color.alphaBlend(
            cs.primary.withValues(alpha: isDark ? 0.20 : 0.11),
            isDark ? cs.surfaceContainerHigh : cs.surface,
          )
        : (isDark
            ? cs.surfaceContainer.withValues(alpha: 0.78)
            : cs.surfaceContainerLowest);

    final borderColor = selected
        ? cs.primary.withValues(alpha: isDark ? 0.75 : 0.65)
        : cs.outlineVariant.withValues(alpha: isDark ? 0.34 : 0.28);

    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: rowBg,
        borderRadius: AniSurfaceStyle.buttonBorderRadiusOf(context),
        child: InkWell(
          onTap: onTap,
          onHover: (hovering) {
            if (hovering) onHover();
          },
          borderRadius: AniSurfaceStyle.buttonBorderRadiusOf(context),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              borderRadius: AniSurfaceStyle.buttonBorderRadiusOf(context),
              border: Border.all(
                color: borderColor,
                width: selected ? 1.35 : 1.0,
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // Selection accent indicator pill
                AnimatedContainer(
                  duration: const Duration(milliseconds: 140),
                  width: 3,
                  height: coverHeight * 0.65,
                  margin: const EdgeInsets.only(right: 8),
                  decoration: BoxDecoration(
                    color: selected ? cs.primary : Colors.transparent,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),

                // Larger, framed cover poster
                Container(
                  width: coverWidth,
                  height: coverHeight,
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(
                      context,
                      compact: true,
                    ),
                    border: Border.all(
                      color: selected
                          ? cs.primary.withValues(alpha: 0.65)
                          : cs.outlineVariant.withValues(alpha: 0.45),
                      width: 1.2,
                    ),
                    boxShadow: selected
                        ? AppShadows.customGlow(
                            context,
                            color: Colors.black,
                            alpha: isDark ? 0.45 : 0.18,
                            blurRadius: 10,
                            offset: const Offset(0, 3),
                          )
                        : null,
                  ),
                  child: cover.isNotEmpty
                      ? AniNetworkImage(
                          imageUrl: cover,
                          fit: BoxFit.cover,
                          memCacheWidth: 200,
                          showRetryOnError: false,
                        )
                      : Container(
                          color: cs.surfaceContainerHighest,
                          child: Icon(
                            Symbols.movie,
                            size: 20,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                ),
                const SizedBox(width: 12),

                // Title & structured metadata badges
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        anime.displayTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyLarge?.copyWith(
                          fontSize: compact ? 13.5 : 14.5,
                          fontWeight: FontWeight.w700,
                          color: cs.onSurface,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 5,
                        runSpacing: 4,
                        children: [
                          if (anime.format != null && anime.format!.isNotEmpty)
                            _PaletteMetaBadge(
                              label: anime.format!,
                              subtleAccent: true,
                            ),
                          if (anime.seasonYear != null)
                            _PaletteMetaBadge(label: '${anime.seasonYear}'),
                          if (anime.episodes != null)
                            _PaletteMetaBadge(label: '${anime.episodes} EP'),
                          if (!compact)
                            for (final genre in anime.genres.take(2))
                              _PaletteMetaBadge(label: genre),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),

                // Score badge + navigation action cue
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (scoreText != null) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: scoreColor.withValues(
                            alpha: isDark ? 0.18 : 0.14,
                          ),
                          borderRadius:
                              AniSurfaceStyle.badgeBorderRadiusOf(context),
                          border: Border.all(
                            color: scoreColor.withValues(alpha: 0.45),
                          ),
                        ),
                        child: Text(
                          scoreText,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            color: scoreColor,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],
                    Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: selected
                            ? cs.primary
                            : cs.surfaceContainerHighest.withValues(alpha: 0.65),
                        borderRadius:
                            AniSurfaceStyle.badgeBorderRadiusOf(context),
                      ),
                      child: Icon(
                        selected
                            ? Symbols.keyboard_return
                            : Symbols.arrow_forward,
                        size: 16,
                        color: selected ? cs.onPrimary : cs.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
