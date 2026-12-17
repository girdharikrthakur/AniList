import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_spacing.dart';
import 'package:anitrack/core/theme/app_colors.dart';
import 'package:anitrack/core/theme/app_transitions.dart';
import 'package:anitrack/features/goblin_conspiracy/models/goblin_conspiracy_models.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/glass_container.dart';
import 'package:anitrack/shared/widgets/goblin_icons.dart';

/// Kid-friendly "Goblin Clues: Who Did It?" interactive 3-column story-chain puzzle
/// (WHO -> TRICK -> HIDING SPOT) with isolated 1s timer updates and zero rebuild storms.
class RedYarnBoard extends StatefulWidget {
  final GoblinConspiracyCaseModel caseModel;
  final bool hasNextCase;
  final VoidCallback? onNextCase;
  final Future<({bool ok, bool isNewBest, int bestScore, String? error})> Function({
    required int score,
    required int elapsedSeconds,
    required int maxCombo,
  })? onSolved;

  const RedYarnBoard({
    super.key,
    required this.caseModel,
    this.hasNextCase = false,
    this.onNextCase,
    this.onSolved,
  });

  @override
  State<RedYarnBoard> createState() => _RedYarnBoardState();
}

class _RedYarnBoardState extends State<RedYarnBoard> {
  final GlobalKey _boardKey = GlobalKey();
  final Map<String, GlobalKey> _pinKeys = {};
  final ValueNotifier<int> _elapsedNotifier = ValueNotifier<int>(0);

  final Set<String> _connectedKeys = {};
  final Map<String, Offset> _pinCenters = {};

  String? _selectedNodeId;
  GoblinPuzzleLinkModel? _hintLink;
  int _score = 0;
  int _combo = 0;
  int _maxCombo = 0;
  int _mistakes = 0;
  int _hintsUsed = 0;
  bool _zenMode = false;
  bool _solved = false;
  bool _savingScore = false;
  bool? _isNewBest;
  String? _feedbackBanner;
  bool _feedbackIsError = false;
  Timer? _clockTimer;
  Timer? _statusTimer;

  late Set<String> _validLinkKeys;
  late Map<String, GoblinPuzzleNodeModel> _nodeById;

  @override
  void initState() {
    super.initState();
    _initCase();
  }

