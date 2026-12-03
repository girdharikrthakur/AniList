import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_constants.dart';
import 'package:anitrack/core/l10n/app_locale.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/reports/widgets/report_issue_dialog.dart';
import 'package:anitrack/shared/design_system/design_system.dart';

class SystemAboutSettingsSection extends ConsumerWidget {
  const SystemAboutSettingsSection({super.key});

  Widget _buildCard(BuildContext context, {required List<Widget> children}) {
    return Container(
      decoration: AppSurfaces.cardDecoration(context),
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          children: children,
        ),
      ),
    );
  }

  void _showLegalDocDialog(BuildContext context, {required String title, required String content}) {
    AniDialog.show<void>(
      context: context,
      maxWidth: 500,
      title: title,
      child: Text(
        content,
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(height: 1.5),
      ),
      actions: [
        Builder(
          builder: (dialogCtx) => AniButton.primary(
            label: dialogCtx.l10n.close,
            size: AniButtonSize.small,
            onPressed: () => Navigator.of(dialogCtx, rootNavigator: true).maybePop(),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final currentUser = ref.watch(currentUserProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildCard(
          context,
          children: [
            if (currentUser?.isAdmin == true) ...[
              ListTile(
                leading: const Icon(Symbols.admin_panel_settings),
                title: Text(l10n.systemAdminDashboard),
                subtitle: Text(l10n.systemAdminDashboardSub),
                trailing: const Icon(Symbols.chevron_right),
                onTap: () => context.push(AppRoutes.adminDashboard),
              ),
              const Divider(height: 1, thickness: 0.5),
            ],
            ListTile(
              leading: const Icon(Symbols.flag),
              title: Text(l10n.systemReportIssue),
              subtitle: Text(l10n.systemReportIssueSub),
              trailing: const Icon(Symbols.chevron_right),
              onTap: () => ReportIssueDialog.show(context),
            ),
            const Divider(height: 1, thickness: 0.5),
            ListTile(
              leading: const Icon(Symbols.policy),
              title: Text(l10n.systemPrivacyPolicy),
              subtitle: Text(l10n.systemPrivacyPolicySub),
              trailing: const Icon(Symbols.chevron_right),
              onTap: () => _showLegalDocDialog(
                context,
                title: l10n.systemPrivacyPolicy,
                content: 'AniTrack respects your privacy. We collect minimal personal data (email, watchlist progress, and preferences) necessary to provide real-time cross-device synchronization. We do not sell your personal data. You retain full ownership and the right to export or delete your personal data at any time via Profile Settings.',
              ),
            ),
            const Divider(height: 1, thickness: 0.5),
            ListTile(
              leading: const Icon(Symbols.gavel),
              title: Text(l10n.systemTerms),
              subtitle: Text(l10n.systemTermsSub),
              trailing: const Icon(Symbols.chevron_right),
              onTap: () => _showLegalDocDialog(
                context,
                title: l10n.systemTerms,
                content: 'AniTrack is an anime tracking and watchlist platform. All anime artwork, titles, and metadata belong to their respective creators and animation studios, presented under fair use and informational guidelines. By using AniTrack, you agree to respect community guidelines, refrain from abusive behavior, and protect your login credentials.',
              ),
            ),
            const Divider(height: 1, thickness: 0.5),
            ListTile(
              leading: const Icon(Symbols.license),
              title: Text(l10n.systemLicenses),
              subtitle: Text(l10n.systemLicensesSub),
              trailing: const Icon(Symbols.chevron_right),
              onTap: () => showLicensePage(
                context: context,
                applicationName: AppConstants.appName,
                applicationVersion: 'v${AppConstants.appVersion}',
              ),
            ),
            const Divider(height: 1, thickness: 0.5),
            ListTile(
              leading: const Icon(Symbols.info),
              title: Text(l10n.systemAboutTitle),
              subtitle: const Text('v1.0.0 · Material Design 3 · Google Sans Flex'),
              trailing: const Icon(Symbols.chevron_right),
              onTap: () {
                showAboutDialog(
                  context: context,
                  applicationName: AppConstants.appName,
                  applicationVersion: 'v${AppConstants.appVersion}',
                  applicationIcon: Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: colorScheme.primary,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Center(
                      child: Icon(Symbols.movie, color: Colors.white, size: 28),
                    ),
                  ),
                  children: [
                    const SizedBox(height: 12),
                    const Text(
                      'AniTrack is an anime watchlist platform built with Flutter, FastAPI, and high-performance cloud services.',
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Engineered with offline-first Hive caching, infinite scroll pagination, fluid animations, and multilingual voice cast support.',
                    ),
                  ],
                );
              },
            ),
          ],
        ),
      ],
    );
  }
}
