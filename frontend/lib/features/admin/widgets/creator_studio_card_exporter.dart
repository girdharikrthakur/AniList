import 'dart:ui' as ui;
import 'package:cached_network_image/cached_network_image.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_spacing.dart';
import 'package:anitrack/core/theme/app_transitions.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/discover/providers/discover_providers.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/models/anime_model.dart';
import 'package:anitrack/shared/widgets/anime_catalog_picker_dialog.dart';
import 'package:anitrack/shared/widgets/glass_container.dart';

enum StudioCardTheme {
  cyberpunk(
    label: 'Cyberpunk Neon',
    primaryGradient: [Color(0xFF6366F1), Color(0xFFEC4899)],
    accentColor: Color(0xFF22D3EE),
    cardBg: Color(0xFF0D0E18),
    vignetteColors: [Color(0x000D0E18), Color(0xCC0D0E18), Color(0xF20D0E18)],
    borderColor: Color(0xFF6366F1),
  ),
  goldMasterpiece(
    label: 'Golden Prestige',
    primaryGradient: [Color(0xFFF59E0B), Color(0xFFEF4444)],
    accentColor: Color(0xFFFBBF24),
    cardBg: Color(0xFF140F0A),
    vignetteColors: [Color(0x00140F0A), Color(0xCC140F0A), Color(0xF2140F0A)],
    borderColor: Color(0xFFF59E0B),
  ),
  frostedGlass(
    label: 'Frosted Glass',
    primaryGradient: [Color(0xFF3B82F6), Color(0xFF10B981)],
    accentColor: Color(0xFF6EE7B7),
    cardBg: Color(0xFF0F172A),
    vignetteColors: [Color(0x000F172A), Color(0xB30F172A), Color(0xEE0F172A)],
    borderColor: Color(0xFF38BDF8),
  ),
  crimsonHype(
    label: 'Crimson Shonen',
    primaryGradient: [Color(0xFFDC2626), Color(0xFFEA580C)],
    accentColor: Color(0xFFFB923C),
    cardBg: Color(0xFF180A0A),
    vignetteColors: [Color(0x00180A0A), Color(0xCC180A0A), Color(0xF2180A0A)],
    borderColor: Color(0xFFDC2626),
  );

  final String label;
  final List<Color> primaryGradient;
  final Color accentColor;
  final Color cardBg;
  final List<Color> vignetteColors;
  final Color borderColor;

  const StudioCardTheme({
    required this.label,
    required this.primaryGradient,
    required this.accentColor,
    required this.cardBg,
    required this.vignetteColors,
    required this.borderColor,
  });
}

class CreatorStudioCardExporter extends ConsumerStatefulWidget {
  final AnimeModel? initialAnime;

  const CreatorStudioCardExporter({
    super.key,
    this.initialAnime,
  });

  static Future<void> show(BuildContext context, {AnimeModel? anime}) {
    final isMobile = MediaQuery.of(context).size.width < 768;
    if (isMobile) {
      return Navigator.of(context).push(
        MaterialPageRoute(
          fullscreenDialog: true,
          builder: (context) => CreatorStudioCardExporter(initialAnime: anime),
        ),
      );
    }

    return showAniDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.8),
      blurSigma: 14.0,
      builder: (context) => Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        backgroundColor: Colors.transparent,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1080, maxHeight: 840),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: CreatorStudioCardExporter(initialAnime: anime),
          ),
        ),
      ),
    );
  }

  @override
  ConsumerState<CreatorStudioCardExporter> createState() => _CreatorStudioCardExporterState();
}

class _CreatorStudioCardExporterState extends ConsumerState<CreatorStudioCardExporter> {
  final GlobalKey _cardBoundaryKey = GlobalKey();
  late TextEditingController _headlineController;
  late TextEditingController _creatorHandleController;

  AnimeModel? _selectedAnime;
  String _aspectRatioMode = '16:9'; // '16:9', '9:16', '1:1'
  String _badgeStyle = 'Masterpiece';
  StudioCardTheme _selectedTheme = StudioCardTheme.cyberpunk;
  bool _showRating = true;
  bool _isExporting = false;

  final List<String> _headlinePresets = [
    'Peak Fiction of the Season',
    'Anime of the Year Material',
    'Absolute Masterpiece Cinema',
    'An Underrated Hidden Gem',
    'Unreal Sakuga & Animation',
  ];

  final List<String> _badgePresets = [
    'Masterpiece',
    '9.5 / 10',
    'Top 1% Ranked',
    'Must Watch',
    'S-Tier Classic',
  ];

