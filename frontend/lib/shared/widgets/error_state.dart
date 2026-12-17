import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/errors/app_error_handler.dart';
import 'package:anitrack/core/l10n/app_locale.dart';
import 'package:anitrack/core/utils/platform_guard.dart';
import 'package:anitrack/features/reports/widgets/report_issue_dialog.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/glass_container.dart';

/// Custom styled fallback view used for section/page errors without exposing
/// raw technical exception strings.
class ErrorStateWidget extends StatelessWidget {
  final Object? error;
  final String? subject;
  final String? title;
  final String? message;
  final IconData? icon;
  final VoidCallback? onRetry;
  final String? retryLabel;
  final VoidCallback? onSecondaryAction;
  final String? secondaryLabel;
  final String? targetType;
  final String? targetId;
  final String? targetTitle;
  final bool compact;

  const ErrorStateWidget({
    super.key,
    this.error,
    this.subject,
    this.title,
    this.message,
    this.icon,
    this.onRetry,
    this.retryLabel,
    this.onSecondaryAction,
    this.secondaryLabel,
    this.targetType,
    this.targetId,
    this.targetTitle,
    this.compact = false,
  });

  factory ErrorStateWidget.fromError({
    Key? key,
    required Object error,
    String? subject,
    String? title,
    VoidCallback? onRetry,
    String? retryLabel,
    VoidCallback? onSecondaryAction,
    String? secondaryLabel,
    String? targetType,
    String? targetId,
    String? targetTitle,
    bool compact = false,
  }) {
    return ErrorStateWidget(
      key: key,
      error: error,
      subject: subject,
      title: title,
      onRetry: onRetry,
      retryLabel: retryLabel,
      onSecondaryAction: onSecondaryAction,
      secondaryLabel: secondaryLabel,
      targetType: targetType,
      targetId: targetId,
      targetTitle: targetTitle,
      compact: compact,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final resolvedRetryLabel = retryLabel ?? l10n.tryAgain;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    final rawSource = error ?? message ?? '';
    final friendly = AppErrorFormatter.format(
      rawSource,
      fallbackSubject: subject,
    );

    final displayTitle = title ?? friendly.title;
    final displayMessage =
        (error == null && message != null && message!.trim().isNotEmpty)
            ? (AppErrorFormatter.looksTechnical(message!)
                ? friendly.message
                : message!.trim())
            : friendly.message;
    final displayHint = friendly.actionHint;
    final displayIcon = icon ?? friendly.icon;

    if (compact) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainerHighest.withValues(alpha: isDark ? 0.35 : 0.65),
                borderRadius: AniSurfaceStyle.panelBorderRadiusOf(context),
                border: Border.all(
                  color: colorScheme.outlineVariant.withValues(alpha: 0.35),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: colorScheme.error.withValues(alpha: 0.12),
                      borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(context, compact: true),
                    ),
                    child: Icon(displayIcon, size: 22, color: colorScheme.error),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          displayTitle,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          displayMessage,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (onRetry != null) ...[
                    const SizedBox(width: 12),
                    AniButton.tonal(
                      size: AniButtonSize.small,
                      onPressed: onRetry,
                      icon: Symbols.refresh,
                      label: resolvedRetryLabel,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      );
    }

    final glassEnabled = AniSurfaceStyle.isGlassEnabled(context);
    final surfaceColor = isDark
        ? colorScheme.surfaceContainer.withValues(alpha: glassEnabled ? 0.78 : 1.0)
        : colorScheme.surface.withValues(alpha: glassEnabled ? 0.88 : 1.0);

    final cardBorderRadius = AniSurfaceStyle.cardBorderRadiusOf(context);
    final innerCard = Container(
      padding: const EdgeInsets.fromLTRB(28, 32, 28, 28),
      decoration: BoxDecoration(
        color: surfaceColor,
        borderRadius: cardBorderRadius,
        boxShadow: AppShadows.customGlow(
          context,
          color: Colors.black,
          alpha: isDark ? 0.40 : 0.065,
          blurRadius: 30,
          spreadRadius: -4,
          offset: const Offset(0, 12),
        ),
      ),
      child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 68,
                      height: 68,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            colorScheme.error.withValues(alpha: 0.20),
                            colorScheme.primary.withValues(alpha: 0.14),
                          ],
                        ),
                        border: Border.all(
                          color: colorScheme.error.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Icon(
                        displayIcon,
                        size: 32,
                        color: colorScheme.error,
                      ),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      displayTitle,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      displayMessage,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                        height: 1.5,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    if (displayHint != null) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.45),
                          borderRadius: AniSurfaceStyle.inputBorderRadiusOf(context),
                        ),
                        child: Text(
                          displayHint,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ],
                    const SizedBox(height: 24),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      alignment: WrapAlignment.center,
                      children: [
                        if (onRetry != null)
                          AniButton.primary(
                            onPressed: onRetry,
                            icon: Symbols.refresh,
                            label: resolvedRetryLabel,
                          ),
                        AniButton.ghost(
                          onPressed: onSecondaryAction ??
                              () {
                                final isNotFound = friendly.kind == AppErrorKind.notFound;
                                final reportCategory = isNotFound ? 'data_error' : 'bug';
                                final reportTitle = isNotFound && targetTitle != null
                                    ? 'Missing $displayTitle: $targetTitle'
                                    : displayTitle;
                                final cleanDescription = isNotFound && targetTitle != null
                                    ? '$displayMessage\nRequested item: $targetTitle'
                                    : displayMessage;
                                ReportIssueDialog.show(
                                  context,
                                  initialCategory: reportCategory,
                                  initialTitle: reportTitle,
                                  targetType: targetType,
                                  targetId: targetId,
                                  targetTitle: targetTitle,
                                  initialDescription: cleanDescription,
                                );
                              },
                          icon: onSecondaryAction != null
                              ? Symbols.arrow_back
                              : (friendly.kind == AppErrorKind.notFound
                                  ? Symbols.database
                                  : Symbols.flag),
                          label: secondaryLabel ??
                              (friendly.kind == AppErrorKind.notFound
                                  ? 'Report Missing Data'
                                  : l10n.reportIssue),
                        ),
                      ],
                    ),
                  ],
                ),
    );

    final hasBlur = glassEnabled && PlatformGuard.allowModalBackdropBlur;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: ClipRRect(
            borderRadius: cardBorderRadius,
            clipBehavior: PlatformGuard.resolvedBlurClipBehavior(
              hasBackdropBlur: hasBlur,
            ),
            child: hasBlur
                ? RepaintBoundary(
                    child: AppSurfaces.buildBackdropFilter(
                      context,
                      sigma: PlatformGuard.resolvedBlurSigma(
                        AppSurfaces.overlayBlurSigma,
                        isOverlayOrChrome: true,
                      ),
                      child: innerCard,
                    ),
                  )
                : innerCard,
          ),
        ),
      ),
    );
  }
}
