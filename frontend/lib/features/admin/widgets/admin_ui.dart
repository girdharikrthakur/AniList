import 'package:flutter/material.dart';
import 'package:anitrack/core/constants/app_spacing.dart';
import 'package:anitrack/features/admin/widgets/admin_icons.dart';
import 'package:anitrack/shared/widgets/glass_container.dart';

class AdminPalette {
  final bool isDark;
  final Color canvas;
  final Color chrome;
  final Color surface;
  final Color surfaceElevated;
  final Color border;
  final Color borderStrong;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color brand;
  final Color brandSoft;
  final Color brandBorder;

  const AdminPalette._({
    required this.isDark,
    required this.canvas,
    required this.chrome,
    required this.surface,
    required this.surfaceElevated,
    required this.border,
    required this.borderStrong,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.brand,
    required this.brandSoft,
    required this.brandBorder,
  });

  static const Color orange = Color(0xFFEA580C);
  static const Color orangeBright = Color(0xFFF97316);
  static const Color sky = Color(0xFF0EA5E9);
  static const Color emerald = Color(0xFF10B981);
  static const Color amber = Color(0xFFF59E0B);
  static const Color rose = Color(0xFFF43F5E);
  static const Color indigo = Color(0xFF6366F1);

  factory AdminPalette.of(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    if (isDark) {
      return AdminPalette._(
        isDark: true,
        canvas: const Color(0xFF090D14),
        chrome: const Color(0xFF0F141F),
        surface: const Color(0xFF141B29),
        surfaceElevated: const Color(0xFF1C2436),
        border: Colors.white.withValues(alpha: 0.09),
        borderStrong: Colors.white.withValues(alpha: 0.16),
        textPrimary: const Color(0xFFF1F5F9),
        textSecondary: const Color(0xFFCBD5E1),
        textMuted: const Color(0xFF94A3B8),
        brand: orangeBright,
        brandSoft: orangeBright.withValues(alpha: 0.14),
        brandBorder: orangeBright.withValues(alpha: 0.30),
      );
    }
    return AdminPalette._(
      isDark: false,
      canvas: const Color(0xFFEEF2F5),
      chrome: const Color(0xFFFFFFFF),
      surface: const Color(0xFFFFFFFF),
      surfaceElevated: const Color(0xFFF8FAFC),
      border: const Color(0xFFE2E8F0),
      borderStrong: const Color(0xFFCBD5E1),
      textPrimary: const Color(0xFF0F172A),
      textSecondary: const Color(0xFF334155),
      textMuted: const Color(0xFF64748B),
      brand: orange,
      brandSoft: orange.withValues(alpha: 0.10),
      brandBorder: orange.withValues(alpha: 0.28),
    );
  }
}

class AdminCard extends StatefulWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final bool hoverable;
  final VoidCallback? onTap;
  final Color? borderColor;
  final Color? backgroundColor;
  final GlassSurfaceTier? tier;

  const AdminCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.hoverable = false,
    this.onTap,
    this.borderColor,
    this.backgroundColor,
    this.tier,
  });

  @override
  State<AdminCard> createState() => _AdminCardState();
}

class _AdminCardState extends State<AdminCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = AdminPalette.of(context);
    final nestedInGlass = GlassSurfaceScope.isInsideGlass(context);
    final effectiveTier = widget.tier ??
        (nestedInGlass ? GlassSurfaceTier.nested : GlassSurfaceTier.primary);
    final border = widget.borderColor ??
        (widget.hoverable && _hovered
            ? p.brandBorder
            : AppSurfaces.borderColor(context, tier: effectiveTier));

    final List<BoxShadow> boxShadow = effectiveTier == GlassSurfaceTier.nested
        ? const <BoxShadow>[]
        : (widget.hoverable && _hovered
            ? AppShadows.elevation2(context, accentColor: p.brand)
            : AppShadows.elevation1(context));

    Widget content = AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      curve: Curves.easeOut,
      padding: widget.padding,
      decoration: BoxDecoration(
        color: widget.backgroundColor,
        gradient: widget.backgroundColor == null
            ? AppSurfaces.cardGradient(
                context,
                hovered: widget.hoverable && _hovered,
                tier: effectiveTier,
              )
            : null,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: border, width: 1),
        boxShadow: boxShadow,
      ),
      child: GlassSurfaceScope(
        insideGlassSurface: true,
        child: widget.child,
      ),
    );

    if (widget.onTap != null || widget.hoverable) {
      content = MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        cursor: widget.onTap != null ? SystemMouseCursors.click : SystemMouseCursors.basic,
        child: widget.onTap != null
            ? GestureDetector(onTap: widget.onTap, child: content)
            : content,
      );
    }
    return content;
  }
}

