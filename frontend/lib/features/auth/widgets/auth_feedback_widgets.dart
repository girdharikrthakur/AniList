import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/theme/app_colors.dart';
import 'package:anitrack/core/theme/app_theme.dart';
import 'package:anitrack/features/auth/utils/auth_validators.dart';

enum AuthBannerTone { warning, info, error }

/// Minimalist alert/warning banner for auth, verification, and password reset flows.
class AuthWarningBanner extends StatelessWidget {
  final String message;
  final AuthBannerTone tone;
  final IconData? icon;
  final String? tooltip;

  const AuthWarningBanner({
    super.key,
    required this.message,
    this.tone = AuthBannerTone.warning,
    this.icon,
    this.tooltip,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final Color accent;
    final IconData resolvedIcon;

    switch (tone) {
      case AuthBannerTone.warning:
        accent = AppColors.adaptAccent(context, Colors.amber.shade700);
        resolvedIcon = icon ?? Symbols.warning;
      case AuthBannerTone.info:
        accent = cs.primary;
        resolvedIcon = icon ?? Symbols.info;
      case AuthBannerTone.error:
        accent = cs.error;
        resolvedIcon = icon ?? Symbols.error;
    }

    final banner = Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.11),
        borderRadius: AniSurfaceStyle.panelBorderRadiusOf(context),
        border: Border.all(color: accent.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(resolvedIcon, color: accent, size: 17),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: cs.onSurface.withValues(alpha: 0.9),
                fontSize: 11.5,
                height: 1.35,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );

    if (tooltip == null || tooltip!.isEmpty) return banner;
    return Tooltip(message: tooltip!, child: banner);
  }
}

/// Compact hover/long-press rule indicator for auth text fields.
class FieldRuleTooltipIcon extends StatelessWidget {
  final String message;
  final Color? color;

  const FieldRuleTooltipIcon({
    super.key,
    required this.message,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Tooltip(
      message: message,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Icon(
          Symbols.info,
          size: 16,
          color: color ?? cs.onSurfaceVariant.withValues(alpha: 0.8),
        ),
      ),
    );
  }
}

/// Live password strength & policy checklist bound to [controller], plus optional
/// live match warning against [confirmController].
class PasswordRequirementsChecklist extends StatelessWidget {
  final TextEditingController controller;
  final TextEditingController? confirmController;

  const PasswordRequirementsChecklist({
    super.key,
    required this.controller,
    this.confirmController,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final listenable = confirmController != null
        ? Listenable.merge([controller, confirmController!])
        : controller;

    return AnimatedBuilder(
      animation: listenable,
      builder: (context, _) {
        final value = controller.text;
        final confirmValue = confirmController?.text ?? '';
        final hasStarted = value.isNotEmpty;

        final validLen = AuthValidators.hasValidPasswordLength(value);
        final hasSymbolOrNum = AuthValidators.hasPasswordDigitOrSpecial(value);
        final noEdgeSpaces = !hasStarted || AuthValidators.hasNoEdgeSpaces(value);
        final edgeSpaceWarning = hasStarted && !AuthValidators.hasNoEdgeSpaces(value);
        final mismatchWarning =
            confirmController != null &&
            confirmValue.isNotEmpty &&
            value != confirmValue;

        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: cs.surfaceContainerHighest.withValues(alpha: 0.35),
            borderRadius: AniSurfaceStyle.panelBorderRadiusOf(context),
            border: Border.all(
              color: (edgeSpaceWarning || mismatchWarning)
                  ? AppColors.adaptAccent(context, Colors.amber.shade700)
                      .withValues(alpha: 0.5)
                  : cs.outlineVariant.withValues(alpha: 0.4),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _RuleRow(
                label: '8-128 characters',
                met: validLen,
                isWarning: false,
                hasInput: hasStarted,
              ),
              const SizedBox(height: 3),
              _RuleRow(
                label: 'At least one number or special character',
                met: hasSymbolOrNum,
                isWarning: false,
                hasInput: hasStarted,
              ),
              const SizedBox(height: 3),
              _RuleRow(
                label: 'No leading or trailing spaces',
                met: hasStarted && noEdgeSpaces,
                isWarning: edgeSpaceWarning,
                hasInput: hasStarted,
              ),
              if (mismatchWarning) ...[
                const SizedBox(height: 3),
                const _RuleRow(
                  label: 'Passwords do not match',
                  met: false,
                  isWarning: true,
                  hasInput: true,
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _RuleRow extends StatelessWidget {
  final String label;
  final bool met;
  final bool isWarning;
  final bool hasInput;

  const _RuleRow({
    required this.label,
    required this.met,
    required this.isWarning,
    required this.hasInput,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final warningColor = AppColors.adaptAccent(context, Colors.amber.shade700);
    final successColor = AppColors.adaptAccent(context, Colors.green);

    final Color fg;
    final IconData icon;
    if (isWarning) {
      fg = warningColor;
      icon = Symbols.warning;
    } else if (met) {
      fg = successColor;
      icon = Symbols.check_circle;
    } else {
      fg = hasInput
          ? cs.onSurfaceVariant
          : cs.onSurfaceVariant.withValues(alpha: 0.78);
      icon = Symbols.radio_button_unchecked;
    }

    return Row(
      children: [
        Icon(icon, size: 13.5, color: fg),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: (met || isWarning) ? FontWeight.w600 : FontWeight.w400,
              color: fg,
            ),
          ),
        ),
      ],
    );
  }
}
