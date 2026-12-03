import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:anitrack/core/constants/app_spacing.dart';
import 'package:anitrack/core/theme/app_colors.dart';
import 'package:anitrack/core/theme/app_theme.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/glass_container.dart';

void main() {
  test('AppDimensions unified control scale matches cross-platform 32/36/42 spec', () {
    expect(AppDimensions.controlSm, 32.0);
    expect(AppDimensions.controlMd, 36.0);
    expect(AppDimensions.controlLg, 42.0);
    expect(AppDimensions.chipHeight, 28.0);
    expect(AppSpacing.xl, 24.0);
  });

  testWidgets('AniButton.destructive renders semantic error fill & standard heights', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(useMaterial3: true),
        home: Scaffold(
          body: Row(
            children: [
              AniButton.destructive(
                key: const Key('destructive-sm'),
                size: AniButtonSize.small,
                label: 'Revoke',
                onPressed: () {},
              ),
              const SizedBox(width: AppSpacing.sm),
              AniButton.destructive(
                key: const Key('destructive-md'),
                label: 'Delete Account',
                onPressed: () {},
              ),
              const SizedBox(width: AppSpacing.sm),
              AniButton.destructive(
                key: const Key('destructive-lg'),
                size: AniButtonSize.large,
                label: 'Confirm Purge',
                onPressed: () {},
              ),
            ],
          ),
        ),
      ),
    );

    expect(
      tester.getSize(find.byKey(const Key('destructive-sm'))).height,
      AppDimensions.controlSm,
    );
    expect(
      tester.getSize(find.byKey(const Key('destructive-md'))).height,
      AppDimensions.controlMd,
    );
    expect(
      tester.getSize(find.byKey(const Key('destructive-lg'))).height,
      AppDimensions.controlLg,
    );
  });

  testWidgets('GlassContainer inside GlassContainer automatically flattens to nested tier', (
    tester,
  ) async {
    bool outerInsideGlass = false;
    bool innerInsideGlass = false;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme(
          preset: AppColors.themePresets.first,
          glassmorphismEnabled: true,
        ),
        home: Scaffold(
          body: GlassContainer(
            enableBlur: false,
            child: Builder(
              builder: (outerCtx) {
                outerInsideGlass = GlassSurfaceScope.isInsideGlass(outerCtx);
                return GlassContainer(
                  child: Builder(
                    builder: (innerCtx) {
                      innerInsideGlass = GlassSurfaceScope.isInsideGlass(innerCtx);
                      return const Text('Nested Content');
                    },
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );

    expect(outerInsideGlass, isTrue);
    expect(innerInsideGlass, isTrue);
    expect(find.text('Nested Content'), findsOneWidget);
  });
}
