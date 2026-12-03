import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:anitrack/shared/widgets/error_state.dart';

void main() {
  testWidgets(
    'NotFound error opens ReportIssueDialog as Data Correction without raw DioException',
    (tester) async {
      final err = DioException(
        requestOptions: RequestOptions(path: '/voice-actors/Pollun'),
        response: Response(
          requestOptions: RequestOptions(path: '/voice-actors/Pollun'),
          statusCode: 404,
          data: {'detail': "Voice actor 'Pollun' not found in database or catalog"},
        ),
        type: DioExceptionType.badResponse,
        message: "Voice actor 'Pollun' not found in database or catalog",
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: ErrorStateWidget.fromError(
                error: err,
                subject: 'voice actor',
                targetType: 'voice_actor',
                targetId: 'Pollun',
                targetTitle: 'Pollun',
                onRetry: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Voice Actor Unavailable'), findsOneWidget);
      expect(find.text('Report Missing Data'), findsOneWidget);
      expect(find.textContaining('DioException'), findsNothing);

      await tester.tap(find.text('Report Missing Data'));
      await tester.pumpAndSettle();

      expect(find.text('Report an Issue or Feedback'), findsOneWidget);
      expect(find.text('Data Correction'), findsOneWidget);
      expect(find.textContaining('Missing Voice Actor Unavailable: Pollun'), findsOneWidget);
      expect(find.textContaining('Requested item: Pollun'), findsOneWidget);
      expect(find.textContaining('DioException'), findsNothing);
    },
  );
}
