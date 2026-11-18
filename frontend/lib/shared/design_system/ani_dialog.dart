import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/errors/app_error_handler.dart';
import 'package:anitrack/core/theme/app_transitions.dart';
import 'package:anitrack/shared/design_system/ani_button.dart';

class AniDialog extends StatelessWidget {
  final IconData? icon;
  final Color? iconColor;
  final String title;
  final String? subtitle;
  final Widget child;
  final List<Widget>? actions;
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
    this.maxWidth = 480,
    this.showCloseButton = true,
  });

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
    double maxWidth = 480,
    bool barrierDismissible = true,
  }) {
    return showAniDialog<T>(
      context: context,
      barrierDismissible: barrierDismissible,
      barrierColor: Colors.black.withValues(alpha: 0.55),
      blurSigma: 14.0,
      builder: (ctx) => AniDialog(
        icon: icon,
        iconColor: iconColor,
        title: title,
        subtitle: subtitle,
        maxWidth: maxWidth,
        actions: actions,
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
    required String title,
    String? subtitle,
    required List<({T value, String label, String? sublabel, IconData? icon})> options,
    T? selectedValue,
  }) {
    return show<T>(
      context: context,
      icon: icon,
      title: title,
      subtitle: subtitle,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 380),
        child: SingleChildScrollView(
          child: Builder(
            builder: (dialogCtx) {
              final colorScheme = Theme.of(dialogCtx).colorScheme;
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: options.map((opt) {
                  final isSel = opt.value == selectedValue;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Material(
                      color: isSel ? colorScheme.primary.withValues(alpha: 0.12) : Colors.transparent,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                        side: BorderSide(
                          color: isSel ? colorScheme.primary.withValues(alpha: 0.4) : Colors.transparent,
                          width: 1,
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: ListTile(
                        dense: true,
                        visualDensity: VisualDensity.compact,
                        leading: opt.icon != null
                            ? Icon(opt.icon, size: 18, color: isSel ? colorScheme.primary : colorScheme.onSurfaceVariant)
                            : null,
                        title: Text(
                          opt.label,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: isSel ? FontWeight.bold : FontWeight.w500,
                            color: isSel ? colorScheme.primary : colorScheme.onSurface,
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
                        trailing: isSel ? Icon(Symbols.check, size: 18, color: colorScheme.primary) : null,
                        onTap: () => _safePopDialog<T>(dialogCtx, opt.value),
                      ),
                    ),
                  );
                }).toList(),
              );
            },
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    final bgColor = isDark
        ? colorScheme.surfaceContainerHigh.withValues(alpha: 0.92)
        : colorScheme.surface.withValues(alpha: 0.96);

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
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: colorScheme.outlineVariant.withValues(alpha: isDark ? 0.35 : 0.25),
              width: 1,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.45 : 0.12),
                blurRadius: 24,
                offset: const Offset(0, 10),
              ),
              BoxShadow(
                color: colorScheme.primary.withValues(alpha: isDark ? 0.08 : 0.05),
                blurRadius: 16,
                offset: const Offset(0, 4),
              ),
            ],
          ),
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
                        icon: const Icon(Symbols.close, size: 18),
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
              if (actions != null && actions!.isNotEmpty) ...[
                const Divider(height: 1, thickness: 0.5),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  child: Wrap(
                    alignment: WrapAlignment.end,
                    spacing: 8,
                    runSpacing: 8,
                    children: actions!,
                  ),
                ),
              ],
            ],
          ),
          ),
        ),
      ),
    );
  }
}
