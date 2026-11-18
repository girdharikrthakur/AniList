import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/features/discover/providers/discover_providers.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/models/anime_model.dart';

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

    return showDialog(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.8),
      builder: (context) => Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        backgroundColor: Colors.transparent,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1000, maxHeight: 820),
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
    _headlineController = TextEditingController(text: 'Peak Fiction of the Season');
    _creatorHandleController = TextEditingController(text: '@AniTrackOfficial');
  }

  @override
  void dispose() {
    _headlineController.dispose();
    _creatorHandleController.dispose();
    super.dispose();
  }

  Future<void> _exportPngCard() async {
    setState(() => _isExporting = true);
    try {
      final boundary = _cardBoundaryKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) return;

      final ui.Image image = await boundary.toImage(pixelRatio: 2.5);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) return;

      final bytes = byteData.buffer.asUint8List();
      debugPrint('Generated Creator Studio card snapshot: ${bytes.length} bytes');

      if (mounted) {
        InAppNotification.success(
          context,
          'Rendered high-res $_aspectRatioMode social card (${bytes.length ~/ 1024} KB)',
        );
      }
    } catch (e) {
      if (mounted) {
        InAppNotification.error(
          context,
          'Export failed: $e',
        );
      }
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bundle = ref.watch(discoverBundleProvider).valueOrNull;

    final animeList = <AnimeModel>[];
    if (_selectedAnime != null) animeList.add(_selectedAnime!);
    if (bundle != null) {
      for (final a in bundle.trending) {
        if (!animeList.any((item) => item.id == a.id)) animeList.add(a);
      }
    }
    if (_selectedAnime == null && animeList.isNotEmpty) {
      _selectedAnime = animeList.first;
    }

    final currentAnime = _selectedAnime;
    final isMobile = MediaQuery.of(context).size.width < 768;

    if (isMobile) {
      return Scaffold(
        backgroundColor: const Color(0xFF0C0D14),
        appBar: AppBar(
          backgroundColor: const Color(0xFF12131D),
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
                onPressed: _exportPngCard,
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
                color: const Color(0xFF08080E),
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
              Container(
                color: const Color(0xFF12131D),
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
      backgroundColor: const Color(0xFF0C0D14),
      appBar: AppBar(
        backgroundColor: const Color(0xFF12131D),
        elevation: 0,
        title: const Row(
          children: [
            Icon(Symbols.palette, color: Color(0xFF818CF8), size: 22),
            SizedBox(width: 10),
            Text('Creator Studio: Social Card Exporter', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          ],
        ),
        leading: IconButton(
          icon: const Icon(Symbols.close),
          onPressed: () => Navigator.of(context).pop(),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: AniButton(
              size: AniButtonSize.small,
              label: 'Export High-Res PNG',
              icon: Symbols.download,
              isLoading: _isExporting,
              onPressed: _exportPngCard,
            ),
          ),
        ],
      ),
      body: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Left: Visual Preview Canvas
          Expanded(
            flex: 6,
            child: Container(
              color: const Color(0xFF08080E),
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
          const VerticalDivider(width: 1, color: Color(0xFF222436)),
          // Right: Studio Customization Controls
          Expanded(
            flex: 5,
            child: Container(
              color: const Color(0xFF12131D),
              child: ListView(
                padding: const EdgeInsets.all(24),
                children: [
                  _buildControls(theme, animeList, currentAnime),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildControls(ThemeData theme, List<AnimeModel> animeList, AnimeModel? currentAnime) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 1. Format & Aspect Ratio
        _buildSectionHeader('Format & Aspect Ratio', Symbols.aspect_ratio),
        const SizedBox(height: 10),
        SegmentedButton<String>(
          showSelectedIcon: false,
          style: SegmentedButton.styleFrom(
            backgroundColor: const Color(0xFF1A1C2B),
            selectedBackgroundColor: const Color(0xFF6366F1),
            selectedForegroundColor: Colors.white,
            foregroundColor: Colors.white70,
          ),
          segments: const [
            ButtonSegment(
              value: '16:9',
              icon: Icon(Symbols.tv, size: 16),
              label: Text('16:9 YT / X'),
            ),
            ButtonSegment(
              value: '1:1',
              icon: Icon(Symbols.crop_square, size: 16),
              label: Text('1:1 Square'),
            ),
            ButtonSegment(
              value: '9:16',
              icon: Icon(Symbols.smartphone, size: 16),
              label: Text('9:16 Reel'),
            ),
          ],
          selected: {_aspectRatioMode},
          onSelectionChanged: (val) => setState(() => _aspectRatioMode = val.first),
        ),
        const SizedBox(height: 20),

        // 2. Card Visual Theme
        _buildSectionHeader('Card Visual Aesthetic', Symbols.palette),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: StudioCardTheme.values.map((t) {
            final isSel = _selectedTheme == t;
            return ChoiceChip(
              avatar: Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: t.primaryGradient),
                  shape: BoxShape.circle,
                ),
              ),
              label: Text(t.label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
              selected: isSel,
              selectedColor: const Color(0xFF282B40),
              backgroundColor: const Color(0xFF161724),
              onSelected: (_) => setState(() => _selectedTheme = t),
            );
          }).toList(),
        ),
        const SizedBox(height: 20),

        // 3. Anime Selection
        _buildSectionHeader('Anime Selection', Symbols.movie),
        const SizedBox(height: 10),
        Container(
          decoration: BoxDecoration(
            color: const Color(0xFF1A1C2B),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFF2A2D40)),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<int>(
              value: currentAnime?.id,
              isExpanded: true,
              dropdownColor: const Color(0xFF1A1C2B),
              icon: const Icon(Symbols.arrow_drop_down, color: Colors.white70),
              items: animeList.map((a) {
                return DropdownMenuItem<int>(
                  value: a.id,
                  child: Text(
                    a.displayTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w500),
                  ),
                );
              }).toList(),
              onChanged: (id) {
                final matched = animeList.firstWhere((item) => item.id == id);
                setState(() => _selectedAnime = matched);
              },
            ),
          ),
        ),
        const SizedBox(height: 20),

        // 4. Punchy Headline & Presets
        _buildSectionHeader('Punchy Social Headline', Symbols.edit),
        const SizedBox(height: 8),
        TextField(
          controller: _headlineController,
          style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600),
          decoration: InputDecoration(
            filled: true,
            fillColor: const Color(0xFF1A1C2B),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Color(0xFF2A2D40)),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Color(0xFF2A2D40)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Color(0xFF6366F1), width: 1.5),
            ),
            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          ),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 8),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: _headlinePresets.map((preset) {
              return Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ActionChip(
                  label: Text(preset, style: const TextStyle(fontSize: 11)),
                  backgroundColor: const Color(0xFF161724),
                  onPressed: () {
                    _headlineController.text = preset;
                    setState(() {});
                  },
                ),
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 20),

        // 5. Badge Stamp
        _buildSectionHeader('Badge Stamp', Symbols.verified),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: _badgePresets.map((b) {
            final isSel = _badgeStyle == b;
            return ChoiceChip(
              label: Text(b, style: const TextStyle(fontSize: 12)),
              selected: isSel,
              selectedColor: const Color(0xFF282B40),
              backgroundColor: const Color(0xFF161724),
              onSelected: (_) => setState(() => _badgeStyle = b),
            );
          }).toList(),
        ),
        const SizedBox(height: 20),

        // 6. Creator Watermark & Extras
        _buildSectionHeader('Watermark & Details', Symbols.branding_watermark),
        const SizedBox(height: 8),
        TextField(
          controller: _creatorHandleController,
          style: const TextStyle(color: Colors.white, fontSize: 13),
          decoration: InputDecoration(
            filled: true,
            fillColor: const Color(0xFF1A1C2B),
            prefixIcon: const Icon(Symbols.alternate_email, size: 18, color: Colors.white54),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Color(0xFF2A2D40)),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Color(0xFF2A2D40)),
            ),
            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          ),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            const Text('Show Community Star Rating', style: TextStyle(color: Colors.white70, fontSize: 13)),
            const Spacer(),
            Switch.adaptive(
              value: _showRating,
              onChanged: (val) => setState(() => _showRating = val),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildSectionHeader(String title, IconData icon) {
    return Row(
      children: [
        Icon(icon, size: 16, color: const Color(0xFF818CF8)),
        const SizedBox(width: 8),
        Text(
          title,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 13,
            fontWeight: FontWeight.bold,
            letterSpacing: 0.3,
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
    final scoreStr = anime.avgScore != null ? '${(anime.avgScore!).toStringAsFixed(1)} / 10' : '8.8 / 10';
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
        border: Border.all(
          color: _selectedTheme.borderColor.withValues(alpha: 0.35),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: _selectedTheme.borderColor.withValues(alpha: 0.2),
            blurRadius: 28,
            spreadRadius: 1,
            offset: const Offset(0, 8),
          ),
          const BoxShadow(
            color: Colors.black87,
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
                    Container(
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
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.8,
                        ),
                      ),
                    ),

                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (_showRating)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            margin: const EdgeInsets.only(right: 8),
                            decoration: BoxDecoration(
                              color: Colors.black54,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: Colors.amber.withValues(alpha: 0.5)),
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
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: Colors.black45,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: Colors.white24),
                          ),
                          child: Text(
                            _creatorHandleController.text,
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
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
                        border: Border.all(color: Colors.white30, width: 1.5),
                        boxShadow: const [
                          BoxShadow(
                            color: Colors.black87,
                            blurRadius: 12,
                            offset: Offset(0, 6),
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(9),
                        child: SizedBox(
                          width: _aspectRatioMode == '9:16' ? 70 : 62,
                          height: _aspectRatioMode == '9:16' ? 98 : 88,
                          child: CachedNetworkImage(
                            imageUrl: posterUrl,
                            fit: BoxFit.cover,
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
