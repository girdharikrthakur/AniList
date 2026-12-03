import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hive/hive.dart';
import 'package:anitrack/core/constants/app_constants.dart';
import 'package:anitrack/core/l10n/anime_l10n_mapper.dart';
import 'package:anitrack/core/l10n/anime_search_matcher.dart';
import 'package:anitrack/core/l10n/app_locale.dart';
import 'package:anitrack/core/l10n/app_locale_provider.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/core/providers/storage_provider.dart';
import 'package:anitrack/core/providers/user_preferences_provider.dart';
import 'package:anitrack/core/services/data_cache_service.dart';
import 'package:anitrack/features/auth/models/user_model.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/settings/widgets/appearance_settings_section.dart';
import 'package:anitrack/l10n/generated/app_localizations.dart';
import 'package:anitrack/shared/models/anime_model.dart';
import 'package:anitrack/shared/widgets/anime_card.dart';

class _LegacyPrefsAdapter implements HttpClientAdapter {
  int patchCount = 0;
  int getPrefsCount = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (options.method == 'PATCH' && options.path.contains('/auth/preferences')) {
      patchCount += 1;
    } else if (options.method == 'GET' && options.path.contains('/auth/preferences')) {
      getPrefsCount += 1;
    }
    final payload = jsonEncode({
      'preferences': {
        'theme_mode': 'dark',
        'theme_preset_id': 'amber',
        'oled_mode': false,
        'font_family_id': 'google_sans',
        'title_language': 'Romaji',
      },
      'updated_at': DateTime.now()
          .toUtc()
          .add(const Duration(seconds: 5))
          .toIso8601String(),
    });
    return ResponseBody.fromString(
      payload,
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

class _SeededAuthNotifier extends AuthStateNotifier {
  _SeededAuthNotifier(UserModel user)
      : super(
          Dio(),
          TokenStorage(const FlutterSecureStorage()),
          DataCacheService(),
        ) {
    state = Authenticated(user: user, accessToken: 'test-token');
  }

  @override
  Future<void> checkAuthStatus() async {}
}

void main() {
  group('AppLocale utilities', () {
    test('parseAppLocaleCode normalizes supported and legacy tags safely', () {
      expect(parseAppLocaleCode(null), kSystemAppLocaleCode);
      expect(parseAppLocaleCode(''), kSystemAppLocaleCode);
      expect(parseAppLocaleCode('system'), kSystemAppLocaleCode);
      expect(parseAppLocaleCode('en'), 'en');
      expect(parseAppLocaleCode('ja'), 'ja');
      expect(parseAppLocaleCode('es'), 'es');
      expect(parseAppLocaleCode('pt'), 'pt_BR');
      expect(parseAppLocaleCode('pt-BR'), 'pt_BR');
      expect(parseAppLocaleCode('pt_BR'), 'pt_BR');
      expect(parseAppLocaleCode('fr'), 'fr');
      expect(parseAppLocaleCode('hi'), 'hi');
      expect(parseAppLocaleCode('xx_INVALID'), kSystemAppLocaleCode);
    });

    test('resolveFlutterLocale returns null for system and Locale for explicit tags', () {
      expect(resolveFlutterLocale('system'), isNull);
      expect(resolveFlutterLocale('ja'), const Locale('ja'));
      expect(resolveFlutterLocale('pt_BR'), const Locale('pt', 'BR'));
    });

    test('resolveAcceptLanguageTag respects explicit preference over OS locale', () {
      expect(
        resolveAcceptLanguageTag('ja', const Locale('en', 'US')),
        'ja',
      );
      expect(
        resolveAcceptLanguageTag('pt_BR', const Locale('en', 'US')),
        'pt-BR',
      );
      expect(
        resolveAcceptLanguageTag('system', const Locale('hi', 'IN')),
        'hi',
      );
      expect(
        resolveAcceptLanguageTag('system', const Locale('pt', 'PT')),
        'pt-BR',
      );
      expect(
        resolveAcceptLanguageTag('system', const Locale('de', 'DE')),
        'en',
      );
    });
  });

  group('Tier 1 AppLocalizations & AnimeL10nMapper', () {
    test('all Tier 1 locales load and format plurals and taxonomies', () {
      for (final opt in kAppLocaleOptions) {
        final l10n = lookupAppLocalizations(opt.locale);
        expect(l10n.appTitle, 'AniTrack');
        expect(l10n.navDiscover.isNotEmpty, isTrue);
        expect(l10n.settingsTitle.isNotEmpty, isTrue);
        expect(l10n.episodeCount(1).contains('1'), isTrue);
        expect(l10n.episodeCount(28).contains('28'), isTrue);
        expect(l10n.settingsSummaryActivityRunning(1).contains('1'), isTrue);
        expect(l10n.settingsSummaryActivityRunning(3).contains('3'), isTrue);

        expect(AnimeL10nMapper.airingStatus(l10n, 'RELEASING').isNotEmpty, isTrue);
        expect(AnimeL10nMapper.format(l10n, 'MOVIE').isNotEmpty, isTrue);
        expect(AnimeL10nMapper.season(l10n, 'WINTER').isNotEmpty, isTrue);
        expect(AnimeL10nMapper.watchlistStatus(l10n, 'watching').isNotEmpty, isTrue);
        expect(AnimeL10nMapper.genre(l10n, 'Sci-Fi').isNotEmpty, isTrue);

        expect(l10n.privacyDeleteAccountTitle.isNotEmpty, isTrue);
        expect(l10n.compareMatrixTitle.isNotEmpty, isTrue);
        expect(l10n.episodeNoteSave.isNotEmpty, isTrue);
        expect(l10n.reportCategoryLabel.isNotEmpty, isTrue);
        expect(l10n.communityTournamentsTitle.isNotEmpty, isTrue);
      }

      final ja = lookupAppLocalizations(const Locale('ja'));
      expect(ja.navDiscover, '発見');
      expect(AnimeL10nMapper.genre(ja, 'Fantasy'), 'ファンタジー');

      final hi = lookupAppLocalizations(const Locale('hi'));
      expect(hi.settingsTitle, 'सेटिंग्स');
      expect(AnimeL10nMapper.watchlistStatus(hi, 'completed'), 'पूर्ण');

      final ptBr = lookupAppLocalizations(const Locale('pt', 'BR'));
      expect(ptBr.navMyList, 'Minha lista');

      final en = lookupAppLocalizations(const Locale('en'));
      expect(AnimeL10nMapper.genre(en, 'CustomTag'), 'CustomTag');
    });
  });

  group('UserPreferences appLocale serialization', () {
    test('round-trips app_locale independently of title_language', () {
      final prefs = const UserPreferences().copyWith(
        appLocale: 'ja',
        titleLanguage: 'Romaji',
      );
      final apiMap = prefs.toApiMap();
      expect(apiMap['app_locale'], 'ja');
      expect(apiMap['title_language'], 'Romaji');

      final restored = UserPreferences.fromMap(apiMap);
      expect(restored.appLocale, 'ja');
      expect(restored.titleLanguage, 'Romaji');
    });

    test('authenticated appLocale is preserved even if server omits app_locale', () async {
      final adapter = _LegacyPrefsAdapter();
      final legacyDio = Dio()
        ..httpClientAdapter = adapter
        ..transformer = SyncTransformer();
      const testUser = UserModel(
        id: 1,
        email: 'prefs@anitrack.com',
        username: 'prefs_user',
        role: 'user',
        isVerified: true,
      );

      final container = ProviderContainer(
        overrides: [
          dioProvider.overrideWithValue(legacyDio),
          authStateProvider.overrideWith(
            (ref) => _SeededAuthNotifier(testUser),
          ),
        ],
      );
      addTearDown(container.dispose);

      container.read(appLocaleProvider.notifier).setLocaleCode('ja');
      expect(container.read(appLocaleProvider), const Locale('ja'));

      // Wait past the 450ms debounce so _pushToServer completes against _LegacyPrefsAdapter
      await Future<void>.delayed(const Duration(milliseconds: 700));

      expect(adapter.patchCount, greaterThanOrEqualTo(1));
      expect(container.read(userPreferencesProvider).appLocale, 'ja');
      expect(container.read(appLocaleProvider), const Locale('ja'));

      // Verify subsequent GET sync adoption also preserves appLocale when omitted
      await container.read(userPreferencesProvider.notifier).syncWithServer();
      expect(adapter.getPrefsCount, greaterThanOrEqualTo(1));
      expect(container.read(userPreferencesProvider).appLocale, 'ja');
      expect(container.read(appLocaleProvider), const Locale('ja'));
    });
  });

  group('Localization Widget Tests', () {
    late Directory tempDir;

    setUpAll(() async {
      GoogleFonts.config.allowRuntimeFetching = false;
      FlutterSecureStorage.setMockInitialValues({});
      tempDir = await Directory.systemTemp.createTemp('l10n_widget_test_');
      Hive.init(tempDir.path);
      await Hive.openBox(AppConstants.settingsBoxName);
    });

    tearDownAll(() {
      try {
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
      } catch (_) {}
    });

    testWidgets('AppearanceSettingsSection switches app locale live via provider',
        (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          child: Consumer(
            builder: (context, ref, _) {
              final locale = ref.watch(appLocaleProvider);
              return MaterialApp(
                locale: locale,
                localizationsDelegates: AppLocalizations.localizationsDelegates,
                supportedLocales: AppLocalizations.supportedLocales,
                home: const Scaffold(
                  body: SingleChildScrollView(
                    child: AppearanceSettingsSection(),
                  ),
                ),
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('App Language'), findsOneWidget);

      await tester.ensureVisible(find.text('App Language'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('App Language'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('日本語'));
      await tester.pumpAndSettle();

      expect(find.text('アプリの表示言語'), findsOneWidget);
      expect(find.text('テーマモード'), findsOneWidget);
    });

    testWidgets('AnimeCard renders localized format, genre, and episode badge across Tier 1 locales',
        (tester) async {
      const sampleAnime = AnimeModel(
        id: 1,
        titleRomaji: 'Sousou no Frieren',
        titleEnglish: 'Frieren: Beyond Journey\'s End',
        format: 'MOVIE',
        episodes: 28,
        seasonYear: 2023,
        genres: ['Fantasy'],
      );

      await tester.pumpWidget(
        const MaterialApp(
          locale: Locale('fr'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 160,
                child: AnimeCard(anime: sampleAnime),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Film'), findsOneWidget);
      expect(find.text('28 ép.'), findsOneWidget);
      expect(find.text('2023 • Fantaisie'), findsOneWidget);
    });
  });

  group('AnimeSearchMatcher', () {
    test('resolves typos and Tier 1 localized genres to canonical genres', () {
      expect(AnimeSearchMatcher.resolveGenreQuery('advanture'), 'Adventure');
      expect(AnimeSearchMatcher.resolveGenreQuery('ファンタジー'), 'Fantasy');
      expect(AnimeSearchMatcher.resolveGenreQuery('aventura'), 'Adventure');
      expect(AnimeSearchMatcher.resolveGenreQuery('रोमांस'), 'Romance');
      expect(AnimeSearchMatcher.resolveGenreQuery('fantaisie'), 'Fantasy');
    });

    test('matchesQuickIndex matches genres, localized genres, and fuzzy titles', () {
      const frieren = AnimeModel(
        id: 1,
        titleRomaji: 'Sousou no Frieren',
        titleEnglish: 'Frieren: Beyond Journey\'s End',
        genres: ['Adventure', 'Drama', 'Fantasy'],
      );

      final genreResolved = AnimeSearchMatcher.resolveGenreQuery('advanture');
      expect(
        AnimeSearchMatcher.matchesQuickIndex(
          frieren,
          'advanture',
          resolvedGenre: genreResolved,
        ),
        isTrue,
      );

      final jaResolved = AnimeSearchMatcher.resolveGenreQuery('ファンタジー');
      expect(
        AnimeSearchMatcher.matchesQuickIndex(
          frieren,
          'ファンタジー',
          resolvedGenre: jaResolved,
        ),
        isTrue,
      );

      expect(
        AnimeSearchMatcher.matchesQuickIndex(
          frieren,
          'Frieran',
          allowFuzzyTitle: true,
        ),
        isTrue,
      );

      const steinsGate = AnimeModel(
        id: 2,
        titleRomaji: 'Steins;Gate',
        titleEnglish: 'Steins;Gate',
        genres: ['Drama', 'Sci-Fi', 'Thriller'],
      );
      expect(
        AnimeSearchMatcher.matchesQuickIndex(steinsGate, 'f'),
        isFalse,
      );
      expect(
        AnimeSearchMatcher.matchesQuickIndex(steinsGate, 'fi'),
        isFalse,
      );
      expect(
        AnimeSearchMatcher.matchesQuickIndex(steinsGate, 'sci'),
        isTrue,
      );
    });
  });
}
