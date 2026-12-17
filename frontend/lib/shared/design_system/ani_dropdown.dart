import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_spacing.dart';
import 'package:anitrack/core/theme/app_theme.dart';
import 'package:anitrack/core/utils/platform_guard.dart';
import 'package:anitrack/shared/widgets/glass_container.dart';
import 'ani_text_field.dart';

class AniDropdownItem<T> {
  final T value;
  final String label;
  final String? sublabel;
  final IconData? icon;
  final Color? color;
  final bool enabled;

  const AniDropdownItem({
    required this.value,
    required this.label,
    this.sublabel,
    this.icon,
    this.color,
    this.enabled = true,
  });
}

/// Optional controller allowing parent widgets (e.g. full ListTile rows) to open/close an [AniDropdown].
class AniDropdownController {
  VoidCallback? _open;
  VoidCallback? _close;
  VoidCallback? _toggle;

  void open() => _open?.call();
  void close() => _close?.call();
  void toggle() => _toggle?.call();

  void _attach({
    required VoidCallback open,
    required VoidCallback close,
    required VoidCallback toggle,
  }) {
    _open = open;
    _close = close;
    _toggle = toggle;
  }

  void _detach() {
    _open = null;
    _close = null;
    _toggle = null;
  }
}

class AniDropdown<T> extends StatefulWidget {
  final T? value;
  final List<AniDropdownItem<T>> items;
  final ValueChanged<T> onChanged;
  final String? label;
  final String? hint;
  final String? errorText;
  final IconData? prefixIcon;
  final double? width;
  final double? menuMinWidth;
  final double menuMaxHeight;
  final Alignment menuAlign;
  final double height;
  final bool isDense;
  final bool enabled;
  final bool? searchable;
  final bool showSelectedCheck;
  final String? menuHeader;
  final String Function(AniDropdownItem<T>? selected)? triggerLabelBuilder;
  final AniDropdownController? controller;

  const AniDropdown({
    super.key,
    required this.value,
    required this.items,
    required this.onChanged,
    this.label,
    this.hint,
    this.errorText,
    this.prefixIcon,
    this.width,
    this.menuMinWidth,
    this.menuMaxHeight = 310,
    this.menuAlign = Alignment.centerLeft,
    this.height = AppDimensions.controlMd,
    this.isDense = true,
    this.enabled = true,
    this.searchable,
    this.showSelectedCheck = true,
    this.menuHeader,
    this.triggerLabelBuilder,
    this.controller,
  });

  @override
  State<AniDropdown<T>> createState() => _AniDropdownState<T>();
}

