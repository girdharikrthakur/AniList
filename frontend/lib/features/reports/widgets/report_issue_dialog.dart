import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_breakpoints.dart';
import 'package:anitrack/core/constants/app_constants.dart';
import 'package:anitrack/core/l10n/app_locale.dart';
import 'package:anitrack/features/reports/providers/report_provider.dart';
import 'package:anitrack/shared/design_system/design_system.dart';

class ReportIssueDialog extends ConsumerStatefulWidget {
  final String initialCategory;
  final String? initialTitle;
  final String? targetType;
  final String? targetId;
  final String? targetTitle;
  final Map<String, dynamic>? targetMetadata;
  final String? initialDescription;

  const ReportIssueDialog({
    super.key,
    this.initialCategory = 'ui_ux',
    this.initialTitle,
    this.targetType,
    this.targetId,
    this.targetTitle,
    this.targetMetadata,
    this.initialDescription,
  });

  static Future<void> show(
    BuildContext context, {
    String initialCategory = 'ui_ux',
    String? initialTitle,
    String? targetType,
    String? targetId,
    String? targetTitle,
    Map<String, dynamic>? targetMetadata,
    String? initialDescription,
  }) async {
    final isDesktop = MediaQuery.sizeOf(context).width >= AppBreakpoints.mobile;

    if (isDesktop) {
      await AniDialog.show(
        context: context,
        icon: Symbols.flag,
        title: 'Report an Issue or Feedback',
        maxWidth: 560,
        child: ReportIssueDialog(
          initialCategory: initialCategory,
          initialTitle: initialTitle,
          targetType: targetType,
          targetId: targetId,
          targetTitle: targetTitle,
          targetMetadata: targetMetadata,
          initialDescription: initialDescription,
        ),
      );
    } else {
      await AniBottomSheet.show(
        context: context,
        icon: Symbols.flag,
        title: 'Report an Issue or Feedback',
        child: ReportIssueDialog(
          initialCategory: initialCategory,
          initialTitle: initialTitle,
          targetType: targetType,
          targetId: targetId,
          targetTitle: targetTitle,
          targetMetadata: targetMetadata,
          initialDescription: initialDescription,
        ),
      );
    }
  }

  @override
  ConsumerState<ReportIssueDialog> createState() => _ReportIssueDialogState();
}

class _ReportIssueDialogState extends ConsumerState<ReportIssueDialog> {
  late String _selectedCategory;
  final String _selectedSeverity = 'medium';
  late final TextEditingController _titleController;
  late final TextEditingController _descController;
  late final TextEditingController _stepsController;
  late final TextEditingController _emailController;

  String? _screenshotBase64;
  String? _screenshotFileName;
  int? _screenshotBytesLength;
  bool _includeDiagnostics = true;

  static const List<({String key, String label, IconData icon})> _categories = [
    (key: 'ui_ux', label: 'UI / UX Glitch', icon: Symbols.view_quilt),
    (key: 'data_error', label: 'Data Correction', icon: Symbols.database),
    (key: 'bug', label: 'Bug / Crash', icon: Symbols.bug_report),
    (key: 'content_violation', label: 'Moderation', icon: Symbols.shield),
    (key: 'feature_request', label: 'Suggestion', icon: Symbols.lightbulb),
  ];

