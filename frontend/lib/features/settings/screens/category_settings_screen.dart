import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_breakpoints.dart';
import 'package:anitrack/core/l10n/app_locale.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/features/settings/models/setting_category.dart';
import 'package:anitrack/features/settings/widgets/account_settings_section.dart';
import 'package:anitrack/features/settings/widgets/appearance_settings_section.dart';
import 'package:anitrack/features/settings/widgets/content_safety_settings_section.dart';
import 'package:anitrack/features/settings/widgets/notifications_settings_section.dart';
import 'package:anitrack/features/settings/widgets/playback_settings_section.dart';
import 'package:anitrack/features/settings/widgets/privacy_settings_section.dart';
import 'package:anitrack/features/settings/widgets/storage_settings_section.dart';
import 'package:anitrack/features/settings/widgets/system_about_settings_section.dart';
import 'package:anitrack/shared/widgets/activity_center_sheet.dart';

/// Shared builder returning the settings section body for [category].
Widget buildSettingCategoryContent(SettingCategory category) {
  return switch (category) {
    SettingCategory.account => const AccountSettingsSection(),
    SettingCategory.appearance => const AppearanceSettingsSection(),
    SettingCategory.playback => const PlaybackSettingsSection(),
    SettingCategory.content => const ContentSafetySettingsSection(),
    SettingCategory.notifications => const NotificationsSettingsSection(),
    SettingCategory.privacy => const PrivacySettingsSection(),
    SettingCategory.storage => const StorageSettingsSection(),
    SettingCategory.activity => const ActivityCenterSheet(isEmbedded: true),
    SettingCategory.system => const SystemAboutSettingsSection(),
  };
}

/// Level 2 screen displaying the dedicated configuration controls for a selected [SettingCategory].
class CategorySettingsScreen extends StatelessWidget {
  final SettingCategory category;

  const CategorySettingsScreen({
    super.key,
    required this.category,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final content = buildSettingCategoryContent(category);

    final l10n = context.l10n;
    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(category.localizedTitle(l10n)),
        leading: IconButton(
          icon: const Icon(Symbols.arrow_back),
          tooltip: l10n.back,
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go(AppRoutes.discover);
            }
          },
        ),
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: AppBreakpoints.maxContentWidth),
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            child: content,
          ),
        ),
      ),
    );
  }
}
