import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:anitrack/core/providers/user_preferences_provider.dart';
import 'package:anitrack/core/theme/app_theme.dart';
import 'package:anitrack/features/community/models/community_models.dart';
import 'package:anitrack/features/community/providers/community_provider.dart';
import 'package:anitrack/features/community/widgets/chat_media_attachment_sheet.dart';

class _FakeCommunityActionsNotifier extends CommunityActionsNotifier {
  final GifSearchResultModel response;

  _FakeCommunityActionsNotifier(Ref ref, this.response) : super(Dio(), ref);

  @override
  Future<List<Map<String, dynamic>>> fetchMediaLibrary({String? kind}) async =>
      const [];

  @override
  Future<GifSearchResultModel> searchGifs({
    String query = '',
    int page = 1,
    int limit = 24,
  }) async =>
      response;
}

void main() {
  test('AniCornerRadii provides 5 strictly ascending presets', () {
    expect(UserPreferences.validCornerStyles, {
      'sharp',
      'subtle',
      'standard',
      'soft',
      'pill',
    });

    final sharp = AniCornerRadii.resolve('sharp');
    final subtle = AniCornerRadii.resolve('subtle');
    final standard = AniCornerRadii.resolve('standard');
    final soft = AniCornerRadii.resolve('soft');
    final pill = AniCornerRadii.resolve('pill');

    expect(sharp.card, lessThan(subtle.card));
    expect(subtle.card, lessThan(standard.card));
    expect(standard.card, lessThan(soft.card));
    expect(soft.card, lessThan(pill.card));

    expect(sharp.chip, lessThan(subtle.chip));
    expect(subtle.chip, lessThan(standard.chip));
    expect(standard.chip, lessThan(soft.chip));
    expect(soft.chip, lessThan(pill.chip));
  });

  testWidgets('ChatMediaAttachmentSheet shows unconfigured banner when no GIF key exists',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          communityActionsProvider.overrideWith(
            (ref) => _FakeCommunityActionsNotifier(
              ref,
              const GifSearchResultModel(
                configured: false,
                provider: 'klipy',
                items: [],
                message: 'Add a KLIPY API key in Admin Settings.',
              ),
            ),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme(),
          home: Scaffold(
            body: Consumer(
              builder: (context, ref, _) => ElevatedButton(
                onPressed: () =>
                    ChatMediaAttachmentSheet.pickGifOrImage(context, ref),
                child: const Text('Open Picker'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open Picker'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byKey(const Key('gif_picker_tab_search')), findsOneWidget);
    expect(find.byKey(const Key('gif_picker_tab_upload')), findsOneWidget);
    expect(find.byKey(const Key('gif_picker_unconfigured_banner')), findsOneWidget);
    expect(find.text('Add a KLIPY API key in Admin Settings.'), findsOneWidget);

    await tester.tap(find.byKey(const Key('gif_picker_tab_upload')));
    await tester.pump();
    expect(find.text('Upload GIF / Image from Device'), findsOneWidget);
    expect(find.text('Attach URL'), findsOneWidget);
  });
}
