import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/errors/app_error_handler.dart';
import 'package:anitrack/core/theme/app_theme.dart';
import 'package:anitrack/core/theme/app_transitions.dart';
import 'package:anitrack/shared/design_system/ani_button.dart';
import 'package:anitrack/shared/widgets/glass_container.dart';

typedef AniSelectionOption<T> = ({T value, String label, String? sublabel, IconData? icon});

class AniSelectionOptionList<T> extends StatelessWidget {
  final List<AniSelectionOption<T>> options;
  final T? selectedValue;
  final ValueChanged<T> onSelected;
  final Color? Function(T value)? optionColor;

  const AniSelectionOptionList({
    super.key,
    required this.options,
    this.selectedValue,
    required this.onSelected,
    this.optionColor,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: options.map((opt) {
        final isSel = opt.value == selectedValue;
        final accent = optionColor?.call(opt.value) ?? colorScheme.primary;
        return Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Material(
            color: isSel
                ? accent.withValues(alpha: 0.12)
                : colorScheme.surfaceContainerHighest.withValues(alpha: 0.22),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
              side: BorderSide(
                color: isSel
                    ? accent.withValues(alpha: 0.45)
                    : colorScheme.outlineVariant.withValues(alpha: 0.18),
                width: 1,
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: ListTile(
              dense: true,
              visualDensity: VisualDensity.compact,
              leading: opt.icon != null
                  ? Icon(
                      opt.icon,
                      size: 18,
                      color: isSel
                          ? accent
                          : (optionColor != null
                              ? accent.withValues(alpha: 0.85)
                              : colorScheme.onSurfaceVariant),
                    )
                  : null,
              title: Text(
                opt.label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: isSel ? FontWeight.bold : FontWeight.w500,
                  color: isSel ? accent : colorScheme.onSurface,
                ),
              ),
              subtitle: opt.sublabel != null
                  ? Text(
                      opt.sublabel!,
                      style: TextStyle(
                        fontSize: 11,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    )
                  : null,
              trailing: isSel ? Icon(Symbols.check, size: 18, color: accent) : null,
              onTap: () => onSelected(opt.value),
            ),
          ),
        );
      }).toList(),
    );
  }
}

typedef AniDialogActionsBuilder = List<Widget> Function(BuildContext dialogContext);

class AniDialog extends StatelessWidget {
  final IconData? icon;
  final Color? iconColor;
  final String title;
  final String? subtitle;
  final Widget child;
  final List<Widget>? actions;
  final AniDialogActionsBuilder? actionsBuilder;
  final double maxWidth;
  final bool showCloseButton;

  const AniDialog({
    super.key,
    this.icon,
    this.iconColor,
    required this.title,
    this.subtitle,
    required this.child,
    this.actions,
    this.actionsBuilder,
    this.maxWidth = 480,
    this.showCloseButton = true,
  });

  static void pop<T>(BuildContext dialogContext, [T? result]) =>
      _safePopDialog<T>(dialogContext, result);

  static void _safePopDialog<T>(BuildContext dialogContext, [T? result]) {
    final route = ModalRoute.of(dialogContext);
    if (route != null && route.isCurrent) {
      Navigator.of(dialogContext).pop<T>(result);
    }
  }

  static Future<T?> show<T>({
    required BuildContext context,
    IconData? icon,
    Color? iconColor,
    required String title,
    String? subtitle,
    required Widget child,
    List<Widget>? actions,
    AniDialogActionsBuilder? actionsBuilder,
    double maxWidth = 480,
    bool barrierDismissible = true,
  }) {
    return showAniDialog<T>(
      context: context,
      barrierDismissible: barrierDismissible,
      barrierColor: Colors.black.withValues(alpha: 0.42),
      blurSigma: AniSurfaceStyle.isGlassEnabled(context) ? 10.0 : 0.0,
      builder: (ctx) => AniDialog(
        icon: icon,
        iconColor: iconColor,
        title: title,
        subtitle: subtitle,
        maxWidth: maxWidth,
        actions: actions,
        actionsBuilder: actionsBuilder,
        child: child,
      ),
    );
  }

  static bool _isErrorDialogShowing = false;