class _AniDropdownState<T> extends State<AniDropdown<T>>
    with SingleTickerProviderStateMixin {
  final LayerLink _layerLink = LayerLink();
  final OverlayPortalController _portalController = OverlayPortalController();
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _triggerFocusNode = FocusNode();
  late final Object _tapRegionGroupId = Object();
  late final AnimationController _animController;
  late final Animation<double> _fadeAnim;
  late final Animation<double> _scaleAnim;

  bool _isOpen = false;
  bool _isHovered = false;
  bool _openUpward = false;
  double _menuWidth = 220;
  double _horizontalOffset = 0;
  double _computedMaxHeight = 280;
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 145),
      reverseDuration: const Duration(milliseconds: 110),
    );
    _fadeAnim = CurvedAnimation(
      parent: _animController,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    _scaleAnim = Tween<double>(begin: 0.96, end: 1.0).animate(
      CurvedAnimation(
        parent: _animController,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      ),
    );
    widget.controller?._attach(
      open: _openMenu,
      close: _closeMenu,
      toggle: _toggleMenu,
    );
  }

  @override
  void didUpdateWidget(covariant AniDropdown<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller?._detach();
      widget.controller?._attach(
        open: _openMenu,
        close: _closeMenu,
        toggle: _toggleMenu,
      );
    }
    if (!widget.enabled && _isOpen) {
      _closeMenu(immediate: true);
    }
  }

  @override
  void dispose() {
    widget.controller?._detach();
    _animController.dispose();
    _searchController.dispose();
    _triggerFocusNode.dispose();
    super.dispose();
  }

  bool get _isSearchable =>
      widget.searchable ?? widget.items.length >= 8;

  void _measureMenuGeometry() {
    final renderObj = context.findRenderObject();
    if (renderObj is! RenderBox || !renderObj.hasSize) return;

    final triggerOffset = renderObj.localToGlobal(Offset.zero);
    final triggerSize = renderObj.size;
    final media = MediaQuery.of(context);
    final screenSize = media.size;
    final safeTop = media.padding.top + 8;
    final safeBottom = media.padding.bottom + media.viewInsets.bottom + 8;
    final spaceBelow =
        math.max(0.0, screenSize.height - safeBottom - (triggerOffset.dy + triggerSize.height) - 6);
    final spaceAbove = math.max(0.0, triggerOffset.dy - safeTop - 6);

    final estimatedRowsHeight = widget.items.fold<double>(
      16.0,
      (sum, item) => sum + (item.sublabel != null ? 54.0 : 40.0),
    );
    final searchHeaderHeight = _isSearchable ? 52.0 : 0.0;
    final headerHeight = widget.menuHeader != null ? 32.0 : 0.0;
    final desiredHeight = math.min(
      widget.menuMaxHeight,
      estimatedRowsHeight + searchHeaderHeight + headerHeight,
    );

    final shouldFlipUp =
        spaceBelow < math.min(desiredHeight, 190.0) && spaceAbove > spaceBelow;
    final maxAllowedHeight = shouldFlipUp ? spaceAbove : spaceBelow;

    final requestedMin = widget.menuMinWidth ?? triggerSize.width;
    final resolvedWidth = math
        .max(triggerSize.width, requestedMin)
        .clamp(120.0, math.max(120.0, screenSize.width - 24.0))
        .toDouble();

    double targetLeft = widget.menuAlign.x > 0
        ? (triggerOffset.dx + triggerSize.width - resolvedWidth)
        : triggerOffset.dx;
    final maxLeft = math.max(12.0, screenSize.width - resolvedWidth - 12.0);
    targetLeft = targetLeft.clamp(12.0, maxLeft);

    _openUpward = shouldFlipUp;
    _menuWidth = resolvedWidth;
    _horizontalOffset = targetLeft - triggerOffset.dx;
    _computedMaxHeight = math.max(
      120.0,
      math.min(widget.menuMaxHeight, maxAllowedHeight),
    );
  }

  void _openMenu() {
    if (!widget.enabled || widget.items.isEmpty || _isOpen) return;
    _measureMenuGeometry();
    _searchQuery = '';
    _searchController.clear();
    setState(() => _isOpen = true);
    _portalController.show();
    _animController.forward(from: 0);
  }

  Future<void> _closeMenu({bool immediate = false}) async {
    if (!_isOpen) return;
    if (immediate) {
      if (_portalController.isShowing) {
        _portalController.hide();
      }
      if (mounted) {
        setState(() => _isOpen = false);
      }
      return;
    }
    await _animController.reverse();
    if (_portalController.isShowing) {
      _portalController.hide();
    }
    if (mounted) {
      setState(() => _isOpen = false);
    }
  }

  void _toggleMenu() {
    if (_isOpen) {
      _closeMenu();
    } else {
      _openMenu();
    }
  }

  void _selectItem(AniDropdownItem<T> item) {
    if (!item.enabled) return;
    _closeMenu();
    widget.onChanged(item.value);
  }

  List<AniDropdownItem<T>> get _filteredItems {
    if (_searchQuery.trim().isEmpty) return widget.items;
    final q = _searchQuery.trim().toLowerCase();
    return widget.items.where((item) {
      if (item.label.toLowerCase().contains(q)) return true;
      if (item.sublabel != null && item.sublabel!.toLowerCase().contains(q)) {
        return true;
      }
      return false;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final selectedItem =
        widget.items.where((e) => e.value == widget.value).firstOrNull;
    final hasError = widget.errorText != null && widget.errorText!.isNotEmpty;

    final bgColor = !widget.enabled
        ? (isDark
            ? Colors.white.withValues(alpha: 0.03)
            : Colors.black.withValues(alpha: 0.02))
        : isDark
            ? (_isHovered || _isOpen
                ? Colors.white.withValues(alpha: 0.11)
                : Colors.white.withValues(alpha: 0.06))
            : (_isHovered || _isOpen
                ? Colors.black.withValues(alpha: 0.055)
                : Colors.black.withValues(alpha: 0.03));

    final borderColor = hasError
        ? colorScheme.error
        : _isOpen
            ? colorScheme.primary.withValues(alpha: 0.85)
            : (_isHovered && widget.enabled
                ? colorScheme.primary.withValues(alpha: 0.45)
                : colorScheme.outlineVariant
                    .withValues(alpha: isDark ? 0.32 : 0.38));

    final trigger = TapRegion(
      groupId: _tapRegionGroupId,
      onTapOutside: (_) {
        if (_isOpen) _closeMenu();
      },
      child: CompositedTransformTarget(
        link: _layerLink,
        child: OverlayPortal(
          controller: _portalController,
          overlayChildBuilder: (overlayContext) =>
              _buildMenuOverlay(overlayContext),
          child: Focus(
            focusNode: _triggerFocusNode,
            onKeyEvent: (_, event) {
              if (event is KeyDownEvent &&
                  _isOpen &&
                  event.logicalKey == LogicalKeyboardKey.escape) {
                _closeMenu();
                return KeyEventResult.handled;
              }
              return KeyEventResult.ignored;
            },
            child: MouseRegion(
              cursor: widget.enabled
                  ? SystemMouseCursors.click
                  : SystemMouseCursors.basic,
              onEnter: (_) {
                if (widget.enabled && mounted) setState(() => _isHovered = true);
              },
              onExit: (_) {
                if (mounted) setState(() => _isHovered = false);
              },
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: widget.enabled ? _toggleMenu : null,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  width: widget.width,
                  height: widget.height == AppDimensions.controlMd
                      ? context.aniSpacing.controlHeightMd
                      : widget.height,
                  padding: EdgeInsets.symmetric(
                    horizontal: widget.isDense
                        ? context.aniSpacing.controlPadH - 2.0
                        : context.aniSpacing.controlPadH,
                  ),
                  decoration: BoxDecoration(
                    color: bgColor,
                    borderRadius: AniSurfaceStyle.inputBorderRadiusOf(context),
                    border: Border.all(
                      color: borderColor,
                      width: _isOpen || hasError ? 1.4 : 1.0,
                    ),
                    boxShadow: _isOpen
                        ? AppShadows.customGlow(
                            context,
                            color: colorScheme.primary,
                            alpha: 0.16,
                            blurRadius: 10,
                            offset: const Offset(0, 2),
                          )
                        : null,
                  ),
                  child: Row(
                    mainAxisSize:
                        widget.width != null ? MainAxisSize.max : MainAxisSize.min,
                    children: [
                      if (widget.prefixIcon != null) ...[
                        Icon(
                          widget.prefixIcon,
                          size: widget.isDense ? 15 : 17,
                          color: _isOpen
                              ? colorScheme.primary
                              : colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 7),
                      ],
                      if (selectedItem?.icon != null) ...[
                        Icon(
                          selectedItem!.icon,
                          size: widget.isDense ? 15 : 16,
                          color: selectedItem.color ?? colorScheme.primary,
                        ),
                        const SizedBox(width: 7),
                      ],
                      Flexible(
                        fit: widget.width != null ? FlexFit.tight : FlexFit.loose,
                        child: Text(
                          widget.triggerLabelBuilder != null
                              ? widget.triggerLabelBuilder!(selectedItem)
                              : (selectedItem?.label ?? widget.hint ?? 'Select...'),
                          style: TextStyle(
                            fontSize: widget.isDense ? 12.0 : 13.0,
                            fontWeight: selectedItem != null
                                ? FontWeight.w600
                                : FontWeight.normal,
                            color: !widget.enabled
                                ? colorScheme.onSurface.withValues(alpha: 0.45)
                                : selectedItem != null
                                    ? colorScheme.onSurface
                                    : colorScheme.onSurfaceVariant
                                        .withValues(alpha: 0.72),
                          ),
                          maxLines: 1,
                          softWrap: false,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 6),
                      AnimatedRotation(
                        turns: _isOpen ? 0.5 : 0.0,
                        duration: const Duration(milliseconds: 180),
                        curve: Curves.easeOutCubic,
                        child: Icon(
                          Symbols.keyboard_arrow_down,
                          size: 17,
                          color: _isOpen
                              ? colorScheme.primary
                              : colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    if (widget.label == null && !hasError) {
      return trigger;
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.label != null) ...[
          Padding(
            padding: EdgeInsets.only(left: 2, bottom: context.aniSpacing.xs + 1.0),
            child: Text(
              widget.label!,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: hasError
                    ? colorScheme.error
                    : (_isOpen
                        ? colorScheme.primary
                        : colorScheme.onSurfaceVariant),
              ),
            ),
          ),
        ],
        trigger,
        if (hasError)
          Padding(
            padding: const EdgeInsets.only(left: 4, top: 4),
            child: Text(
              widget.errorText!,
              style: TextStyle(
                fontSize: 11,
                color: colorScheme.error,
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildMenuOverlay(BuildContext overlayContext) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final filtered = _filteredItems;

    final menuCard = Material(
      type: MaterialType.transparency,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minWidth: _menuWidth,
          maxWidth: _menuWidth,
          maxHeight: _computedMaxHeight,
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: AniSurfaceStyle.menuBorderRadiusOf(context),
            boxShadow: AppShadows.elevation2(context),
          ),
          child: ClipRRect(
            borderRadius: AniSurfaceStyle.menuBorderRadiusOf(context),
            clipBehavior: PlatformGuard.resolvedBlurClipBehavior(
              hasBackdropBlur: AniSurfaceStyle.isGlassEnabled(context) &&
                  PlatformGuard.allowModalBackdropBlur,
            ),
            child: Builder(
              builder: (context) {
                final glassEnabled = AniSurfaceStyle.isGlassEnabled(context);
                final menuBody = Container(
                  decoration: BoxDecoration(
                    gradient: AppSurfaces.cardGradient(
                      context,
                      tier: GlassSurfaceTier.overlay,
                    ),
                    borderRadius: AniSurfaceStyle.menuBorderRadiusOf(context),
                    border: Border.all(
                      color: AppSurfaces.borderColor(
                        context,
                        tier: GlassSurfaceTier.overlay,
                      ),
                      width: 1,
                    ),
                  ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (widget.menuHeader != null)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
                        decoration: BoxDecoration(
                          border: Border(
                            bottom: BorderSide(
                              color: colorScheme.outlineVariant
                                  .withValues(alpha: 0.2),
                            ),
                          ),
                        ),
                        child: Text(
                          widget.menuHeader!,
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.5,
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    if (_isSearchable)
                      Container(
                        padding: const EdgeInsets.fromLTRB(8, 8, 8, 6),
                        decoration: BoxDecoration(
                          border: Border(
                            bottom: BorderSide(
                              color: colorScheme.outlineVariant
                                  .withValues(alpha: 0.2),
                            ),
                          ),
                        ),
                        child: AniInputScrollGuard(
                          child: TextField(
                            controller: _searchController,
                            scrollPhysics: aniInputScrollPhysics,
                            autofocus: false,
                            onChanged: (v) {
                              setState(() => _searchQuery = v);
                            },
                            style: const TextStyle(fontSize: 12),
                            decoration: () {
                              final noBorder = OutlineInputBorder(
                                borderRadius:
                                    AniSurfaceStyle.inputBorderRadiusOf(context),
                                borderSide: BorderSide.none,
                              );
                              return InputDecoration(
                                isDense: true,
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 7,
                                ),
                                hintText: 'Filter options...',
                                hintStyle: TextStyle(
                                  fontSize: 11.5,
                                  color: colorScheme.onSurfaceVariant
                                      .withValues(alpha: 0.65),
                                ),
                                prefixIcon: Icon(
                                  Symbols.search,
                                  size: 15,
                                  color: colorScheme.onSurfaceVariant,
                                ),
                                prefixIconConstraints: const BoxConstraints(
                                  minWidth: 32,
                                  minHeight: 28,
                                ),
                                suffixIcon: _searchQuery.isNotEmpty
                                    ? IconButton(
                                        tooltip: 'Clear search',
                                        icon:
                                            const Icon(Symbols.close, size: 14),
                                        padding: EdgeInsets.zero,
                                        constraints: const BoxConstraints(
                                          minWidth: 26,
                                          minHeight: 26,
                                        ),
                                        onPressed: () {
                                          _searchController.clear();
                                          setState(() => _searchQuery = '');
                                        },
                                      )
                                    : null,
                                filled: true,
                                fillColor: isDark
                                    ? Colors.white.withValues(alpha: 0.05)
                                    : Colors.black.withValues(alpha: 0.04),
                                border: noBorder,
                                enabledBorder: noBorder,
                                focusedBorder: noBorder,
                                disabledBorder: noBorder,
                                errorBorder: noBorder,
                                focusedErrorBorder: noBorder,
                              );
                            }(),
                          ),
                        ),
                      ),
                    Flexible(
                      child: filtered.isEmpty
                          ? Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 16,
                              ),
                              child: Text(
                                'No matching options',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: colorScheme.onSurfaceVariant,
                                ),
                              ),
                            )
                          : ListView.builder(
                              padding: const EdgeInsets.all(6),
                              shrinkWrap: true,
                              itemCount: filtered.length,
                              itemBuilder: (ctx, index) {
                                final item = filtered[index];
                                final isSelected = item.value == widget.value;
                                return _AniDropdownOptionTile<T>(
                                  item: item,
                                  isSelected: isSelected,
                                  showCheck: widget.showSelectedCheck,
                                  onTap: () => _selectItem(item),
                                );
                              },
                            ),
                    ),
                  ],
                ),
              );
              final menuBlur = PlatformGuard.resolvedBlurSigma(
                AppSurfaces.overlayBlurSigma,
                isOverlayOrChrome: true,
              );
              return (glassEnabled &&
                      PlatformGuard.allowModalBackdropBlur &&
                      menuBlur > 0.1)
                  ? AppSurfaces.buildBackdropFilter(
                      context,
                      sigma: menuBlur,
                      child: menuBody,
                    )
                  : menuBody;
            },
          ),
        ),
      ),
    ),
  );

    return Align(
      alignment: Alignment.topLeft,
      child: CompositedTransformFollower(
        link: _layerLink,
        showWhenUnlinked: false,
        targetAnchor: Alignment.topLeft,
        followerAnchor:
            _openUpward ? Alignment.bottomLeft : Alignment.topLeft,
        offset: Offset(
          _horizontalOffset,
          _openUpward ? -6.0 : widget.height + 6.0,
        ),
        child: TapRegion(
          groupId: _tapRegionGroupId,
          child: FadeTransition(
            opacity: _fadeAnim,
            child: ScaleTransition(
              scale: _scaleAnim,
              alignment:
                  _openUpward ? Alignment.bottomCenter : Alignment.topCenter,
              child: CallbackShortcuts(
                bindings: {
                  const SingleActivator(LogicalKeyboardKey.escape): _closeMenu,
                },
                child: menuCard,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AniDropdownOptionTile<T> extends StatefulWidget {
  final AniDropdownItem<T> item;
  final bool isSelected;
  final bool showCheck;
  final VoidCallback onTap;

  const _AniDropdownOptionTile({
    required this.item,
    required this.isSelected,
    required this.showCheck,
    required this.onTap,
  });

  @override
  State<_AniDropdownOptionTile<T>> createState() =>
      _AniDropdownOptionTileState<T>();
}

class _AniDropdownOptionTileState<T> extends State<_AniDropdownOptionTile<T>> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final enabled = widget.item.enabled;
    final accent = widget.item.color ?? colorScheme.primary;

    final rowBg = widget.isSelected
        ? accent.withValues(alpha: isDark ? 0.16 : 0.11)
        : (_hovered && enabled
            ? (isDark
                ? Colors.white.withValues(alpha: 0.07)
                : Colors.black.withValues(alpha: 0.045))
            : Colors.transparent);

    return MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: enabled ? widget.onTap : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 110),
          margin: const EdgeInsets.symmetric(vertical: 1),
          padding: EdgeInsets.symmetric(
            horizontal: 10,
            vertical: widget.item.sublabel != null ? 8 : 7,
          ),
          decoration: BoxDecoration(
            color: rowBg,
            borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(context, compact: true),
          ),
          child: Row(
            children: [
              if (widget.item.icon != null) ...[
                Icon(
                  widget.item.icon,
                  size: 16,
                  color: !enabled
                      ? colorScheme.onSurface.withValues(alpha: 0.35)
                      : (widget.isSelected
                          ? accent
                          : (widget.item.color ??
                              colorScheme.onSurfaceVariant)),
                ),
                const SizedBox(width: 9),
              ],
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.item.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: widget.isSelected
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: !enabled
                            ? colorScheme.onSurface.withValues(alpha: 0.38)
                            : (widget.isSelected
                                ? accent
                                : colorScheme.onSurface),
                      ),
                    ),
                    if (widget.item.sublabel != null &&
                        widget.item.sublabel!.isNotEmpty) ...[
                      const SizedBox(height: 1),
                      Text(
                        widget.item.sublabel!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10.5,
                          color: colorScheme.onSurfaceVariant
                              .withValues(alpha: 0.8),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (widget.isSelected && widget.showCheck) ...[
                const SizedBox(width: 8),
                Icon(
                  Symbols.check,
                  size: 16,
                  color: accent,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Form-validated wrapper around [AniDropdown] using the unified AniTrack design system.
class AniDropdownFormField<T> extends FormField<T> {
  AniDropdownFormField({
    super.key,
    T? initialValue,
    T? value,
    required List<AniDropdownItem<T>> items,
    ValueChanged<T>? onChanged,
    super.validator,
    super.onSaved,
    AutovalidateMode super.autovalidateMode = AutovalidateMode.disabled,
    super.enabled = true,
    String? label,
    String? hint,
    IconData? prefixIcon,
    double? width,
    double? menuMinWidth,
    double height = AppDimensions.controlLg,
    bool isDense = false,
    bool? searchable,
  }) : super(
          initialValue: value ?? initialValue,
          builder: (field) {
            final currentValue = value ?? field.value;
            return AniDropdown<T>(
              value: currentValue,
              items: items,
              label: label,
              hint: hint,
              errorText: field.errorText,
              prefixIcon: prefixIcon,
              width: width ?? double.infinity,
              menuMinWidth: menuMinWidth,
              height: height,
              isDense: isDense,
              enabled: field.widget.enabled,
              searchable: searchable,
              onChanged: (selected) {
                field.didChange(selected);
                onChanged?.call(selected);
              },
            );
          },
        );
}