  @override
  void didUpdateWidget(covariant RedYarnBoard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.caseModel.id != widget.caseModel.id) {
      _initCase();
    }
  }

  void _initCase() {
    _clockTimer?.cancel();
    _statusTimer?.cancel();
    _pinKeys.clear();
    _nodeById = {};
    for (final node in widget.caseModel.nodes) {
      _pinKeys[node.id] = GlobalKey();
      _nodeById[node.id] = node;
    }
    _validLinkKeys = widget.caseModel.links.map((l) => l.canonicalKey).toSet();
    _connectedKeys.clear();
    _pinCenters.clear();
    _selectedNodeId = null;
    _hintLink = null;
    _score = 0;
    _combo = 0;
    _maxCombo = 0;
    _mistakes = 0;
    _hintsUsed = 0;
    _elapsedNotifier.value = 0;
    _zenMode = widget.caseModel.timeLimitSeconds <= 0;
    _solved = false;
    _savingScore = false;
    _isNewBest = null;
    _feedbackBanner = null;
    _feedbackIsError = false;
    _startClock();
    _schedulePinMeasure();
  }

  void _startClock() {
    _clockTimer?.cancel();
    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || _solved) return;
      // Only update the HUD clock pill notifier — zero whole-board rebuilds.
      _elapsedNotifier.value = _elapsedNotifier.value + 1;
    });
  }

  void _schedulePinMeasure() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final boardBox = _boardKey.currentContext?.findRenderObject() as RenderBox?;
      if (boardBox == null || !boardBox.hasSize) return;
      final next = <String, Offset>{};
      for (final entry in _pinKeys.entries) {
        final box = entry.value.currentContext?.findRenderObject() as RenderBox?;
        if (box != null && box.hasSize) {
          final centerGlobal = box.localToGlobal(box.size.center(Offset.zero));
          next[entry.key] = boardBox.globalToLocal(centerGlobal);
        }
      }
      if (next.isEmpty) return;

      var changed = next.length != _pinCenters.length;
      if (!changed) {
        for (final e in next.entries) {
          final prev = _pinCenters[e.key];
          if (prev == null || (prev - e.value).distance > 0.5) {
            changed = true;
            break;
          }
        }
      }
      if (changed) {
        setState(() {
          _pinCenters
            ..clear()
            ..addAll(next);
        });
      }
    });
  }

  void _setFlashStatus(String msg, {bool isError = false}) {
    _statusTimer?.cancel();
    setState(() {
      _feedbackBanner = msg;
      _feedbackIsError = isError;
    });
    _statusTimer = Timer(const Duration(seconds: 4), () {
      if (!mounted || _solved) return;
      setState(() {
        _feedbackBanner = null;
        _feedbackIsError = false;
      });
    });
  }

  int get _multiplier => _combo >= 3 ? 3 : (_combo == 2 ? 2 : 1);

  String _guidedPromptText() {
    if (_solved) {
      return 'MYSTERY SOLVED! Read what the goblins confessed below!';
    }
    if (_feedbackBanner != null) {
      return _feedbackBanner!;
    }
    final picked = _selectedNodeId != null ? _nodeById[_selectedNodeId] : null;
    if (picked == null) {
      return 'How to Play: Tap a Goblin in Column 1, then tap their matching Trick in Column 2!';
    }
    return switch (picked.column) {
      0 => 'Picked "${picked.label}" — now tap the matching TRICK in Column 2!',
      1 => 'Picked "${picked.label}" — now tap WHO did it (Col 1) or WHERE it went (Col 3)!',
      _ => 'Picked "${picked.label}" — now tap the TRICK in Column 2 that caused it!',
    };
  }

  Set<int> _targetGuideColumns() {
    final picked = _selectedNodeId != null ? _nodeById[_selectedNodeId] : null;
    if (picked == null) return const {};
    return switch (picked.column) {
      0 => const {1},
      1 => const {0, 2},
      _ => const {1},
    };
  }

  void _handleNodeTap(GoblinPuzzleNodeModel node) {
    if (_solved) return;
    if (_selectedNodeId == null) {
      HapticFeedback.selectionClick();
      setState(() => _selectedNodeId = node.id);
      return;
    }
    if (_selectedNodeId == node.id) {
      setState(() => _selectedNodeId = null);
      return;
    }

    final attemptKey = GoblinPuzzleLinkModel(
      fromId: _selectedNodeId!,
      toId: node.id,
    ).canonicalKey;

    if (_connectedKeys.contains(attemptKey)) {
      setState(() => _selectedNodeId = node.id);
      _setFlashStatus('You already connected those two clues! Try another pair.');
      return;
    }

    if (_validLinkKeys.contains(attemptKey)) {
      HapticFeedback.mediumImpact();
      final nextCombo = _combo + 1;
      final mult = nextCombo >= 3 ? 3 : (nextCombo == 2 ? 2 : 1);
      final gain = 120 * mult;
      setState(() {
        _connectedKeys.add(attemptKey);
        _selectedNodeId = null;
        _hintLink = null;
        _combo = nextCombo;
        if (nextCombo > _maxCombo) _maxCombo = nextCombo;
        _score += gain;
      });
      _schedulePinMeasure();

      if (_connectedKeys.length >= _validLinkKeys.length) {
        _completeCase();
      } else if (nextCombo >= 3) {
        _setFlashStatus('SUPER STREAK x3! +$gain pts — keep linking!');
      } else if (nextCombo == 2) {
        _setFlashStatus('NICE MATCH x2! +$gain pts!');
      } else {
        _setFlashStatus('CLUE CONNECTED! +$gain pts!');
      }
      return;
    }

    HapticFeedback.lightImpact();
    final hints = widget.caseModel.distractorHints;
    final quip = hints.isNotEmpty
        ? hints[_mistakes % hints.length]
        : 'Not quite! Check the clue details or tap Hint.';
    setState(() {
      _selectedNodeId = null;
      _combo = 0;
      _mistakes++;
      _score = (_score - 25).clamp(0, 100000);
    });
    _setFlashStatus('Oops! $quip', isError: true);
  }

  void _revealHint() {
    if (_solved) return;
    final remaining = widget.caseModel.links
        .where((l) => !_connectedKeys.contains(l.canonicalKey))
        .toList();
    if (remaining.isEmpty) return;
    setState(() {
      _hintLink = remaining.first;
      _hintsUsed++;
      _score = (_score - 40).clamp(0, 100000);
    });
    _schedulePinMeasure();
    _setFlashStatus('Golden clue rope lit up between two matching cards!');
  }

  Future<void> _completeCase() async {
    _clockTimer?.cancel();
    final elapsed = _elapsedNotifier.value;
    final limit = widget.caseModel.timeLimitSeconds;
    final speedBonus = (!_zenMode && limit > 0)
        ? ((limit - elapsed).clamp(0, limit) * 6)
        : 100;
    final finalScore = (_score + speedBonus + 200).clamp(0, 100000);
    setState(() {
      _score = finalScore;
      _solved = true;
      _savingScore = widget.onSolved != null;
      _feedbackBanner = 'MYSTERY SOLVED!';
      _feedbackIsError = false;
    });
    if (widget.onSolved != null) {
      final res = await widget.onSolved!(
        score: finalScore,
        elapsedSeconds: elapsed,
        maxCombo: _maxCombo,
      );
      if (!mounted) return;
      setState(() {
        _savingScore = false;
        _isNewBest = res.ok ? res.isNewBest : null;
      });
    }
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    _statusTimer?.cancel();
    _elapsedNotifier.dispose();
    super.dispose();
  }

  static String _formatClock(int sec) {
    final m = (sec ~/ 60).toString().padLeft(2, '0');
    final s = (sec % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  static String _difficultyLabel(String raw) => switch (raw.toLowerCase()) {
        'recruit' => 'EASY',
        'agent' => 'CLEVER',
        'mastermind' => 'TRICKY',
        _ => raw.toUpperCase(),
      };

  static String _friendlyTag(String tag, int col) {
    final upper = tag.trim().toUpperCase();
    if (upper.isEmpty || upper == 'OPERATIVE') return 'WHO';
    if (upper == 'EVIDENCE') return 'TRICK';
    if (upper == 'TARGET') return 'SPOT';
    return upper;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final crimson = AppColors.adaptAccent(context, const Color(0xFFEF4444));
    final emerald = AppColors.adaptAccent(context, const Color(0xFF10B981));
    final amber = AppColors.adaptAccent(context, const Color(0xFFF59E0B));
    final feverActive = _combo >= 3 && !_solved;

    final col0 = widget.caseModel.nodes.where((n) => n.column == 0).toList();
    final col1 = widget.caseModel.nodes.where((n) => n.column == 1).toList();
    final col2 = widget.caseModel.nodes.where((n) => n.column == 2).toList();
    final limit = widget.caseModel.timeLimitSeconds;
    final guideCols = _targetGuideColumns();
    final totalLinks = _validLinkKeys.length;
    final doneLinks = _connectedKeys.length;

    return GlassContainer(
      enableBlur: false,
      padding: const EdgeInsets.all(AppSpacing.md),
      customBorder: Border.all(
        color: _solved
            ? emerald.withValues(alpha: 0.65)
            : (feverActive
                ? crimson.withValues(alpha: 0.72)
                : cs.outlineVariant.withValues(alpha: 0.3)),
        width: (feverActive || _solved) ? 1.5 : 1.0,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Top Mystery HUD (timer isolated cleanly via ValueListenableBuilder)
          LayoutBuilder(
            builder: (context, hudConstraints) {
              final wideHud = hudConstraints.maxWidth >= 600;
              final titleBlock = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        widget.caseModel.caseNumber,
                        style: TextStyle(
                          color: amber,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.7,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: cs.surfaceContainerHighest.withValues(alpha: 0.7),
                          borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                        ),
                        child: Text(
                          _difficultyLabel(widget.caseModel.difficulty),
                          style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: emerald.withValues(alpha: 0.14),
                          borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                        ),
                        child: Text(
                          '$doneLinks/$totalLinks CLUES',
                          style: TextStyle(
                            color: emerald,
                            fontSize: 9.5,
                            fontWeight: FontWeight.w800,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    widget.caseModel.title,
                    style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ],
              );

              final metricsCluster = Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _HudPill(label: 'SCORE', value: '$_score', color: emerald),
                  _HudPill(label: 'STREAK', value: 'x$_multiplier', color: feverActive ? crimson : amber),
                  ValueListenableBuilder<int>(
                    valueListenable: _elapsedNotifier,
                    builder: (context, elapsed, _) {
                      final shown = (!_zenMode && limit > 0)
                          ? (limit - elapsed).clamp(0, limit)
                          : elapsed;
                      return _HudPill(
                        label: _zenMode ? 'CHILL' : 'TIMER',
                        value: _formatClock(shown),
                        color: (!_zenMode && limit > 0 && shown <= 15) ? crimson : cs.primary,
                      );
                    },
                  ),
                ],
              );

              if (wideHud) {
                return Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(child: titleBlock),
                    const SizedBox(width: AppSpacing.md),
                    metricsCluster,
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  titleBlock,
                  const SizedBox(height: AppSpacing.sm),
                  metricsCluster,
                ],
              );
            },
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            widget.caseModel.briefing,
            style: theme.textTheme.bodySmall?.copyWith(
              color: cs.onSurfaceVariant,
              height: 1.4,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),

          // Controls + Guided Step Prompt Banner
          LayoutBuilder(
            builder: (context, ctrlConstraints) {
              final controls = Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  AniFilterChip(
                    label: _zenMode ? 'Chill Mode' : 'Timed Mode',
                    icon: Symbols.timer,
                    isSelected: _zenMode,
                    height: 28,
                    onTap: () => setState(() => _zenMode = !_zenMode),
                  ),
                  AniFilterChip(
                    label: 'Show Hint ($_hintsUsed)',
                    icon: Symbols.lightbulb,
                    height: 28,
                    onTap: _revealHint,
                  ),
                  AniFilterChip(
                    label: 'Restart',
                    icon: Symbols.refresh,
                    height: 28,
                    onTap: _initCase,
                  ),
                ],
              );

              final promptTone = _solved
                  ? emerald
                  : (_feedbackIsError ? crimson : cs.primary);
              final statusPill = AnimatedContainer(
                duration: AppMotion.selectionDuration,
                curve: AppMotion.enterCurve,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: promptTone.withValues(alpha: 0.13),
                  borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                  border: Border.all(color: promptTone.withValues(alpha: 0.32)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _solved
                          ? Symbols.verified
                          : (_feedbackIsError ? Symbols.help : Symbols.tips_and_updates),
                      size: 14,
                      color: promptTone,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        _guidedPromptText(),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: promptTone,
                        ),
                      ),
                    ),
                  ],
                ),
              );

              if (ctrlConstraints.maxWidth >= 700) {
                return Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    controls,
                    const SizedBox(width: AppSpacing.md),
                    Flexible(child: statusPill),
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  controls,
                  const SizedBox(height: AppSpacing.xs),
                  statusPill,
                ],
              );
            },
          ),
          const SizedBox(height: AppSpacing.md),

          // Story Chain Clue Board (3 Kid-Friendly Columns: WHO -> TRICK -> SPOT)
          LayoutBuilder(
            builder: (context, constraints) {
              final needsScroll = constraints.maxWidth < 560;
              final boardWidth = needsScroll ? 580.0 : constraints.maxWidth;
              final corkboard = SizedBox(
                width: boardWidth,
                child: Container(
                  key: _boardKey,
                  padding: const EdgeInsets.all(AppSpacing.md),
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF14171F)
                        : const Color(0xFFF3EFE6),
                    borderRadius: AniSurfaceStyle.panelBorderRadiusOf(context),
                    border: Border.all(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.08)
                          : Colors.black.withValues(alpha: 0.10),
                    ),
                  ),
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: CustomPaint(
                          painter: _CorkboardYarnPainter(
                            isDark: isDark,
                            connectedLinks: widget.caseModel.links
                                .where((l) => _connectedKeys.contains(l.canonicalKey))
                                .toList(growable: false),
                            hintLink: _hintLink,
                            pinCenters: _pinCenters,
                            yarnColor: feverActive
                                ? const Color(0xFFFF3B5C)
                                : const Color(0xFFDC2626),
                            hintColor: amber,
                            feverActive: feverActive,
                          ),
                        ),
                      ),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: _ColumnStack(
                              stepLabel: '1. WHO?',
                              subHint: 'Goblin',
                              iconKey: 'goblin',
                              accent: crimson,
                              highlightColumn: guideCols.contains(0),
                              nodes: col0,
                              selectedNodeId: _selectedNodeId,
                              connectedNodeIds: _connectedNodeIds(),
                              hintLink: _hintLink,
                              pinKeys: _pinKeys,
                              tagResolver: (n) => _friendlyTag(n.tag, 0),
                              onTapNode: _handleNodeTap,
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.only(top: 6, left: 4, right: 4),
                            child: Icon(
                              Symbols.arrow_forward,
                              size: 16,
                              color: cs.onSurfaceVariant.withValues(alpha: 0.55),
                            ),
                          ),
                          Expanded(
                            child: _ColumnStack(
                              stepLabel: '2. TRICK?',
                              subHint: 'What they did',
                              iconKey: 'potion_flask',
                              accent: amber,
                              highlightColumn: guideCols.contains(1),
                              nodes: col1,
                              selectedNodeId: _selectedNodeId,
                              connectedNodeIds: _connectedNodeIds(),
                              hintLink: _hintLink,
                              pinKeys: _pinKeys,
                              tagResolver: (n) => _friendlyTag(n.tag, 1),
                              onTapNode: _handleNodeTap,
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.only(top: 6, left: 4, right: 4),
                            child: Icon(
                              Symbols.arrow_forward,
                              size: 16,
                              color: cs.onSurfaceVariant.withValues(alpha: 0.55),
                            ),
                          ),
                          Expanded(
                            child: _ColumnStack(
                              stepLabel: '3. SPOT?',
                              subHint: 'Where it landed',
                              iconKey: 'treasure_chest',
                              accent: emerald,
                              highlightColumn: guideCols.contains(2),
                              nodes: col2,
                              selectedNodeId: _selectedNodeId,
                              connectedNodeIds: _connectedNodeIds(),
                              hintLink: _hintLink,
                              pinKeys: _pinKeys,
                              tagResolver: (n) => _friendlyTag(n.tag, 2),
                              onTapNode: _handleNodeTap,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );

              if (!needsScroll) {
                return corkboard;
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    physics: const BouncingScrollPhysics(),
                    child: corkboard,
                  ),
                  const SizedBox(height: 6),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Symbols.swipe,
                        size: 13,
                        color: cs.onSurfaceVariant.withValues(alpha: 0.7),
                      ),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          'Swipe left/right for all 3 columns',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontSize: 10.5,
                            color: cs.onSurfaceVariant.withValues(alpha: 0.75),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              );
            },
          ),

          AnimatedSwitcher(
            duration: AppMotion.tabDuration,
            switchInCurve: AppMotion.enterCurve,
            child: _solved
                ? Padding(
                    key: const ValueKey('solved-card'),
                    padding: const EdgeInsets.only(top: AppSpacing.md),
                    child: Container(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      decoration: BoxDecoration(
                        color: emerald.withValues(alpha: 0.12),
                        borderRadius: AniSurfaceStyle.panelBorderRadiusOf(context),
                        border: Border.all(color: emerald.withValues(alpha: 0.45)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(Symbols.verified, color: emerald, size: 20),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'MYSTERY SOLVED!',
                                  style: TextStyle(
                                    color: emerald,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: 1.0,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                              if (_savingScore)
                                const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              else if (_isNewBest == true)
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: emerald,
                                    borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                                  ),
                                  child: const Text(
                                    'NEW BEST',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            widget.caseModel.confessionEpilogue,
                            style: theme.textTheme.bodyMedium?.copyWith(height: 1.45),
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          SizedBox(
                            width: double.infinity,
                            child: Wrap(
                              alignment: WrapAlignment.spaceBetween,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: AppSpacing.sm,
                              runSpacing: AppSpacing.sm,
                              children: [
                                Wrap(
                                  spacing: AppSpacing.sm,
                                  runSpacing: 4,
                                  children: [
                                    Text(
                                      'Score: $_score',
                                      style: theme.textTheme.labelSmall?.copyWith(
                                        fontWeight: FontWeight.w700,
                                        fontFeatures: const [FontFeature.tabularFigures()],
                                      ),
                                    ),
                                    Text(
                                      'Time: ${_formatClock(_elapsedNotifier.value)}',
                                      style: theme.textTheme.labelSmall?.copyWith(
                                        fontFeatures: const [FontFeature.tabularFigures()],
                                      ),
                                    ),
                                    Text(
                                      'Best Streak: x$_maxCombo',
                                      style: theme.textTheme.labelSmall,
                                    ),
                                    Text(
                                      'Mistakes: $_mistakes',
                                      style: theme.textTheme.labelSmall,
                                    ),
                                  ],
                                ),
                                if (widget.hasNextCase && widget.onNextCase != null)
                                  AniButton.primary(
                                    size: AniButtonSize.small,
                                    icon: Symbols.arrow_forward,
                                    label: 'Next Mystery',
                                    onPressed: widget.onNextCase!,
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : const SizedBox.shrink(key: ValueKey('unsolved-card')),
          ),
        ],
      ),
    );
  }

  Set<String> _connectedNodeIds() {
    final ids = <String>{};
    for (final link in widget.caseModel.links) {
      if (_connectedKeys.contains(link.canonicalKey)) {
        ids.add(link.fromId);
        ids.add(link.toId);
      }
    }
    return ids;
  }
}

class _ColumnStack extends StatelessWidget {
  final String stepLabel;
  final String subHint;
  final String iconKey;
  final Color accent;
  final bool highlightColumn;
  final List<GoblinPuzzleNodeModel> nodes;
  final String? selectedNodeId;
  final Set<String> connectedNodeIds;
  final GoblinPuzzleLinkModel? hintLink;
  final Map<String, GlobalKey> pinKeys;
  final String Function(GoblinPuzzleNodeModel) tagResolver;
  final ValueChanged<GoblinPuzzleNodeModel> onTapNode;

  const _ColumnStack({
    required this.stepLabel,
    required this.subHint,
    required this.iconKey,
    required this.accent,
    required this.highlightColumn,
    required this.nodes,
    required this.selectedNodeId,
    required this.connectedNodeIds,
    required this.hintLink,
    required this.pinKeys,
    required this.tagResolver,
    required this.onTapNode,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          margin: const EdgeInsets.only(bottom: 10),
          decoration: BoxDecoration(
            color: accent.withValues(alpha: highlightColumn ? 0.16 : 0.08),
            borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
            border: Border.all(
              color: accent.withValues(alpha: highlightColumn ? 0.65 : 0.25),
              width: highlightColumn ? 1.4 : 1.0,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              GoblinTabIcon(iconKey: iconKey, size: 14, color: accent),
              const SizedBox(width: 6),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      stepLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.7,
                        color: accent,
                      ),
                    ),
                    Text(
                      subHint,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 9.5,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        for (final node in nodes) ...[
          Builder(
            builder: (ctx) {
              final selected = selectedNodeId == node.id;
              final connected = connectedNodeIds.contains(node.id);
              final isHinted = hintLink != null &&
                  (hintLink!.fromId == node.id || hintLink!.toId == node.id);

              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: InkWell(
                  borderRadius: AniSurfaceStyle.panelBorderRadiusOf(ctx),
                  onTap: () => onTapNode(node),
                  child: AnimatedContainer(
                    duration: AppMotion.selectionDuration,
                    curve: AppMotion.enterCurve,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: selected
                          ? accent.withValues(alpha: isDark ? 0.24 : 0.14)
                          : (isDark
                              ? const Color(0xFF1D2230)
                              : Colors.white),
                      borderRadius: AniSurfaceStyle.panelBorderRadiusOf(ctx),
                      border: Border.all(
                        color: selected
                            ? accent
                            : (isHinted
                                ? const Color(0xFFF59E0B)
                                : (highlightColumn
                                    ? accent.withValues(alpha: 0.55)
                                    : (connected
                                        ? const Color(0xFFEF4444).withValues(alpha: 0.6)
                                        : cs.outlineVariant.withValues(alpha: 0.3)))),
                        width: (selected || isHinted || highlightColumn) ? 1.6 : 1.0,
                      ),
                      boxShadow: [
                        if (selected)
                          BoxShadow(
                            color: accent.withValues(alpha: 0.22),
                            blurRadius: 12,
                            offset: const Offset(0, 3),
                          ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              key: pinKeys[node.id],
                              width: 10,
                              height: 10,
                              decoration: BoxDecoration(
                                color: connected
                                    ? const Color(0xFFEF4444)
                                    : (selected ? accent : cs.outlineVariant),
                                shape: BoxShape.circle,
                                border: Border.all(color: Colors.white, width: 1.5),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                tagResolver(node),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 9,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.5,
                                  color: accent,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 5),
                        Text(
                          node.label,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                            height: 1.2,
                          ),
                        ),
                        if (node.sublabel.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            node.sublabel,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 10.5,
                              color: cs.onSurfaceVariant,
                              height: 1.25,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ],
    );
  }
}

class _CorkboardYarnPainter extends CustomPainter {
  final bool isDark;
  final List<GoblinPuzzleLinkModel> connectedLinks;
  final GoblinPuzzleLinkModel? hintLink;
  final Map<String, Offset> pinCenters;
  final Color yarnColor;
  final Color hintColor;
  final bool feverActive;

  const _CorkboardYarnPainter({
    required this.isDark,
    required this.connectedLinks,
    required this.hintLink,
    required this.pinCenters,
    required this.yarnColor,
    required this.hintColor,
    required this.feverActive,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final dotPaint = Paint()
      ..color = isDark
          ? Colors.white.withValues(alpha: 0.045)
          : Colors.black.withValues(alpha: 0.06);
    const step = 20.0;
    for (double x = 10; x < size.width; x += step) {
      for (double y = 10; y < size.height; y += step) {
        canvas.drawCircle(Offset(x, y), 1.1, dotPaint);
      }
    }

    if (hintLink != null) {
      final a = pinCenters[hintLink!.fromId];
      final b = pinCenters[hintLink!.toId];
      if (a != null && b != null) {
        final mid = Offset((a.dx + b.dx) / 2, (a.dy + b.dy) / 2 + 18);
        final path = Path()
          ..moveTo(a.dx, a.dy)
          ..quadraticBezierTo(mid.dx, mid.dy, b.dx, b.dy);
        canvas.drawPath(
          path,
          Paint()
            ..color = hintColor.withValues(alpha: 0.65)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3.0,
        );
      }
    }

    for (final link in connectedLinks) {
      final a = pinCenters[link.fromId];
      final b = pinCenters[link.toId];
      if (a == null || b == null) continue;
      final sag = ((a.dy - b.dy).abs() * 0.14 + 14.0).clamp(12.0, 42.0);
      final mid = Offset((a.dx + b.dx) / 2, (a.dy + b.dy) / 2 + sag);
      final path = Path()
        ..moveTo(a.dx, a.dy)
        ..quadraticBezierTo(mid.dx, mid.dy, b.dx, b.dy);

      if (feverActive) {
        canvas.drawPath(
          path,
          Paint()
            ..color = yarnColor.withValues(alpha: 0.30)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 7.0
            ..strokeCap = StrokeCap.round,
        );
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = Colors.black.withValues(alpha: 0.25)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.0,
      );
      canvas.drawPath(
        path,
        Paint()
          ..color = yarnColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.2
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _CorkboardYarnPainter oldDelegate) {
    if (oldDelegate.connectedLinks.length != connectedLinks.length ||
        oldDelegate.hintLink?.canonicalKey != hintLink?.canonicalKey ||
        oldDelegate.feverActive != feverActive ||
        oldDelegate.pinCenters.length != pinCenters.length ||
        oldDelegate.isDark != isDark) {
      return true;
    }
    for (var i = 0; i < connectedLinks.length; i++) {
      if (oldDelegate.connectedLinks[i].canonicalKey !=
          connectedLinks[i].canonicalKey) {
        return true;
      }
    }
    for (final entry in pinCenters.entries) {
      if (oldDelegate.pinCenters[entry.key] != entry.value) {
        return true;
      }
    }
    return false;
  }
}

class _HudPill extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _HudPill({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w700,
              color: color.withValues(alpha: 0.85),
            ),
          ),
          const SizedBox(width: 5),
          Text(
            value,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w900,
              color: color,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}