  /// Displays a styled, frosted custom error dialog for any [error] or exception
  /// without exposing raw technical details (such as `DioException` strings).
  ///
  /// Protected by a single-dialog lock to prevent multiple error dialogs
  /// from stacking over each other.
  static Future<void> error({
    required BuildContext context,
    required Object error,
    String? fallbackSubject,
    String? titleOverride,
    String? messageOverride,
    String dismissLabel = 'OK',
    VoidCallback? onRetry,
    String retryLabel = 'Try Again',
    VoidCallback? onSecondaryAction,
    String? secondaryLabel,
  }) async {
    if (_isErrorDialogShowing) {
      return;
    }
    _isErrorDialogShowing = true;
    try {
      final friendly = AppErrorFormatter.format(
        error,
        fallbackSubject: fallbackSubject,
      );
      final cs = Theme.of(context).colorScheme;
      final accent = cs.error;

      await show<void>(
        context: context,
        icon: friendly.icon,
        iconColor: accent,
        title: titleOverride ?? friendly.title,
        subtitle: friendly.actionHint,
        maxWidth: 440,
        child: Text(
          messageOverride ?? friendly.message,
          style: TextStyle(
            fontSize: 13.5,
            color: cs.onSurfaceVariant,
            height: 1.5,
          ),
        ),
        actions: [
          if (onSecondaryAction != null && secondaryLabel != null)
            Builder(
              builder: (dialogCtx) => AniButton.ghost(
                onPressed: () {
                  _safePopDialog<void>(dialogCtx);
                  onSecondaryAction();
                },
                label: secondaryLabel,
              ),
            ),
          if (onRetry != null)
            Builder(
              builder: (dialogCtx) => AniButton.ghost(
                onPressed: () => _safePopDialog<void>(dialogCtx),
                label: dismissLabel,
              ),
            ),
          if (onRetry != null)
            Builder(
              builder: (dialogCtx) => AniButton.primary(
                icon: Symbols.refresh,
                onPressed: () {
                  _safePopDialog<void>(dialogCtx);
                  onRetry();
                },
                label: retryLabel,
              ),
            )
          else
            Builder(
              builder: (dialogCtx) => AniButton.primary(
                onPressed: () => _safePopDialog<void>(dialogCtx),
                label: dismissLabel,
              ),
            ),
        ],
      );
    } finally {
      _isErrorDialogShowing = false;
    }
  }

  static Future<bool> confirm({
    required BuildContext context,
    IconData icon = Symbols.help,
    required String title,
    required String message,
    String confirmLabel = 'Confirm',
    String cancelLabel = 'Cancel',
    bool isDestructive = false,
  }) async {
    final result = await show<bool>(
      context: context,
      icon: icon,
      title: title,
      child: Text(
        message,
        style: TextStyle(
          fontSize: 13,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
          height: 1.45,
        ),
      ),
      actions: [
        Builder(
          builder: (dialogCtx) => AniButton.ghost(
            onPressed: () => _safePopDialog<bool>(dialogCtx, false),
            label: cancelLabel,
          ),
        ),
        Builder(
          builder: (dialogCtx) => AniButton.primary(
            onPressed: () => _safePopDialog<bool>(dialogCtx, true),
            label: confirmLabel,
            customColor: isDestructive ? Theme.of(dialogCtx).colorScheme.error : null,
          ),
        ),
      ],
    );
    return result ?? false;
  }

  static Future<T?> select<T>({
    required BuildContext context,
    IconData icon = Symbols.check_circle,
    Color? iconColor,
    required String title,
    String? subtitle,
    required List<AniSelectionOption<T>> options,
    T? selectedValue,
    Color? Function(T value)? optionColor,
    double maxWidth = 480,
  }) {
    return show<T>(
      context: context,
      icon: icon,
      iconColor: iconColor,
      title: title,
      subtitle: subtitle,
      maxWidth: maxWidth,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 380),
        child: SingleChildScrollView(
          child: Builder(
            builder: (dialogCtx) => AniSelectionOptionList<T>(
              options: options,
              selectedValue: selectedValue,
              optionColor: optionColor,
              onSelected: (value) => _safePopDialog<T>(dialogCtx, value),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final resolvedActions = <Widget>[
      ...?actions,
      if (actionsBuilder != null) ...actionsBuilder!(context),
    ];

    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: maxWidth,
          maxHeight: MediaQuery.sizeOf(context).height * 0.86,
        ),
        child: Container(
          decoration: AppSurfaces.cardDecoration(
            context,
            radius: 16,
            tier: GlassSurfaceTier.overlay,
          ),
          child: GlassSurfaceScope(
            insideGlassSurface: true,
            child: Material(
              type: MaterialType.transparency,
              child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
              // Header
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 16, 12, 12),
                child: Row(
                  children: [
                    if (icon != null) ...[
                      Container(
                        padding: const EdgeInsets.all(7),
                        decoration: BoxDecoration(
                          color: (iconColor ?? colorScheme.primary).withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: (iconColor ?? colorScheme.primary).withValues(alpha: 0.3),
                            width: 1,
                          ),
                        ),
                        child: Icon(icon, size: 17, color: iconColor ?? colorScheme.primary),
                      ),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                              fontSize: 14.5,
                            ),
                          ),
                          if (subtitle != null) ...[
                            const SizedBox(height: 2),
                            Text(
                              subtitle!,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (showCloseButton)
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        icon: Icon(Symbols.close, size: 18, color: colorScheme.onSurfaceVariant),
                        onPressed: () => _safePopDialog<void>(context),
                        tooltip: 'Close',
                      ),
                  ],
                ),
              ),
              const Divider(height: 1, thickness: 0.5),

              // Content (scrollable so tall forms/lists never overflow small viewports)
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
                  child: child,
                ),
              ),

              // Actions
              if (resolvedActions.isNotEmpty) ...[
                const Divider(height: 1, thickness: 0.5),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  child: Wrap(
                    alignment: WrapAlignment.end,
                    spacing: 8,
                    runSpacing: 8,
                    children: resolvedActions,
                  ),
                ),
              ],
            ],
          ),
          ),
          ),
        ),
      ),
    );
  }
}
