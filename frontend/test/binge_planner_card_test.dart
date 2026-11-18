import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:anitrack/core/theme/app_theme.dart';
import 'package:anitrack/features/anime_detail/models/anime_detail_model.dart';
import 'package:anitrack/features/anime_detail/widgets/binge_planner_card.dart';

void main() {
  Future<void> pumpCard(WidgetTester tester, {required int? duration}) async {
    final anime = AnimeDetailModel(
      id: 101,
      titleRomaji: 'Jujutsu Kaisen PV',
      format: 'ONA',
      episodes: 3,
      duration: duration,
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: SizedBox(
              width: 260,
              child: BingePlannerCard(anime: anime),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('BingePlannerCard renders short-duration PVs without clamp error',
      (tester) async {
    await pumpCard(tester, duration: 2);
    expect(find.byType(ErrorWidget), findsNothing);
    expect(find.text('Binge Planner & Schedule'), findsOneWidget);
    expect(find.textContaining('3 episodes left'), findsOneWidget);
    expect(find.textContaining('6m net watch time'), findsOneWidget);

    await pumpCard(tester, duration: 1);
    expect(find.byType(ErrorWidget), findsNothing);
    expect(find.textContaining('3m net watch time'), findsOneWidget);

    await pumpCard(tester, duration: 0);
    expect(find.byType(ErrorWidget), findsNothing);
    expect(find.text('Binge Planner & Schedule'), findsOneWidget);
  });

  testWidgets('BingePlannerCard subtracts OP/ED skip for standard 24-min episodes',
      (tester) async {
    await pumpCard(tester, duration: 24);
    expect(find.byType(ErrorWidget), findsNothing);
    expect(find.textContaining('1h 3m net watch time'), findsOneWidget);
  });
}
