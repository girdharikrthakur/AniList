import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_spacing.dart';

class AniDropdownItem<T> {
  final T value;
  final String label;
  final IconData? icon;
  final Color? color;

  const AniDropdownItem({
    required this.value,
    required this.label,
    this.icon,
    this.color,
  });
}

class AniDropdown<T> extends StatefulWidget {
  final T? value;
  final List<AniDropdownItem<T>> items;
  final ValueChanged<T> onChanged;
  final String? hint;
  final IconData? prefixIcon;
  final double? width;
  final double height;
  final bool isDense;

  const AniDropdown({
    super.key,
    required this.value,
    required this.items,
    required this.onChanged,
    this.hint,
    this.prefixIcon,
    this.width,
    this.height = AppDimensions.controlMd,
    this.isDense = true,
  });

  @override
  State<AniDropdown<T>> createState() => _AniDropdownState<T>();
}

class _AniDropdownState<T> extends State<AniDropdown<T>> {
  bool _isOpen = false;
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    final selectedItem = widget.items.where((e) => e.value == widget.value).firstOrNull;

    final bgColor = isDark
        ? (_isHovered || _isOpen ? Colors.white.withValues(alpha: 0.12) : Colors.white.withValues(alpha: 0.07))
        : (_isHovered || _isOpen ? Colors.black.withValues(alpha: 0.06) : Colors.black.withValues(alpha: 0.03));

    final borderColor = _isOpen
        ? colorScheme.primary.withValues(alpha: 0.8)
        : (_isHovered
            ? colorScheme.outlineVariant.withValues(alpha: 0.5)
            : colorScheme.outlineVariant.withValues(alpha: 0.25));

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: PopupMenuButton<T>(
        tooltip: '',
        offset: Offset(0, widget.height + 4),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
          side: BorderSide(
            color: colorScheme.outlineVariant.withValues(alpha: isDark ? 0.35 : 0.25),
            width: 1,
          ),
        ),
        color: isDark ? const Color(0xFF161B26) : Colors.white,
        elevation: 8,
        onOpened: () => setState(() => _isOpen = true),
        onCanceled: () => setState(() => _isOpen = false),
        onSelected: (val) {
          setState(() => _isOpen = false);
          widget.onChanged(val);
        },
        itemBuilder: (context) {
          return widget.items.map((item) {
            final isSel = item.value == widget.value;
            return PopupMenuItem<T>(
              value: item.value,
              height: 38,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  if (item.icon != null) ...[
                    Icon(
                      item.icon,
                      size: 16,
                      color: item.color ?? (isSel ? colorScheme.primary : colorScheme.onSurfaceVariant),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: Text(
                      item.label,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: isSel ? FontWeight.bold : FontWeight.w500,
                        color: isSel ? colorScheme.primary : colorScheme.onSurface,
                      ),
                    ),
                  ),
                  if (isSel)
                    Icon(
                      Symbols.check,
                      size: 16,
                      color: colorScheme.primary,
                    ),
                ],
              ),
            );
          }).toList();
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: widget.width,
          height: widget.height,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(AppRadius.input),
            border: Border.all(color: borderColor, width: 1),
          ),
          child: Row(
            mainAxisSize: widget.width != null ? MainAxisSize.max : MainAxisSize.min,
            children: [
              if (widget.prefixIcon != null) ...[
                Icon(
                  widget.prefixIcon,
                  size: 15,
                  color: colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 6),
              ],
              if (selectedItem?.icon != null) ...[
                Icon(
                  selectedItem!.icon,
                  size: 15,
                  color: selectedItem.color ?? colorScheme.primary,
                ),
                const SizedBox(width: 6),
              ],
              Flexible(
                fit: widget.width != null ? FlexFit.tight : FlexFit.loose,
                child: Text(
                  selectedItem?.label ?? widget.hint ?? 'Select...',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: selectedItem != null ? FontWeight.w600 : FontWeight.normal,
                    color: selectedItem != null
                        ? colorScheme.onSurface
                        : colorScheme.onSurfaceVariant.withValues(alpha: 0.7),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 4),
              AnimatedRotation(
                turns: _isOpen ? 0.5 : 0.0,
                duration: const Duration(milliseconds: 200),
                child: Icon(
                  Symbols.keyboard_arrow_down,
                  size: 16,
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
