import 'dart:ui' show PointerDeviceKind;
import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_spacing.dart';
import 'package:anitrack/core/theme/app_theme.dart';
import 'package:anitrack/shared/widgets/glass_container.dart';

/// Shared non-bouncing clamping scroll physics for all [TextField] and
/// [TextFormField] inputs so short text cannot be dragged into overscroll and
/// long text clamps without rubber-band spring oscillation.
const ScrollPhysics aniInputScrollPhysics = ClampingScrollPhysics();

class _AniInputScrollBehavior extends MaterialScrollBehavior {
  const _AniInputScrollBehavior();

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) => aniInputScrollPhysics;

  @override
  Set<PointerDeviceKind> get dragDevices => const {
        PointerDeviceKind.touch,
        PointerDeviceKind.trackpad,
        PointerDeviceKind.stylus,
      };
}

/// Constrains an editable input subtree so mouse drags select text cleanly
/// instead of grabbing/panning text horizontally, while touch/trackpad scrolls
/// use [aniInputScrollPhysics] with zero elastic bounce.
class AniInputScrollGuard extends StatelessWidget {
  final Widget child;

  const AniInputScrollGuard({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return ScrollConfiguration(
      behavior: const _AniInputScrollBehavior(),
      child: child,
    );
  }
}

/// Complete borderless [InputDecoration] for container-wrapped inputs,
/// disabling every theme border state and hover fill cleanly.
InputDecoration aniBorderlessInputDecoration({
  String? hintText,
  TextStyle? hintStyle,
  EdgeInsetsGeometry contentPadding = EdgeInsets.zero,
  bool isDense = true,
  Widget? prefixIcon,
  Widget? suffixIcon,
  BoxConstraints? prefixIconConstraints,
  BoxConstraints? suffixIconConstraints,
  String? counterText,
}) {
  return InputDecoration(
    isDense: isDense,
    filled: false,
    hoverColor: Colors.transparent,
    contentPadding: contentPadding,
    hintText: hintText,
    hintStyle: hintStyle,
    prefixIcon: prefixIcon,
    suffixIcon: suffixIcon,
    prefixIconConstraints: prefixIconConstraints,
    suffixIconConstraints: suffixIconConstraints,
    counterText: counterText,
    border: InputBorder.none,
    enabledBorder: InputBorder.none,
    focusedBorder: InputBorder.none,
    disabledBorder: InputBorder.none,
    errorBorder: InputBorder.none,
    focusedErrorBorder: InputBorder.none,
  );
}

class AniTextField extends StatefulWidget {
  final TextEditingController? controller;
  final String? initialValue;
  final String? hintText;
  final String? labelText;
  final IconData? prefixIcon;
  final Widget? suffix;
  final bool isPassword;
  final bool autofocus;
  final bool readOnly;
  final TextInputType? keyboardType;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final FormFieldValidator<String>? validator;
  final int maxLines;
  final bool showClearButton;
  final double height;
  final double? borderRadius;
  final FocusNode? focusNode;

  const AniTextField({
    super.key,
    this.controller,
    this.initialValue,
    this.hintText,
    this.labelText,
    this.prefixIcon,
    this.suffix,
    this.isPassword = false,
    this.autofocus = false,
    this.readOnly = false,
    this.keyboardType,
    this.onChanged,
    this.onSubmitted,
    this.validator,
    this.maxLines = 1,
    this.showClearButton = false,
    this.height = AppDimensions.controlMd,
    this.borderRadius,
    this.focusNode,
  });

  @override
  State<AniTextField> createState() => _AniTextFieldState();
}

class _AniTextFieldState extends State<AniTextField> {
  late final TextEditingController _effectiveController;
  late final FocusNode _effectiveFocusNode;
  bool _isPasswordVisible = false;
  bool _isFocused = false;
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    _effectiveController = widget.controller ?? TextEditingController(text: widget.initialValue);
    _effectiveFocusNode = widget.focusNode ?? FocusNode();
    _hasText = _effectiveController.text.isNotEmpty;

    _effectiveController.addListener(_onTextChanged);
    _effectiveFocusNode.addListener(_onFocusChanged);
  }

  void _onTextChanged() {
    final has = _effectiveController.text.isNotEmpty;
    if (has != _hasText) {
      setState(() => _hasText = has);
    }
  }