  @override
  void initState() {
    super.initState();
    _selectedAnime = widget.initialAnime;
    final currentUser = ref.read(currentUserProvider);
    _headlineController = TextEditingController(text: 'Peak Fiction of the Season');
    _creatorHandleController = TextEditingController(
      text: currentUser != null ? '@${currentUser.username}' : '@AniTrackMember',
    );
  }

  @override
  void dispose() {
    _headlineController.dispose();
    _creatorHandleController.dispose();
    super.dispose();
  }

  Future<void> _exportPngCard(AnimeModel? anime) async {
    if (anime == null) {
      InAppNotification.warning(context, 'Select an anime before exporting.');
      return;
    }
    setState(() => _isExporting = true);
    try {
      final boundary = _cardBoundaryKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) return;

      final ui.Image image = await boundary.toImage(pixelRatio: 2.5);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) return;

      final bytes = byteData.buffer.asUint8List();
      final slug = anime.displayTitle
          .toLowerCase()
          .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
          .replaceAll(RegExp(r'^_+|_+$'), '');
      final safeName = '${slug.isEmpty ? 'anime' : slug}_social_card.png';

      final savedPath = await FilePicker.saveFile(
        dialogTitle: 'Save Social Card PNG',
        fileName: safeName,
        type: FileType.custom,
        allowedExtensions: const ['png'],
        bytes: bytes,
      );

