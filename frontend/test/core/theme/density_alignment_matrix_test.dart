import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/theme/app_theme.dart';
import 'package:anitrack/shared/design_system/design_system.dart';

ThemeData _themeWithDensity(String mode) {
  return AppTheme.darkTheme(densityMode: mode);
}

void main() {
  test('AniDensityTokens scales vertical rhythm while bounding horizontal control width', () {
    final c = AniDensityTokens.resolve('compact');
    final m = AniDensityTokens.resolve('comfortable');
    final s = AniDensityTokens.resolve('spacious');

    // Vertical spacing strictly ascends across all 3 options
    expect(c.sm, lessThan(m.sm));
    expect(m.sm, lessThan(s.sm));
    expect(c.md, lessThan(m.md));
    expect(m.md, lessThan(s.md));
    expect(c.cardPad, lessThan(m.cardPad));
    expect(m.cardPad, lessThan(s.cardPad));
    expect(c.controlHeightMd, lessThan(m.controlHeightMd));
    expect(m.controlHeightMd, lessThan(s.controlHeightMd));
    expect(c.navItemHeight, lessThan(m.navItemHeight));
    expect(m.navItemHeight, lessThan(s.navItemHeight));

    // Horizontal padding and button-row gaps stay bounded so rows never break
    expect(s.controlPadH - m.controlPadH, lessThanOrEqualTo(1.5));
    expect(s.buttonRowGap - m.buttonRowGap, lessThanOrEqualTo(1.5));
    expect(c.controlPadH, greaterThanOrEqualTo(9.0));
  });

  for (final mode in ['compact', 'comfortable', 'spacious']) {
    for (final size in [const Size(1280, 800), const Size(360, 800)]) {
      testWidgets(
        'Design system controls stay aligned on 1 line with zero overflow ($mode @ ${size.width.toInt()}x${size.height.toInt()})',
        (tester) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);

          await tester.pumpWidget(
            MaterialApp(
              theme: _themeWithDensity(mode),
              home: Scaffold(
                body: Builder(
                  builder: (context) {
                    final sp = context.aniSpacing;
                    return Padding(
                      padding: sp.pagePadding,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: AniButton.primary(
                                  key: const Key('btn_primary'),
                                  label: 'Watch Now',
                                  icon: Symbols.play_arrow,
                                  onPressed: () {},
                                ),
                              ),
                              SizedBox(width: sp.buttonRowGap),
                              Expanded(
                                child: AniButton.outline(
                                  key: const Key('btn_outline'),
                                  label: 'Add List',
                                  icon: Symbols.bookmark,
                                  onPressed: () {},
                                ),
                              ),
                              SizedBox(width: sp.buttonRowGap),
                              Expanded(
                                child: AniButton.tonal(
                                  key: const Key('btn_tonal'),
                                  label: 'Share',
                                  icon: Symbols.share,
                                  onPressed: () {},
                                ),
                              ),
                            ],
                          ),
                          SizedBox(height: sp.md),
                          Row(
                            children: [
                              AniFilterChip(
                                label: 'Trending',
                                isSelected: true,
                                onTap: () {},
                              ),
                              SizedBox(width: sp.buttonRowGap),
                              AniFilterChip(
                                label: 'Upcoming',
                                isSelected: false,
                                onTap: () {},
                              ),
                            ],
                          ),
                          SizedBox(height: sp.md),
                          AniTextField(
                            hintText: 'Search anime...',
                            prefixIcon: Symbols.search,
                          ),
                          SizedBox(height: sp.md),
                          AniDropdown<String>(
                            value: 'a',
                            width: double.infinity,
                            items: const [
                              AniDropdownItem(value: 'a', label: 'Most Anticipated'),
                              AniDropdownItem(value: 'b', label: 'Earliest Release'),
                            ],
                            onChanged: (_) {},
                          ),
                          SizedBox(height: sp.md),
                          AniNavCard(
                            icon: Symbols.explore,
                            title: 'Discover',
                            isSelected: true,
                            onTap: () {},
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
          );
          await tester.pump();

          // All 3 sibling action buttons must stay aligned on the exact same Y row
          final y1 = tester.getCenter(find.byKey(const Key('btn_primary'))).dy;
          final y2 = tester.getCenter(find.byKey(const Key('btn_outline'))).dy;
          final y3 = tester.getCenter(find.byKey(const Key('btn_tonal'))).dy;
          expect((y1 - y2).abs(), lessThan(0.5));
          expect((y2 - y3).abs(), lessThan(0.5));

          // Verify zero text widgets inside buttons/chips wrapped vertically past single line
          final watchText = tester.widget<Text>(find.text('Watch Now'));
          expect(watchText.maxLines, 1);
          expect(watchText.softWrap, isFalse);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}
