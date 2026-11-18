import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/features/discover/widgets/top_three_podium.dart';
import 'package:anitrack/features/discover/providers/discover_providers.dart';
import 'package:anitrack/shared/models/anime_model.dart';
import 'package:anitrack/main.dart';

class _OfflineTestAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    return Future<ResponseBody>.error(
      DioException.connectionError(requestOptions: options, reason: 'Offline test'),
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  testWidgets('AniTrackApp loads shell with discover screen and navigation',
      (WidgetTester tester) async {
    final testDio = Dio()..httpClientAdapter = _OfflineTestAdapter();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          dioProvider.overrideWithValue(testDio),
          topByYearProvider.overrideWith((ref, era) => Future.value([])),
          discoverBundleProvider.overrideWith((ref) => Future.value(const DiscoverBundleData(
            featured: [],
            trending: [
              AnimeModel(id: 1, titleRomaji: 'Frieren', avgScore: 9.5),
            ],
            seasonal: [],
            action: [],
            romance: [],
            sliceOfLife: [],
            psychological: [],
            sciFi: [],
            topRated: [],
          ))),
        ],
        child: const AniTrackApp(),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(seconds: 2));

    // Initial load should show Discover
    expect(find.text('Trending Now'), findsOneWidget);

    // Navigation bar should have destination labels
    expect(find.text('Discover'), findsWidgets);
    expect(find.text('Search'), findsWidgets);
    expect(find.text('My List'), findsWidgets);
    expect(find.text('Profile'), findsWidgets);
  });
}
