import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:anitrack/features/discover/providers/discover_providers.dart';
import 'package:anitrack/shared/widgets/glass_container.dart';

void main() {
  test('DiscoverBundleData parses bundled cold-start sections cleanly', () {
    final bundle = DiscoverBundleData.fromJson({
      'featured': [
        {
          'id': 1,
          'title': 'Frieren',
          'category': 'TRENDING',
          'badge_label': 'TOP',
        },
      ],
      'trending': [
        {'id': 10, 'title_romaji': 'Frieren'},
      ],
      'seasonal': [],
      'action': [
        {'id': 11, 'title_romaji': 'Attack on Titan'},
      ],
      'romance': [],
      'slice_of_life': [],
      'psychological': [],
      'sci_fi': [],
      'top_rated': [
        {'id': 12, 'title_romaji': 'Fullmetal Alchemist'},
      ],
    });

    expect(bundle.featured.length, 1);
    expect(bundle.featured.first.title, 'Frieren');
    expect(bundle.trending.single.titleRomaji, 'Frieren');
    expect(bundle.action.single.titleRomaji, 'Attack on Titan');
    expect(bundle.topRated.single.titleRomaji, 'Fullmetal Alchemist');
  });

  testWidgets('GlassContainer and GlassCard skip BackdropFilter when blur is disabled',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              GlassContainer(
                enableBlur: false,
                child: Text('NoBlurContainer'),
              ),
              GlassCard(
                child: Text('DefaultCard'),
              ),
            ],
          ),
        ),
      ),
    );

    expect(find.text('NoBlurContainer'), findsOneWidget);
    expect(find.text('DefaultCard'), findsOneWidget);
    expect(find.byType(BackdropFilter), findsNothing);
  });
}