      if (!mounted) return;
      if (kIsWeb) {
        InAppNotification.success(
          context,
          'Downloaded $_aspectRatioMode card (${bytes.length ~/ 1024} KB)',
        );
      } else if (savedPath != null && savedPath.isNotEmpty) {
        InAppNotification.success(
          context,
          'Saved $_aspectRatioMode card (${bytes.length ~/ 1024} KB)',
        );
      } else {
        InAppNotification.info(context, 'Export canceled.');
      }
    } catch (_) {
      if (mounted) {
        InAppNotification.error(
          context,
          'Export failed. Please check file permissions and try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final bundle = ref.watch(discoverBundleProvider).valueOrNull;

    final animeList = <AnimeModel>[];
    if (_selectedAnime != null) animeList.add(_selectedAnime!);
    if (bundle != null) {
      for (final a in bundle.trending) {
        if (!animeList.any((item) => item.id == a.id)) animeList.add(a);
      }
    }

    final currentAnime = _selectedAnime ?? (animeList.isNotEmpty ? animeList.first : null);
    final isMobile = MediaQuery.of(context).size.width < 768;

    if (isMobile) {
      return Scaffold(
        backgroundColor: theme.scaffoldBackgroundColor,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          title: const Text('Social Card Studio', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          leading: IconButton(
            icon: const Icon(Symbols.close),
            onPressed: () => Navigator.of(context).pop(),
          ),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: AniButton(
                size: AniButtonSize.small,
                label: 'Export',
                icon: Symbols.download,
                isLoading: _isExporting,
                onPressed: _isExporting ? null : () => _exportPngCard(currentAnime),
              ),
            ),
          ],
        ),
        body: SingleChildScrollView(
          child: Column(
            children: [
              // Top Scaled Preview Canvas
              Container(
                width: double.infinity,
                decoration: AppSurfaces.panelDecoration(context, radius: 0),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: RepaintBoundary(
                      key: _cardBoundaryKey,
                      child: _buildVisualCard(currentAnime),
                    ),
                  ),
                ),
              ),
              // Bottom Controls
              Padding(
                padding: const EdgeInsets.all(20),
                child: _buildControls(theme, animeList, currentAnime),
              ),
            ],
          ),
        ),
      );
    }

    // Desktop/Tablet Split Workstation
    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: Column(
        children: [
          // Top Studio Header Bar (aligned with split panes below)
          Container(
            height: 58,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Row(
                    children: [
                      IconButton(
                        icon: const Icon(Symbols.close, size: 20),
                        tooltip: 'Close',
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: cs.primary.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(Symbols.palette, color: cs.primary, size: 17, fill: 1),
                      ),
                      const SizedBox(width: 10),
                      const Flexible(
                        child: Text(
                          'Creator Studio: Social Card Exporter',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                AniButton.primary(
                  size: AniButtonSize.small,
                  label: 'Export High-Res PNG',
                  icon: Symbols.download,
                  isLoading: _isExporting,
                  onPressed: _isExporting ? null : () => _exportPngCard(currentAnime),
                ),
              ],
            ),
          ),
          Divider(
            height: 1,
            thickness: 0.5,
            color: cs.outlineVariant.withValues(alpha: 0.25),
          ),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Left: Visual Preview Canvas
                Expanded(
                  flex: 6,
                  child: Container(
                    decoration: AppSurfaces.panelDecoration(context, radius: 0),
                    alignment: Alignment.center,
                    padding: const EdgeInsets.all(24),
                    child: Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: RepaintBoundary(
                          key: _cardBoundaryKey,
                          child: _buildVisualCard(currentAnime),
                        ),
                      ),
                    ),
                  ),
                ),
                // Right: Studio Customization Controls
                Expanded(
                  flex: 5,
                  child: GlassContainer(
                    borderRadius: BorderRadius.zero,
                    shadows: const [],
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(16),
                      child: _buildControls(theme, animeList, currentAnime),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildControls(ThemeData theme, List<AnimeModel> animeList, AnimeModel? currentAnime) {
    final cs = theme.colorScheme;
    final aspectOptions = [
      (value: '16:9', icon: Symbols.tv, label: '16:9 YT / X'),
      (value: '1:1', icon: Symbols.crop_square, label: '1:1 Square'),
      (value: '9:16', icon: Symbols.smartphone, label: '9:16 Reel'),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Format & Aspect Ratio (3-column equal grid)
        _buildControlSection(
          theme,
          title: 'Format & Aspect Ratio',
          icon: Symbols.aspect_ratio,
          child: Row(
            children: [
              for (int i = 0; i < aspectOptions.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(
                  child: _buildSelectableTile(
                    context: context,
                    selected: _aspectRatioMode == aspectOptions[i].value,
                    onTap: () => setState(() => _aspectRatioMode = aspectOptions[i].value),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          aspectOptions[i].icon,
                          size: 15,
                          color: _aspectRatioMode == aspectOptions[i].value
                              ? cs.primary
                              : cs.onSurfaceVariant,
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            aspectOptions[i].label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: _aspectRatioMode == aspectOptions[i].value
                                  ? FontWeight.w700
                                  : FontWeight.w600,
                              color: _aspectRatioMode == aspectOptions[i].value
                                  ? cs.primary
                                  : cs.onSurface,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 2. Card Visual Aesthetic (2x2 uniform grid)
        _buildControlSection(
          theme,
          title: 'Card Visual Aesthetic',
          icon: Symbols.palette,
          child: _buildUniformGrid(
            columns: 2,
            spacing: 8,
            runSpacing: 8,
            children: StudioCardTheme.values.map((t) {
              final isSel = _selectedTheme == t;
              return _buildSelectableTile(
                context: context,
                selected: isSel,
                onTap: () => setState(() => _selectedTheme = t),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          Container(
                            width: 11,
                            height: 11,
                            decoration: BoxDecoration(
                              gradient: LinearGradient(colors: t.primaryGradient),
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              t.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: isSel ? FontWeight.w700 : FontWeight.w600,
                                color: isSel ? cs.primary : cs.onSurface,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (isSel)
                      Icon(Symbols.check_circle, size: 15, color: cs.primary, fill: 1),
                  ],
                ),
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 12),

        // 3. Anime Selection
        _buildControlSection(
          theme,
          title: 'Anime Selection',
          icon: Symbols.movie,
          trailing: AniButton.tonal(
            size: AniButtonSize.small,
            icon: Symbols.search,
            label: 'Search Catalog',
            onPressed: () async {
              final picked = await AnimeCatalogPickerDialog.show(
                context,
                ref,
                title: 'Choose Social Card Anime',
                initialSuggestions: animeList.take(10).toList(),
              );
              if (picked != null && mounted) {
                setState(() => _selectedAnime = picked);
              }
            },
          ),
          child: AniDropdown<int>(
            value: currentAnime?.id,
            width: double.infinity,
            height: AppDimensions.controlMd,
            isDense: true,
            searchable: true,
            prefixIcon: Symbols.movie_filter,
            hint: 'Select an anime...',
            items: animeList
                .map(
                  (a) => AniDropdownItem<int>(
                    value: a.id,
                    label: a.displayTitle,
                  ),
                )
                .toList(),
            onChanged: (id) {
              final idx = animeList.indexWhere((item) => item.id == id);
              if (idx != -1) {
                setState(() => _selectedAnime = animeList[idx]);
              }
            },
          ),
        ),
        const SizedBox(height: 12),

        // 4. Punchy Social Headline & Presets (2-column grid, zero horizontal clipping)
        _buildControlSection(
          theme,
          title: 'Punchy Social Headline',
          icon: Symbols.edit,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AniTextField(
                controller: _headlineController,
                hintText: 'Write a punchy headline...',
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 8),
              _buildUniformGrid(
                columns: 2,
                spacing: 8,
                runSpacing: 8,
                children: _headlinePresets.map((preset) {
                  final isSel = _headlineController.text == preset;
                  return _buildSelectableTile(
                    context: context,
                    selected: isSel,
                    onTap: () {
                      _headlineController.text = preset;
                      setState(() {});
                    },
                    child: Text(
                      preset,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: isSel ? FontWeight.w700 : FontWeight.w500,
                        color: isSel ? cs.primary : cs.onSurfaceVariant,
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 5. Badge Stamp (uniform grid)
        _buildControlSection(
          theme,
          title: 'Badge Stamp',
          icon: Symbols.verified,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildUniformGrid(
                columns: 3,
                spacing: 8,
                runSpacing: 8,
                children: _badgePresets.take(3).map((b) => _buildBadgeTile(cs, b)).toList(),
              ),
              if (_badgePresets.length > 3) ...[
                const SizedBox(height: 8),
                _buildUniformGrid(
                  columns: 2,
                  spacing: 8,
                  runSpacing: 8,
                  children: _badgePresets.skip(3).map((b) => _buildBadgeTile(cs, b)).toList(),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 6. Watermark & Details
        _buildControlSection(
          theme,
          title: 'Watermark & Details',
          icon: Symbols.branding_watermark,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AniTextField(
                controller: _creatorHandleController,
                prefixIcon: Symbols.alternate_email,
                hintText: '@YourHandle',
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: AppSurfaces.panelDecoration(context, radius: 10),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        'Show Community Score Rating',
                        style: TextStyle(
                          color: cs.onSurfaceVariant,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Switch.adaptive(
                      value: _showRating,
                      onChanged: (val) => setState(() => _showRating = val),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildBadgeTile(ColorScheme cs, String label) {
    final isSel = _badgeStyle == label;
    return _buildSelectableTile(
      context: context,
      selected: isSel,
      onTap: () => setState(() => _badgeStyle = label),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (isSel) ...[
            Icon(Symbols.check, size: 13, color: cs.primary),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: isSel ? FontWeight.w700 : FontWeight.w600,
                color: isSel ? cs.primary : cs.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildControlSection(
    ThemeData theme, {
    required String title,
    required IconData icon,
    Widget? trailing,
    required Widget child,
  }) {
    final cs = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: cs.surfaceContainerLow.withValues(alpha: 0.48),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(child: _buildSectionHeader(theme, title, icon)),
              if (trailing != null) ...[
                const SizedBox(width: 8),
                trailing,
              ],
            ],
          ),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }

  Widget _buildUniformGrid({
    required int columns,
    required double spacing,
    required double runSpacing,
    required List<Widget> children,
  }) {
    final rows = <Widget>[];
    for (int i = 0; i < children.length; i += columns) {
      if (i > 0) rows.add(SizedBox(height: runSpacing));
      final rowChildren = <Widget>[];
      for (int c = 0; c < columns; c++) {
        if (c > 0) rowChildren.add(SizedBox(width: spacing));
        final idx = i + c;
        if (idx < children.length) {
          rowChildren.add(Expanded(child: children[idx]));
        } else if (children.length > columns && i + columns > children.length) {
          // If last row has only 1 odd item in a 2-col grid, let the item span cleanly
          break;
        }
      }
      rows.add(Row(children: rowChildren));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: rows);
  }

  Widget _buildSelectableTile({
    required BuildContext context,
    required bool selected,
    required VoidCallback onTap,
    required Widget child,
  }) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: selected
              ? BoxDecoration(
                  color: cs.primary.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: cs.primary.withValues(alpha: 0.55)),
                )
              : AppSurfaces.panelDecoration(
                  context,
                  radius: 10,
                  borderColor: cs.outlineVariant.withValues(alpha: 0.22),
                ),
          child: child,
        ),
      ),
    );
  }

  Widget _buildSectionHeader(ThemeData theme, String title, IconData icon) {
    final cs = theme.colorScheme;
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(5),
          decoration: BoxDecoration(
            color: cs.primary.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(7),
          ),
          child: Icon(icon, size: 14, color: cs.primary, fill: 1),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: cs.onSurface,
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.2,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildVisualCard(AnimeModel? anime) {
    if (anime == null) {
      return Container(
        width: 480,
        height: 270,
        decoration: BoxDecoration(
          color: const Color(0xFF12131D),
          borderRadius: BorderRadius.circular(16),
        ),
        child: const Center(child: Text('Select an anime to preview', style: TextStyle(color: Colors.white54))),
      );
    }

    double cardW = 540;
    double cardH = 303.75; // 16:9
    if (_aspectRatioMode == '1:1') {
      cardW = 420;
      cardH = 420;
    } else if (_aspectRatioMode == '9:16') {
      cardW = 320;
      cardH = 568.8;
    }

    final bannerUrl = anime.bannerImage?.isNotEmpty == true
        ? anime.bannerImage!
        : (anime.coverImageLarge ?? '');
    final posterUrl = anime.coverImageMedium ?? anime.coverImageLarge ?? '';
    final normalizedScore = anime.avgScore != null
        ? (anime.avgScore! > 10 ? anime.avgScore! / 10.0 : anime.avgScore!)
        : null;
    final scoreStr = normalizedScore != null ? '${normalizedScore.toStringAsFixed(1)} / 10' : 'NR';
    final seasonStr = anime.season != null && anime.seasonYear != null
        ? '${anime.season} ${anime.seasonYear}'
        : (anime.seasonYear != null ? '${anime.seasonYear}' : 'Simulcast');

    return Container(
      width: cardW,
      height: cardH,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: _selectedTheme.cardBg,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: _selectedTheme.borderColor.withValues(alpha: 0.22),
            blurRadius: 28,
            spreadRadius: 1,
            offset: const Offset(0, 8),
          ),
          const BoxShadow(
            color: Colors.black54,
            blurRadius: 20,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          // 1. High-Res Anime Backdrop
          if (bannerUrl.isNotEmpty)
            CachedNetworkImage(
              imageUrl: bannerUrl,
              fit: BoxFit.cover,
              errorWidget: (_, _, _) => Container(color: _selectedTheme.cardBg),
            ),

          // 2. Multi-stop Cinematic Dark Vignette
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: _selectedTheme.vignetteColors,
                stops: const [0.0, 0.55, 1.0],
              ),
            ),
          ),

          // 3. Ambient Radial Glow Top Corner
          Positioned(
            top: -40,
            right: -40,
            child: Container(
              width: 180,
              height: 180,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    _selectedTheme.accentColor.withValues(alpha: 0.35),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),

          // 4. Content Elements
          Padding(
            padding: EdgeInsets.all(_aspectRatioMode == '9:16' ? 22 : 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top Row: Badge + Rating Pill + Handle
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: _selectedTheme.primaryGradient,
                          ),
                          borderRadius: BorderRadius.circular(8),
                          boxShadow: [
                            BoxShadow(
                              color: _selectedTheme.primaryGradient.first.withValues(alpha: 0.4),
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Text(
                          _badgeStyle.toUpperCase(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.8,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (_showRating)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              margin: const EdgeInsets.only(right: 6),
                              decoration: BoxDecoration(
                                color: Colors.black54,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                scoreStr,
                                style: const TextStyle(
                                  color: Color(0xFFFBBF24),
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          Flexible(
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: Colors.black45,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                _creatorHandleController.text,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),

                const Spacer(),

                // Bottom: Poster Thumbnail + Typography Block
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        boxShadow: const [
                          BoxShadow(
                            color: Colors.black87,
                            blurRadius: 12,
                            offset: Offset(0, 6),
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: SizedBox(
                          width: _aspectRatioMode == '9:16' ? 70 : 62,
                          height: _aspectRatioMode == '9:16' ? 98 : 88,
                          child: posterUrl.isNotEmpty
                              ? CachedNetworkImage(
                                  imageUrl: posterUrl,
                                  fit: BoxFit.cover,
                                  errorWidget: (_, _, _) => Container(
                                    color: _selectedTheme.cardBg,
                                    child: const Icon(Symbols.movie, color: Colors.white54),
                                  ),
                                )
                              : Container(
                                  color: _selectedTheme.cardBg,
                                  child: const Icon(Symbols.movie, color: Colors.white54),
                                ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),

                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: _selectedTheme.accentColor.withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              '$seasonStr • ${anime.format ?? 'TV'}',
                              style: TextStyle(
                                color: _selectedTheme.accentColor,
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.4,
                              ),
                            ),
                          ),
                          const SizedBox(height: 5),

                          Text(
                            _headlineController.text,
                            maxLines: _aspectRatioMode == '9:16' ? 3 : 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: _aspectRatioMode == '9:16' ? 18 : 17,
                              fontWeight: FontWeight.w900,
                              height: 1.15,
                              shadows: const [
                                Shadow(color: Colors.black, blurRadius: 8, offset: Offset(0, 2)),
                              ],
                            ),
                          ),
                          const SizedBox(height: 4),

                          Text(
                            anime.displayTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.85),
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
