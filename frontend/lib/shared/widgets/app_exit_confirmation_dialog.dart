import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/shared/design_system/design_system.dart';

enum AppExitChoice {
  stay,
  background,
  exit,
}

/// Shows a confirmation dialog before closing or backgrounding the app
/// so users do not accidentally exit mid-session.
Future<AppExitChoice?> showAppExitConfirmationDialog(
  BuildContext context, {
  bool showMinimizeOption = false,
}) {
  return AniDialog.show<AppExitChoice>(
    context: context,
    icon: Symbols.power_settings_new,
    title: 'Exit AniTrack?',
    maxWidth: 420,
    barrierDismissible: true,
    actionsBuilder: (dCtx) => [
      AniButton.ghost(
        key: const Key('exit_confirm_stay_btn'),
        label: 'Stay',
        onPressed: () => AniDialog.pop(dCtx, AppExitChoice.stay),
      ),
      if (showMinimizeOption)
        AniButton.outline(
          key: const Key('exit_confirm_background_btn'),
          icon: Symbols.minimize,
          label: 'Background',
          onPressed: () => AniDialog.pop(dCtx, AppExitChoice.background),
        ),
      AniButton.destructive(
        key: const Key('exit_confirm_exit_btn'),
        icon: Symbols.power_settings_new,
        label: 'Exit App',
        onPressed: () => AniDialog.pop(dCtx, AppExitChoice.exit),
      ),
    ],
    child: const Text(
      'Are you sure you want to close AniTrack? Any unsaved drafts or active watch party rooms may pause.',
    ),
  );
}