  void _onFocusChanged() {
    setState(() => _isFocused = _effectiveFocusNode.hasFocus);
  }

  @override
  void dispose() {
    _effectiveController.removeListener(_onTextChanged);
    _effectiveFocusNode.removeListener(_onFocusChanged);
    if (widget.controller == null) _effectiveController.dispose();
    if (widget.focusNode == null) _effectiveFocusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    final bgColor = isDark
        ? (_isFocused ? Colors.white.withValues(alpha: 0.12) : Colors.white.withValues(alpha: 0.07))
        : (_isFocused ? Colors.black.withValues(alpha: 0.05) : Colors.black.withValues(alpha: 0.03));

    final borderColor = _isFocused
        ? colorScheme.primary.withValues(alpha: 0.85)
        : colorScheme.outlineVariant.withValues(alpha: isDark ? 0.35 : 0.22);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.labelText != null) ...[
          Text(
            widget.labelText!,
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          SizedBox(height: context.aniSpacing.xs + 1.0),
        ],
        AnimatedContainer(
          duration: AniSurfaceStyle.isReducedMotion(context)
              ? Duration.zero
              : const Duration(milliseconds: 180),
          constraints: widget.maxLines == 1
              ? BoxConstraints(
                  minHeight: widget.height == AppDimensions.controlMd
                      ? context.aniSpacing.controlHeightMd
                      : widget.height,
                )
              : null,
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(
              widget.borderRadius ?? AniSurfaceStyle.inputRadiusOf(context),
            ),
            border: Border.all(color: borderColor, width: 1),
            boxShadow: _isFocused
                ? AppShadows.customGlow(
                    context,
                    color: colorScheme.primary,
                    alpha: isDark ? 0.25 : 0.16,
                    blurRadius: 6,
                    spreadRadius: 0.5,
                    offset: const Offset(0, 1),
                  )
                : null,
          ),
          child: Row(
            crossAxisAlignment: widget.maxLines > 1 ? CrossAxisAlignment.start : CrossAxisAlignment.center,
            children: [
              if (widget.prefixIcon != null) ...[
                Padding(
                  padding: const EdgeInsets.only(left: 10, right: 6),
                  child: Icon(
                    widget.prefixIcon,
                    size: 16,
                    color: _isFocused ? colorScheme.primary : colorScheme.onSurfaceVariant,
                  ),
                ),
              ] else
                const SizedBox(width: 10),
              Expanded(
                child: AniInputScrollGuard(
                  child: TextFormField(
                    controller: _effectiveController,
                    focusNode: _effectiveFocusNode,
                    autofocus: widget.autofocus,
                    readOnly: widget.readOnly,
                    obscureText: widget.isPassword && !_isPasswordVisible,
                    keyboardType: widget.keyboardType,
                    scrollPhysics: aniInputScrollPhysics,
                    onChanged: widget.onChanged,
                    onFieldSubmitted: widget.onSubmitted,
                    validator: widget.validator,
                    maxLines: widget.maxLines,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: colorScheme.onSurface,
                    ),
                    decoration: aniBorderlessInputDecoration(
                      contentPadding: EdgeInsets.symmetric(
                        vertical: context.aniSpacing.sm - 1.0,
                        horizontal: 0,
                      ),
                      hintText: widget.hintText,
                      hintStyle: TextStyle(
                        fontSize: 12,
                        color: colorScheme.onSurfaceVariant.withValues(alpha: 0.65),
                      ),
                    ),
                  ),
                ),
              ),
              if (widget.showClearButton && _hasText)
                IconButton(
                  tooltip: 'Clear text',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Symbols.close, size: 16),
                  onPressed: () {
                    _effectiveController.clear();
                    widget.onChanged?.call('');
                  },
                ),
              if (widget.isPassword)
                IconButton(
                  tooltip: _isPasswordVisible ? 'Hide password' : 'Show password',
                  visualDensity: VisualDensity.compact,
                  icon: Icon(
                    _isPasswordVisible ? Symbols.visibility_off : Symbols.visibility,
                    size: 16,
                  ),
                  onPressed: () => setState(() => _isPasswordVisible = !_isPasswordVisible),
                ),
              if (widget.suffix != null) widget.suffix!,
              const SizedBox(width: 6),
            ],
          ),
        ),
      ],
    );
  }
}