  @override
  void initState() {
    super.initState();
    _selectedCategory = widget.initialCategory;
    _titleController = TextEditingController(
      text: widget.initialTitle ??
          (widget.targetTitle != null ? 'Issue regarding ${widget.targetTitle}' : ''),
    );
    _descController = TextEditingController(text: widget.initialDescription ?? '');
    _stepsController = TextEditingController();
    _emailController = TextEditingController();

    // Reset notifier state when dialog opens
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(reportProvider.notifier).reset();
    });
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descController.dispose();
    _stepsController.dispose();
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _pickScreenshot() async {
    try {
      final result = await FilePicker.pickFiles(
        type: FileType.image,
        withData: true,
      );
      if (result != null && result.files.isNotEmpty) {
        final file = result.files.first;
        if (file.bytes != null) {
          if (file.bytes!.length > 5 * 1024 * 1024) {
            if (mounted) {
              InAppNotification.warning(context, 'Screenshot must be smaller than 5MB');
            }
            return;
          }
          setState(() {
            _screenshotBase64 = base64Encode(file.bytes!);
            _screenshotFileName = file.name;
            _screenshotBytesLength = file.bytes!.length;
          });
        } else if (mounted) {
          InAppNotification.warning(
            context,
            'Could not read the selected image file.',
          );
        }
      }
    } catch (_) {
      if (mounted) {
        InAppNotification.warning(
          context,
          'Unable to access image picker. Check file/photo permissions.',
        );
      }
    }
  }

  Future<void> _pasteScreenshotFromClipboard() async {
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      if (data?.text != null && data!.text!.startsWith('data:image')) {
        setState(() {
          _screenshotBase64 = data.text!;
          _screenshotFileName = 'clipboard_image.png';
          _screenshotBytesLength = data.text!.length;
        });
        if (mounted) {
          InAppNotification.success(context, 'Image pasted from clipboard');
        }
      } else {
        if (mounted) {
          InAppNotification.warning(
            context,
            'No image found in clipboard. Use File Picker or paste data URL.',
          );
        }
      }
    } catch (_) {}
  }

  Future<void> _submit() async {
    final title = _titleController.text.trim();
    final desc = _descController.text.trim();
    if (title.length < 3) {
      InAppNotification.warning(context, 'Please enter a brief title (at least 3 characters)');
      return;
    }
    if (desc.length < 10) {
      InAppNotification.warning(context, 'Please describe the issue in detail (at least 10 characters)');
      return;
    }

    final diagnostics = _includeDiagnostics
        ? await ReportDiagnostics.collectAsync(
            context,
            activeRoute: ModalRoute.of(context)?.settings.name,
            extra: {
              if (widget.targetTitle != null) 'target_title': widget.targetTitle,
            },
          )
        : ReportDiagnostics(
            platform: kIsWeb ? 'web' : defaultTargetPlatform.name,
            appVersion: AppConstants.appVersion,
            osVersion: 'Redacted',
            screenResolution: 'Redacted',
          );

    ref.read(reportProvider.notifier).submitReport(
          category: _selectedCategory,
          title: title,
          description: desc,
          severity: _selectedSeverity,
          stepsToReproduce: _stepsController.text.trim().isNotEmpty ? _stepsController.text.trim() : null,
          targetType: widget.targetType,
          targetId: widget.targetId,
          targetMetadata: widget.targetMetadata,
          reporterEmail: _emailController.text.trim().isNotEmpty ? _emailController.text.trim() : null,
          diagnostics: diagnostics,
          screenshotBase64: _screenshotBase64,
        );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final submitState = ref.watch(reportProvider);

    ref.listen<ReportSubmitState>(reportProvider, (prev, next) {
      if (next is ReportSubmitSuccess && prev is! ReportSubmitSuccess) {
        InAppNotification.success(
          context,
          next.isQueuedOffline
              ? 'Report saved offline. Will sync automatically.'
              : 'Report submitted successfully!',
        );
      } else if (next is ReportSubmitFailure && prev is! ReportSubmitFailure) {
        InAppNotification.error(context, next.message);
      }
    });

    if (submitState is ReportSubmitSuccess) {
      return _buildSuccessView(context, submitState.ticketId, submitState.isQueuedOffline);
    }

    final isSubmitting = submitState is ReportSubmitting;
    final isMobileSheet = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return SingleChildScrollView(
      primary: isMobileSheet ? true : null,
      padding: isMobileSheet
          ? EdgeInsets.fromLTRB(16, 14, 16, 20 + bottomInset)
          : EdgeInsets.only(bottom: bottomInset > 0 ? 8 : 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Target Entity Banner (if provided)
          if (widget.targetTitle != null) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: colorScheme.primaryContainer.withValues(alpha: 0.4),
                borderRadius: AniSurfaceStyle.panelBorderRadiusOf(context),
                border: Border.all(color: colorScheme.primary.withValues(alpha: 0.2)),
              ),
              child: Row(
                children: [
                  Icon(Symbols.link, size: 16, color: colorScheme.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Linked to: ${widget.targetTitle}',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: colorScheme.onPrimaryContainer,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
          ],

          // Category Selector Pills
          Text(context.l10n.reportCategoryLabel, style: theme.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _categories.map((c) {
              final isSel = _selectedCategory == c.key;
              return AniFilterChip(
                label: c.label,
                icon: c.icon,
                isSelected: isSel,
                onTap: isSubmitting ? null : () => setState(() => _selectedCategory = c.key),
              );
            }).toList(),
          ),
          const SizedBox(height: 16),

          // Title
          Text(context.l10n.reportTitleLabel, style: theme.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          AniInputScrollGuard(
            child: TextField(
              controller: _titleController,
              scrollPhysics: aniInputScrollPhysics,
              enabled: !isSubmitting,
              maxLength: 120,
              decoration: InputDecoration(
                hintText: 'Brief summary of the issue or feedback',
                counterText: '',
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                border: OutlineInputBorder(
                  borderRadius: AniSurfaceStyle.inputBorderRadiusOf(context),
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),

          // Description
          Text(context.l10n.reportDetailsLabel, style: theme.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          AniInputScrollGuard(
            child: TextField(
              controller: _descController,
              scrollPhysics: aniInputScrollPhysics,
              enabled: !isSubmitting,
              maxLines: 4,
              maxLength: 2000,
              decoration: InputDecoration(
                hintText: _selectedCategory == 'ui_ux'
                    ? 'Describe what looks incorrect (e.g., overlapping text, cut off cards, bad alignment)'
                    : (_selectedCategory == 'data_error'
                        ? 'Specify what data is incorrect (e.g. wrong release date, missing Hindi dub, wrong synopsis)'
                        : 'Provide details about what happened and what you expected.'),
                contentPadding: const EdgeInsets.all(12),
                border: OutlineInputBorder(
                  borderRadius: AniSurfaceStyle.inputBorderRadiusOf(context),
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),

          // Steps to Reproduce (Shown for bugs and UI/UX)
          if (_selectedCategory == 'bug' || _selectedCategory == 'ui_ux') ...[
            Text('Steps to Reproduce (Optional)', style: theme.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            AniInputScrollGuard(
              child: TextField(
                controller: _stepsController,
                scrollPhysics: aniInputScrollPhysics,
                enabled: !isSubmitting,
                maxLines: 2,
                maxLength: 500,
                decoration: InputDecoration(
                  hintText: 'e.g. 1. Go to Search, 2. Type "Naruto", 3. Tap Filter...',
                  counterText: '',
                  contentPadding: const EdgeInsets.all(12),
                  border: OutlineInputBorder(
                    borderRadius: AniSurfaceStyle.inputBorderRadiusOf(context),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
          ],

          // Screenshot Attachment Dropzone / Pill
          Text('Screenshot (Optional)', style: theme.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          if (_screenshotBase64 != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainerHighest,
                borderRadius: AniSurfaceStyle.panelBorderRadiusOf(context),
                border: Border.all(color: colorScheme.outlineVariant),
              ),
              child: Row(
                children: [
                  Icon(Symbols.image, size: 20, color: colorScheme.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _screenshotFileName ?? 'Attached screenshot',
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (_screenshotBytesLength != null)
                    Text(
                      '${(_screenshotBytesLength! / 1024).toStringAsFixed(0)} KB',
                      style: TextStyle(fontSize: 11, color: colorScheme.onSurfaceVariant),
                    ),
                  const SizedBox(width: 8),
                  IconButton(
                    icon: const Icon(Symbols.close, size: 16),
                    tooltip: 'Remove Screenshot',
                    onPressed: isSubmitting
                        ? null
                        : () {
                            setState(() {
                              _screenshotBase64 = null;
                              _screenshotFileName = null;
                              _screenshotBytesLength = null;
                            });
                          },
                  ),
                ],
              ),
            )
          else
            Row(
              children: [
                Expanded(
                  child: AniButton.ghost(
                    label: 'Pick Image File',
                    icon: Symbols.add_photo_alternate,
                    onPressed: isSubmitting ? null : _pickScreenshot,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: AniButton.ghost(
                    label: 'Paste Clipboard',
                    icon: Symbols.content_paste,
                    onPressed: isSubmitting ? null : _pasteScreenshotFromClipboard,
                  ),
                ),
              ],
            ),
          const SizedBox(height: 14),

          // Diagnostic Attachment Card (Telemetry hidden from end user)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerLow,
              borderRadius: AniSurfaceStyle.panelBorderRadiusOf(context),
              border: Border.all(color: colorScheme.outlineVariant.withValues(alpha: 0.5)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Icon(Symbols.info, size: 16, color: colorScheme.onSurfaceVariant),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Include System Diagnostics',
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: colorScheme.onSurface),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Attaches anonymous device, memory, and performance metrics to help resolve this issue.',
                              style: TextStyle(fontSize: 10.5, color: colorScheme.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Switch.adaptive(
                  value: _includeDiagnostics,
                  onChanged: isSubmitting
                      ? null
                      : (val) => setState(() => _includeDiagnostics = val),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          // Error banner if submission failed
          if (submitState is ReportSubmitFailure) ...[
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: colorScheme.errorContainer.withValues(alpha: 0.6),
                borderRadius: AniSurfaceStyle.panelBorderRadiusOf(context),
              ),
              child: Row(
                children: [
                  Icon(Symbols.error, size: 18, color: colorScheme.error),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      submitState.message,
                      style: TextStyle(fontSize: 12, color: colorScheme.onErrorContainer),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
          ],

          // Submit Button
          AniButton.primary(
            isFullWidth: true,
            label: isSubmitting ? 'Submitting...' : 'Submit Report',
            icon: isSubmitting ? null : Symbols.send,
            isLoading: isSubmitting,
            onPressed: isSubmitting ? null : _submit,
          ),
        ],
      ),
    );
  }

  Widget _buildSuccessView(BuildContext context, String ticketId, bool isQueuedOffline) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: colorScheme.primaryContainer.withValues(alpha: 0.6),
                shape: BoxShape.circle,
              ),
              child: Icon(Symbols.check_circle, size: 48, color: colorScheme.primary),
            ),
            const SizedBox(height: 16),
            Text(
              isQueuedOffline ? 'Report Saved Offline' : 'Report Received',
              style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              isQueuedOffline
                  ? 'Your report has been saved locally and will automatically synchronize as soon as your device reconnects.'
                  : 'Thank you for helping us improve AniTrack. Your report reference ID is:',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(color: colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 16),
            // Ticket ID Copy Badge
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainerHighest,
                borderRadius: AniSurfaceStyle.panelBorderRadiusOf(context),
                border: Border.all(color: colorScheme.outlineVariant),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    ticketId,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                      letterSpacing: 1.0,
                    ),
                  ),
                  const SizedBox(width: 12),
                  InkWell(
                    onTap: () {
                      Clipboard.setData(ClipboardData(text: ticketId));
                      InAppNotification.success(context, 'Ticket reference copied to clipboard');
                    },
                    child: Icon(Symbols.content_copy, size: 18, color: colorScheme.primary),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            AniButton.primary(
              label: 'Done',
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
        ),
      ),
    );
  }
}