class AdminKpiCard extends StatelessWidget {
  final String label;
  final String value;
  final String subtitle;
  final AdminIconKind icon;
  final Color accentColor;
  final VoidCallback? onTap;

  const AdminKpiCard({
    super.key,
    required this.label,
    required this.value,
    required this.subtitle,
    required this.icon,
    required this.accentColor,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = AdminPalette.of(context);
    return AdminCard(
      hoverable: true,
      onTap: onTap,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: p.textMuted,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                alignment: Alignment.center,
                child: AdminIcon(icon, size: 16, color: accentColor),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.5,
              color: p.textPrimary,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11,
              color: p.textMuted,
            ),
          ),
        ],
      ),
    );
  }
}

class AdminPageHeader extends StatelessWidget {
  final String title;
  final String subtitle;
  final List<Widget> actions;
  final AdminIconKind? icon;
  final Color? iconColor;

  const AdminPageHeader({
    super.key,
    required this.title,
    required this.subtitle,
    this.actions = const [],
    this.icon,
    this.iconColor,
  });

  @override
  Widget build(BuildContext context) {
    final p = AdminPalette.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final isCompact = constraints.maxWidth < 720;
        final titleBlock = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  AdminIcon(icon!, size: 18, color: iconColor ?? p.brand),
                  const SizedBox(width: 8),
                ],
                Flexible(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.3,
                      color: p.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 3),
            Text(
              subtitle,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                color: p.textMuted,
              ),
            ),
          ],
        );

        if (actions.isEmpty) return titleBlock;

        if (isCompact) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              titleBlock,
              const SizedBox(height: 12),
              Wrap(spacing: 8, runSpacing: 8, children: actions),
            ],
          );
        }

        return Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(child: titleBlock),
            const SizedBox(width: 16),
            Wrap(spacing: 8, runSpacing: 8, children: actions),
          ],
        );
      },
    );
  }
}

class AdminActionButton extends StatelessWidget {
  final String label;
  final AdminIconKind? icon;
  final Color? iconColor;
  final bool isPrimary;
  final bool isDestructive;
  final bool isLoading;
  final VoidCallback? onPressed;

