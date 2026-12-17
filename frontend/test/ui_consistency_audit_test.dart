import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:anitrack/core/constants/app_spacing.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/anime_grid_delegate.dart';

void main() {
  group('UI/UX Consistency & Responsive Tokens', () {
    testWidgets('Medium AniTextField, AniDropdown, and AniButton share unified 36px control height',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Row(
              children: [
                const SizedBox(
                  width: 180,
                  child: AniTextField(hintText: 'Search'),
                ),
                AniDropdown<String>(
                  value: 'a',
                  items: const [AniDropdownItem(value: 'a', label: 'Alpha')],
                  onChanged: (_) {},
                ),
                AniButton.primary(
                  onPressed: () {},
                  label: 'Action',
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final fieldHeight = tester.getSize(find.byType(AniTextField)).height;
      final dropHeight = tester.getSize(find.byType(AniDropdown<String>)).height;
      final btnHeight = tester.getSize(find.byType(AniButton)).height;

      expect(fieldHeight, AppDimensions.controlMd);
      expect(dropHeight, AppDimensions.controlMd);
      expect(btnHeight, AppDimensions.controlMd);
    });

    testWidgets('AniFilterChip renders cleanly without overflow under 1.3x font scaling',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.3)),
            child: Scaffold(
              body: Wrap(
                spacing: AppSpacing.sm,
                children: [
                  AniFilterChip(
                    label: 'Action & Adventure',
                    count: 42,
                    isSelected: true,
                    onTap: () {},
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    test('AnimeGridDelegate.posterGrid adapts columns cleanly across 320..1600px widths', () {
      for (final width in [320.0, 360.0]) {
        final mobileDelegate = AnimeGridDelegate.posterGrid(
          maxWidth: width,
          textScale: 1.0,
        );
        expect(mobileDelegate.crossAxisCount, 3);
        expect(mobileDelegate.mainAxisExtent, greaterThan(150.0));
      }
      for (final width in [600.0, 800.0, 1024.0, 1280.0, 1600.0]) {
        final delegate = AnimeGridDelegate.posterGrid(
          maxWidth: width,
          textScale: 1.0,
        );
        expect(delegate.crossAxisCount, greaterThanOrEqualTo(3));
        expect(delegate.mainAxisExtent, greaterThan(195.0));
      }

      final w600 = AnimeGridDelegate.posterGrid(maxWidth: 600, textScale: 1.0);
      final w1600 = AnimeGridDelegate.posterGrid(maxWidth: 1600, textScale: 1.0);
      final w2200 = AnimeGridDelegate.posterGrid(maxWidth: 2200, textScale: 1.0);
      expect(w1600.crossAxisCount, greaterThan(w600.crossAxisCount));
      expect(w2200.crossAxisCount, greaterThan(w1600.crossAxisCount));

      final w2200Layout = AnimeGridDelegate.computeLayout(maxWidth: 2200);
      expect(w2200Layout.crossAxisCount, w2200.crossAxisCount);
      expect(w2200Layout.cardWidth, greaterThanOrEqualTo(114.0));
    });
  });
}
