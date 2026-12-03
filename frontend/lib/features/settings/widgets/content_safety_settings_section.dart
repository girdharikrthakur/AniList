import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/l10n/app_locale.dart';
import 'package:anitrack/core/providers/user_preferences_provider.dart';
import 'package:anitrack/shared/design_system/design_system.dart';

class ContentSafetySettingsSection extends ConsumerWidget {
  const ContentSafetySettingsSection({super.key});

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
    final prefs = ref.watch(userPreferencesProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildCard(
          context,
          children: [
            SwitchListTile(
              secondary: const Icon(Symbols.no_adult_content),
              title: Text(l10n.contentFilter18PlusTitle),
              subtitle: Text(l10n.contentFilter18PlusSub),
              value: prefs.filter18Plus,
              onChanged: (val) {
                ref.read(userPreferencesProvider.notifier).setFilter18Plus(val);
                InAppNotification.info(
                  context,
                  val
                      ? l10n.contentFilter18PlusEnabledToast
                      : l10n.contentFilter18PlusDisabledToast,
                );
              },
            ),
          ],
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: AppSurfaces.panelDecoration(context, radius: 12),
          child: Row(
            children: [
              Icon(
                Symbols.shield_person,
                size: 22,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  l10n.contentSafeModeNotice,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
