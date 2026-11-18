import 'dart:async';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_breakpoints.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/features/discover/models/hero_slide_model.dart';
import 'package:anitrack/shared/models/anime_model.dart';
import 'package:anitrack/shared/widgets/loading_shimmer.dart';
import 'package:anitrack/shared/widgets/on_screen_visibility.dart';

class HeroSlideshow extends StatefulWidget {
  final List<HeroSlideModel> slides;

  const HeroSlideshow({super.key, required this.slides});

  @override
  State<HeroSlideshow> createState() => _HeroSlideshowState();
}

class _HeroSlideshowState extends State<HeroSlideshow> {
  late final PageController _pageController;
  int _currentIndex = 0;
  Timer? _timer;
  bool _isHovered = false;
  bool _isOnScreen = true;

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
    _startTimer();
  }

  @override
  void didUpdateWidget(covariant HeroSlideshow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.slides.length != widget.slides.length) {
      if (_currentIndex >= widget.slides.length && widget.slides.isNotEmpty) {
        _currentIndex = 0;
      }
      _startTimer();
    }
  }

  void _startTimer() {
    _timer?.cancel();
    if (widget.slides.length <= 1) return;
    _timer = Timer.periodic(const Duration(seconds: 6), (timer) {
      if (!_isHovered && _isOnScreen && mounted && _pageController.hasClients) {
        final next = (_currentIndex + 1) % widget.slides.length;
        _pageController.animateToPage(
          next,
          duration: const Duration(milliseconds: 700),
          curve: Curves.easeInOutCubic,
        );
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pageController.dispose();
    super.dispose();
  }

  IconData _getCategoryIcon(String category) {
    switch (category) {
      case 'TRENDING_NOW':
        return Symbols.trending_up;
      case 'ALL_TIME_HIGHEST':
        return Symbols.workspace_premium;
      case 'CLASSIC_POPULAR':
        return Symbols.trophy;
      case 'NEW_EPISODE':
        return Symbols.bolt;
      default:
        return Symbols.explore;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.slides.isEmpty) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDesktop = MediaQuery.sizeOf(context).width >= AppBreakpoints.tablet;
    final carouselHeight = isDesktop ? 340.0 : 250.0;

    return OnScreenVisibilityObserver(
      onVisibilityChanged: (visible) {
        if (_isOnScreen != visible) {
          _isOnScreen = visible;
        }
      },
      child: MouseRegion(
        onEnter: (_) => setState(() => _isHovered = true),
        onExit: (_) => setState(() => _isHovered = false),
        child: RepaintBoundary(
          child: Column(
        children: [
          SizedBox(
            height: carouselHeight,
            child: PageView.builder(
              controller: _pageController,
              itemCount: widget.slides.length,
              onPageChanged: (index) => setState(() => _currentIndex = index),
              itemBuilder: (context, index) {
                final slide = widget.slides[index];
                final imageUrl = slide.bannerImage ?? slide.coverImage;

                return GestureDetector(
                  onTap: () {
                    final anime = AnimeModel(
                      id: slide.id,
                      anilistId: slide.id,
                      titleRomaji: slide.title,
                      titleEnglish: slide.titleSecondary,
                      shortDescription: slide.shortDescription,
                      coverImageLarge: slide.coverImage,
                      bannerImage: slide.bannerImage,
                      format: slide.format,
                      episodes: slide.episodes,
                      genres: slide.genres,
                      avgScore: slide.avgScore,
                    );
                    context.push(AppRoutes.animeDetailRoute(slide.id), extra: anime);
                  },
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.35),
                          blurRadius: 16,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        // Background image
                        if (imageUrl != null)
                          CachedNetworkImage(
                            imageUrl: imageUrl,
                            fit: BoxFit.cover,
                            placeholder: (_, _) => const ShimmerBox(width: double.infinity, height: double.infinity),
                            errorWidget: (_, _, _) => Container(color: colorScheme.surfaceContainerHighest),
                          )
                        else
                          Container(color: colorScheme.surfaceContainerHighest),

                        // Dramatic cinematic gradient overlays
                        DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.black.withValues(alpha: 0.15),
                                Colors.black.withValues(alpha: 0.85),
                              ],
                              stops: const [0.3, 1.0],
                            ),
                          ),
                        ),
                        DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.centerLeft,
                              end: Alignment.centerRight,
                              colors: [
                                Colors.black.withValues(alpha: 0.9),
                                Colors.transparent,
                              ],
                              stops: const [0.0, 0.7],
                            ),
                          ),
                        ),

                        // Content Overlay
                        Padding(
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              // Badge Label
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: colorScheme.primary,
                                  borderRadius: BorderRadius.circular(8),
                                  boxShadow: [
                                    BoxShadow(
                                      color: colorScheme.primary.withValues(alpha: 0.4),
                                      blurRadius: 8,
                                    ),
                                  ],
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      _getCategoryIcon(slide.category),
                                      size: 13,
                                      color: Colors.white,
                                    ),
                                    const SizedBox(width: 5),
                                    Text(
                                      slide.badgeLabel,
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: 0.6,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 8),

                              // Title
                              Text(
                                slide.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.w900,
                                  color: Colors.white,
                                  letterSpacing: -0.5,
                                ),
                              ),

                              // Secondary Title or Format / Episodes / Score
                              Row(
                                children: [
                                  if (slide.avgScore != null) ...[
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFFBBF24).withValues(alpha: 0.18),
                                        borderRadius: BorderRadius.circular(6),
                                        border: Border.all(color: const Color(0xFFFBBF24), width: 1),
                                      ),
                                      child: Text(
                                        slide.avgScore!.toStringAsFixed(1),
                                        style: const TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.bold,
                                          color: Color(0xFFFBBF24),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                  ],
                                  if (slide.format != null) ...[
                                    Text(
                                      slide.format!,
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: Colors.white.withValues(alpha: 0.8),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                  ],
                                  if (slide.episodes != null)
                                    Text(
                                      '${slide.episodes} eps',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: Colors.white.withValues(alpha: 0.7),
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 6),

                              // Short Synopsis
                              if (slide.shortDescription != null)
                                Text(
                                  slide.shortDescription!,
                                  maxLines: isDesktop ? 2 : 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12,
                                    height: 1.3,
                                    color: Colors.white.withValues(alpha: 0.8),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 6),

          // Slide indicator dots
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(widget.slides.length, (index) {
              final isCurrent = index == _currentIndex;
              return AnimatedContainer(
                duration: const Duration(milliseconds: 350),
                curve: Curves.easeOutCubic,
                margin: const EdgeInsets.symmetric(horizontal: 4),
                width: isCurrent ? 28 : 7,
                height: 6,
                decoration: BoxDecoration(
                  color: isCurrent
                      ? colorScheme.primary
                      : colorScheme.outlineVariant.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(4),
                  boxShadow: isCurrent
                      ? [
                          BoxShadow(
                            color: colorScheme.primary.withValues(alpha: 0.5),
                            blurRadius: 8,
                            spreadRadius: 1,
                          ),
                        ]
                      : null,
                ),
              );
            }),
          ),
        ],
      ),
      ),
      ),
    );
  }
}