  const AdminActionButton({
    super.key,
    required this.label,
    this.icon,
    this.iconColor,
    this.isPrimary = false,
    this.isDestructive = false,
    this.isLoading = false,
    this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final p = AdminPalette.of(context);
    final disabled = onPressed == null || isLoading;

    final Color bg;
    final Color fg;
    final Color border;

    if (isPrimary) {
      bg = isDestructive ? AdminPalette.rose : AdminPalette.orange;
      fg = Colors.white;
      border = bg;
    } else if (isDestructive) {
      bg = AdminPalette.rose.withValues(alpha: 0.10);
      fg = AdminPalette.rose;
      border = AdminPalette.rose.withValues(alpha: 0.30);
    } else {
      bg = p.surface;
      fg = p.textPrimary;
      border = p.border;
    }

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: disabled ? null : onPressed,
        borderRadius: BorderRadius.circular(8),
        child: Opacity(
          opacity: disabled ? 0.45 : 1.0,
          child: Container(
            height: AppDimensions.controlMd,
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: border),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (isLoading)
                  SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 1.8, color: fg),
                  )
                else if (icon != null)
                  AdminIcon(
                    icon!,
                    size: 14,
                    color: isPrimary ? Colors.white : (iconColor ?? fg),
                  ),
                if (icon != null || isLoading) const SizedBox(width: 6),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: isPrimary ? FontWeight.w600 : FontWeight.w500,
                    color: fg,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class AdminStatusPill extends StatelessWidget {
  final String label;
  final Color color;
  final AdminIconKind? icon;

  const AdminStatusPill({
    super.key,
    required this.label,
    required this.color,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.30)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            AdminIcon(icon!, size: 12, color: color),
            const SizedBox(width: 5),
          ],
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: color,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class AdminSubTabItem<T> {
  final T value;
  final String label;
  final AdminIconKind? icon;

  const AdminSubTabItem({
    required this.value,
    required this.label,
    this.icon,
  });
}

class AdminSubTabBar<T> extends StatelessWidget {
  final T value;
  final List<AdminSubTabItem<T>> items;
  final ValueChanged<T> onChanged;

  const AdminSubTabBar({
    super.key,
    required this.value,
    required this.items,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final p = AdminPalette.of(context);
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: p.isDark ? Colors.white.withValues(alpha: 0.03) : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: p.border),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: items.map((item) {
            final active = item.value == value;
            return Padding(
              padding: const EdgeInsets.only(right: 4),
              child: InkWell(
                onTap: () => onChanged(item.value),
                borderRadius: BorderRadius.circular(7),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 140),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: active ? (p.isDark ? p.surfaceElevated : Colors.white) : Colors.transparent,
                    borderRadius: BorderRadius.circular(7),
                    boxShadow: active && !p.isDark
                        ? [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.06),
                              blurRadius: 4,
                              offset: const Offset(0, 1),
                            ),
                          ]
                        : null,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (item.icon != null) ...[
                        AdminIcon(
                          item.icon!,
                          size: 14,
                          color: active ? p.brand : p.textMuted,
                        ),
                        const SizedBox(width: 6),
                      ],
                      Text(
                        item.label,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: active ? p.brand : p.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }
}

class AdminSearchInput extends StatelessWidget {
  final TextEditingController controller;
  final String hintText;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback? onClear;

  const AdminSearchInput({
    super.key,
    required this.controller,
    required this.hintText,
    this.onChanged,
    this.onSubmitted,
    this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    final p = AdminPalette.of(context);
    return SizedBox(
      height: 36,
      child: TextField(
        controller: controller,
        onChanged: onChanged,
        onSubmitted: onSubmitted,
        style: TextStyle(fontSize: 12.5, color: p.textPrimary),
        decoration: InputDecoration(
          hintText: hintText,
          hintStyle: TextStyle(fontSize: 12.5, color: p.textMuted),
          prefixIcon: Padding(
            padding: const EdgeInsets.only(left: 10, right: 6),
            child: AdminIcon(AdminIconKind.search, size: 15, color: p.textMuted),
          ),
          prefixIconConstraints: const BoxConstraints(minWidth: 32, minHeight: 32),
          suffixIcon: controller.text.isNotEmpty
              ? IconButton(
                  icon: AdminIcon(AdminIconKind.close, size: 14, color: p.textMuted),
                  onPressed: () {
                    controller.clear();
                    onClear?.call();
                    onChanged?.call('');
                  },
                )
              : null,
          isDense: true,
          filled: true,
          fillColor: p.isDark ? Colors.white.withValues(alpha: 0.03) : const Color(0xFFF8FAFC),
          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: BorderSide(color: p.border),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: BorderSide(color: p.brand),
          ),
        ),
      ),
    );
  }
}

class AdminEmptyState extends StatelessWidget {
  final AdminIconKind icon;
  final String title;
  final String message;

  const AdminEmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
  });

  @override
  Widget build(BuildContext context) {
    final p = AdminPalette.of(context);
    return AdminCard(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: p.isDark ? Colors.white.withValues(alpha: 0.04) : const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(12),
              ),
              alignment: Alignment.center,
              child: AdminIcon(icon, size: 22, color: p.textMuted),
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              title,
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: p.textPrimary),
            ),
            const SizedBox(height: 4),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: p.textMuted),
            ),
          ],
        ),
      ),
    );
  }
}
