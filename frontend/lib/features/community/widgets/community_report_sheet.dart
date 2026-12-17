import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_spacing.dart';
import 'package:anitrack/core/providers/feature_flags_provider.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/community/providers/community_provider.dart';
import 'package:anitrack/shared/design_system/design_system.dart';

Future<void> showCommunityReportSheet(
  BuildContext context,
  WidgetRef ref, {
  required String targetType,
  required String targetId,
  required String targetTitle,
  String? activeRoute,
  Map<String, dynamic>? targetMetadata,
}) async {
  final flags = ref.read(featureFlagsProvider);
  if (!flags.isCommunityReportingEnabled) {
    InAppNotification.info(context, 'In-app reporting is currently disabled.');
    return;
  }
  final user = ref.read(currentUserProvider);
  if (user == null) {
    InAppNotification.info(context, 'Please sign in to submit moderation reports.');
    return;
  }

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Theme.of(context).colorScheme.surface,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(AniSurfaceStyle.panelRadiusOf(context)),
      ),
    ),
    builder: (_) => _CommunityReportSheetBody(
      ref: ref,
      targetType: targetType,
      targetId: targetId,
      targetTitle: targetTitle,
      activeRoute: activeRoute,
      targetMetadata: targetMetadata,
    ),
  );
}

class _CommunityReportSheetBody extends StatefulWidget {
  final WidgetRef ref;
  final String targetType;
  final String targetId;
  final String targetTitle;
  final String? activeRoute;
  final Map<String, dynamic>? targetMetadata;

  const _CommunityReportSheetBody({
    required this.ref,
    required this.targetType,
    required this.targetId,
    required this.targetTitle,
    this.activeRoute,
    this.targetMetadata,
  });

  @override
  State<_CommunityReportSheetBody> createState() => _CommunityReportSheetBodyState();
}

class _CommunityReportSheetBodyState extends State<_CommunityReportSheetBody> {
  static const List<({String label, String severity})> _reasons = [
    (label: 'Spam or deceptive links', severity: 'medium'),
    (label: 'Unmarked major spoiler', severity: 'low'),
    (label: 'Harassment or hate speech', severity: 'high'),
    (label: 'Explicit / NSFW violation', severity: 'high'),
    (label: 'Off-topic / duplicate flood', severity: 'low'),
  ];

  String _selectedReason = _reasons.first.label;
  String _selectedSeverity = _reasons.first.severity;
  final TextEditingController _notesController = TextEditingController();
  bool _submitting = false;

  @override
  void dispose() {
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    setState(() => _submitting = true);
    final notes = _notesController.text.trim();
    final desc = notes.isNotEmpty
        ? '$_selectedReason — Additional context: $notes'
        : '$_selectedReason (Reported ${widget.targetType}: ${widget.targetTitle})';

    final notifier = widget.ref.read(communityActionsProvider.notifier);
    final ok = await notifier.submitAbuseReport(
      title: 'Report: $_selectedReason',
      description: desc,
      severity: _selectedSeverity,
      targetType: widget.targetType,
      targetId: widget.targetId,
      activeRoute: widget.activeRoute,
      targetMetadata: widget.targetMetadata,
    );
    if (!mounted) return;
    setState(() => _submitting = false);
    if (ok) {
      Navigator.of(context).pop();
      InAppNotification.success(context, 'Report sent to moderation queue. Thank you!');
    } else {
      InAppNotification.error(
        context,
        notifier.lastErrorMessage ?? 'Unable to submit report right now.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.md, AppSpacing.lg, AppSpacing.lg + bottomInset),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: AppSpacing.md),
                decoration: BoxDecoration(
                  color: cs.outlineVariant,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Row(
              children: [
                Icon(Symbols.flag, color: cs.error, size: 20),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    'Report ${widget.targetType.replaceAll('_', ' ')}',
                    style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              widget.targetTitle,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              'Select Reason',
              style: theme.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _reasons.map((r) {
                final selected = _selectedReason == r.label;
                return ChoiceChip(
                  label: Text(r.label, style: const TextStyle(fontSize: 12)),
                  selected: selected,
                  onSelected: (_) {
                    setState(() {
                      _selectedReason = r.label;
                      _selectedSeverity = r.severity;
                    });
                  },
                );
              }).toList(),
            ),
            const SizedBox(height: AppSpacing.md),
            AniInputScrollGuard(
              child: TextField(
                controller: _notesController,
                scrollPhysics: aniInputScrollPhysics,
                maxLines: 3,
                maxLength: 500,
                decoration: const InputDecoration(
                  labelText: 'Optional context for moderators',
                  hintText: 'Add details that help moderators review quickly...',
                  border: OutlineInputBorder(),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                AniButton.ghost(
                  label: 'Cancel',
                  onPressed: _submitting ? null : () => Navigator.of(context).pop(),
                ),
                const SizedBox(width: AppSpacing.sm),
                AniButton.primary(
                  label: _submitting ? 'Submitting...' : 'Submit Report',
                  icon: Symbols.send,
                  isLoading: _submitting,
                  onPressed: _submitting ? null : _submit,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
