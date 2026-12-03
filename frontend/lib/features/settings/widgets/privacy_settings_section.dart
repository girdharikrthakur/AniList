import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/errors/app_error_handler.dart';
import 'package:anitrack/core/l10n/anime_l10n_mapper.dart';
import 'package:anitrack/core/l10n/app_locale.dart';
import 'package:anitrack/core/providers/analytics_provider.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/core/providers/user_preferences_provider.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/profile/providers/taste_dna_provider.dart';
import 'package:anitrack/features/profile/widgets/user_behavior_insights_sheet.dart';
import 'package:anitrack/shared/design_system/design_system.dart';

class PrivacySettingsSection extends ConsumerWidget {
  const PrivacySettingsSection({super.key});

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

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final colorScheme = Theme.of(context).colorScheme;
    final prefs = ref.watch(userPreferencesProvider);
    final currentUser = ref.watch(currentUserProvider);
    final isAuthenticated = currentUser != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildCard(
          context,
          children: [
            SwitchListTile(
              secondary: const Icon(Symbols.insights),
              title: Text(l10n.privacyLearningTitle),
              subtitle: Text(l10n.privacyLearningSub),
              value: prefs.analyticsEnabled,
              onChanged: (val) {
                ref.read(userPreferencesProvider.notifier).setAnalyticsEnabled(val);
                InAppNotification.info(
                  context,
                  val
                      ? l10n.privacyLearningEnabledToast
                      : l10n.privacyLearningPausedToast,
                );
              },
            ),
            if (isAuthenticated) ...[
              const Divider(height: 1, thickness: 0.5),
              Consumer(
                builder: (context, ref, _) {
                  final insights = ref.watch(myBehaviorInsightsProvider).valueOrNull;
                  final genreNames = insights?.topGenres
                          .take(3)
                          .map((g) => AnimeL10nMapper.genre(l10n, g.name))
                          .join(', ') ??
                      '';
                  return ListTile(
                    leading: const Icon(Symbols.query_stats),
                    title: Text(l10n.privacyTasteInsightsTitle),
                    subtitle: Text(
                      insights == null || insights.totalEvents == 0
                          ? l10n.privacyTasteInsightsEmpty
                          : '${l10n.privacyTasteInsightsSummary(insights.totalEvents, insights.estimatedTasteArchetype)}'
                              '${genreNames.isNotEmpty ? '\n${l10n.privacyTopLearned(genreNames)}' : ''}',
                    ),
                    isThreeLine: insights != null && genreNames.isNotEmpty,
                    trailing: const Icon(Symbols.chevron_right),
                    onTap: () => UserBehaviorInsightsSheet.show(context),
                  );
                },
              ),
              const Divider(height: 1, thickness: 0.5),
              ListTile(
                leading: Icon(Symbols.delete_history, color: colorScheme.error),
                title: Text(l10n.privacyClearHistoryTitle),
                subtitle: Text(l10n.privacyClearHistorySub),
                trailing: const Icon(Symbols.chevron_right),
                onTap: () async {
                  final confirmed = await AniDialog.confirm(
                    context: context,
                    icon: Symbols.delete_history,
                    title: l10n.privacyClearHistoryDialogTitle,
                    message: l10n.privacyClearHistoryDialogMsg,
                    confirmLabel: l10n.privacyClearHistoryConfirm,
                    isDestructive: true,
                  );
                  if (!confirmed || !context.mounted) return;
                  try {
                    await ref.read(dioProvider).delete('/analytics/me/history');
                    ref.read(analyticsServiceProvider).setAnalyticsEnabled(prefs.analyticsEnabled);
                    ref.invalidate(myBehaviorInsightsProvider);
                    ref.invalidate(personalizedRecommendationsProvider);
                    ref.read(tasteDnaRevisionProvider.notifier).state++;
                    if (context.mounted) {
                      InAppNotification.success(context, l10n.privacyClearHistorySuccess);
                    }
                  } catch (e) {
                    if (context.mounted) {
                      AniToast.error(
                        context,
                        AppErrorFormatter.friendlyMessage(e, fallbackSubject: 'behavior history'),
                      );
                    }
                  }
                },
              ),
              const Divider(height: 1, thickness: 0.5),
              ListTile(
                leading: Icon(Symbols.person_remove, color: colorScheme.error),
                title: Text(l10n.privacyDeleteAccountTitle, style: TextStyle(color: colorScheme.error)),
                subtitle: Text(l10n.privacyDeleteAccountSub),
                trailing: const Icon(Symbols.chevron_right),
                onTap: () async {
                  final confirmed = await AniDialog.confirm(
                    context: context,
                    icon: Symbols.warning,
                    title: l10n.privacyDeleteConfirmTitle,
                    message: l10n.privacyDeleteConfirmMsg,
                    confirmLabel: l10n.privacyDeleteConfirmBtn,
                    isDestructive: true,
                  );
                  if (!confirmed || !context.mounted) return;
                  try {
                    await ref.read(dioProvider).delete('/auth/me');
                    await ref.read(authStateProvider.notifier).logout();
                    if (context.mounted) {
                      AniToast.success(context, l10n.privacyDeleteSuccess);
                      context.go(AppRoutes.login);
                    }
                  } catch (e) {
                    if (context.mounted) {
                      AniToast.error(
                        context,
                        AppErrorFormatter.friendlyMessage(e, fallbackSubject: 'account deletion'),
                      );
                    }
                  }
                },
              ),
            ],
          ],
        ),
      ],
    );
  }
}
