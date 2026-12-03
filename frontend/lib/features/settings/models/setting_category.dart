import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/l10n/generated/app_localizations.dart';

/// Supported setting categories for the two-level hierarchical settings architecture.
enum SettingCategory {
  account(
    id: 'account',
    title: 'Account & Security',
    icon: Symbols.manage_accounts,
  ),
  appearance(
    id: 'appearance',
    title: 'Appearance & Theme',
    icon: Symbols.palette,
  ),
  playback(
    id: 'playback',
    title: 'Streaming & Playback',
    icon: Symbols.play_circle,
  ),
  content(
    id: 'content',
    title: 'Content & Safety',
    icon: Symbols.shield,
  ),
  notifications(
    id: 'notifications',
    title: 'Notifications & Alerts',
    icon: Symbols.notifications,
  ),
  privacy(
    id: 'privacy',
    title: 'Viewing Insights & Privacy',
    icon: Symbols.psychology,
  ),
  storage(
    id: 'storage',
    title: 'Data, Storage & Backup',
    icon: Symbols.cloud_sync,
  ),
  activity(
    id: 'activity',
    title: 'Background Activity',
    icon: Symbols.sync,
  ),
  system(
    id: 'system',
    title: 'System & Information',
    icon: Symbols.info,
  );

  final String id;
  final String title;
  final IconData icon;

  const SettingCategory({
    required this.id,
    required this.title,
    required this.icon,
  });

  String localizedTitle(AppLocalizations l10n) => switch (this) {
        SettingCategory.account => l10n.settingsCatAccount,
        SettingCategory.appearance => l10n.settingsCatAppearance,
        SettingCategory.playback => l10n.settingsCatPlayback,
        SettingCategory.content => l10n.settingsCatContent,
        SettingCategory.notifications => 'Notifications & Alerts',
        SettingCategory.privacy => l10n.settingsCatPrivacy,
        SettingCategory.storage => l10n.settingsCatStorage,
        SettingCategory.activity => l10n.settingsCatActivity,
        SettingCategory.system => l10n.settingsCatSystem,
      };

  String localizedSubtitle(AppLocalizations l10n) => switch (this) {
        SettingCategory.account =>
          'Manage your Otaku profile, stats, session, and account security',
        SettingCategory.appearance =>
          'Personalize your visual experience, color palettes, and typography',
        SettingCategory.playback =>
          'Configure default streaming platforms and trailer behavior',
        SettingCategory.content =>
          'Control mature content filters and browsing safety preferences',
        SettingCategory.notifications =>
          'Manage watchlist alerts, interest picks, news updates, and OS popups',
        SettingCategory.privacy =>
          'Manage personalized taste learning and viewing insights telemetry',
        SettingCategory.storage =>
          'Control local cache, cloud sync, and JSON watchlist backups',
        SettingCategory.activity =>
          'Monitor background sync tasks and automated catalog jobs',
        SettingCategory.system =>
          'Inspect app version details, issue reporting, and open-source licenses',
      };

  static SettingCategory fromId(String? id) {
    if (id == null) return SettingCategory.appearance;
    return SettingCategory.values.firstWhere(
      (c) => c.id == id,
      orElse: () => SettingCategory.appearance,
    );
  }
}
