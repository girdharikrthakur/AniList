import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:anitrack/core/theme/app_theme.dart';
import 'package:anitrack/features/anime_detail/models/voice_actor_model.dart';
import 'package:anitrack/features/anime_detail/providers/voice_actor_provider.dart';
import 'package:anitrack/features/anime_detail/screens/voice_actor_detail_screen.dart';

void main() {
  const sampleSocialLinks = <VoiceActorSocialLinkModel>[
    VoiceActorSocialLinkModel(site: 'AniList Profile', url: 'https://anilist.co/staff/95328', icon: 'globe'),
    VoiceActorSocialLinkModel(site: 'Twitter / X', url: 'https://x.com/actkatokichi', icon: 'twitter'),
    VoiceActorSocialLinkModel(site: 'Blog', url: 'https://ameblo.jp/actkatokichi-1972/', icon: 'article'),
    VoiceActorSocialLinkModel(site: 'Official Site', url: 'http://www.kenproduction.co.jp', icon: 'link'),
  ];

  const sampleRoles = <VoiceActorRoleItemModel>[
    VoiceActorRoleItemModel(
      animeId: 101,
      animeTitle: 'Overlord III',
      characterName: 'Demiurge',
    ),
    VoiceActorRoleItemModel(
      animeId: 102,
      animeTitle: 'Sword Art Online',
      characterName: 'Schmitt',
    ),
  ];

  group('VoiceActorDetailScreen — Granular Biography Formatting & View Presence', () {
    testWidgets('Voice actor with pure link bio (Masayuki Katou) OMITs Biography section completely', (tester) async {
      const vaWithPureLinkBio = VoiceActorDetailModel(
        id: 95328,
        nameFull: 'Masayuki Katou',
        nameNative: '加藤将之',
        language: 'Japanese',
        age: 54,
        dateOfBirth: '1972-09-23',
        hometown: 'Tokyo, Japan',
        favorites: 43,
        // Bio containing only external links
        bio: '[Profile](http://www.kenproduction.co.jp) | [Twitter](https://twitter.com/actkatokichi) | [Blog](https://ameblo.jp/actkatokichi)',
        socialLinks: sampleSocialLinks,
        roles: sampleRoles,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            voiceActorDetailProvider('Masayuki Katou').overrideWith((ref) async => vaWithPureLinkBio),
          ],
          child: MaterialApp(
            theme: AppTheme.darkTheme(),
            home: const VoiceActorDetailScreen(identifier: 'Masayuki Katou'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify Actor Header Info
      expect(find.text('Masayuki Katou'), findsWidgets);
      expect(find.text('加藤将之'), findsOneWidget);
      expect(find.text('54 yrs'), findsOneWidget);
      expect(find.text('Tokyo, Japan'), findsOneWidget);

      // Verify Social Chips are present
      expect(find.text('AniList Profile'), findsOneWidget);
      expect(find.text('Twitter / X'), findsOneWidget);
      expect(find.text('Blog'), findsOneWidget);
      expect(find.text('Official Site'), findsOneWidget);

      // Verify Biography card is COMPLETELY OMITTED (unmounted from view)
      expect(find.text('Biography'), findsNothing);
      expect(find.textContaining(r'$1'), findsNothing, reason: 'No literal \$1 artifacts should ever appear');

      // Verify Roles are rendered
      expect(find.text('Voiced Roles & Works (2)'), findsOneWidget);
      expect(find.text('Overlord III'), findsOneWidget);
      expect(find.text('Demiurge'), findsOneWidget);
    });

    testWidgets('Voice actor with mixed narrative bio (Satoshi Hino) renders clean text without \$1', (tester) async {
      const vaWithMixedBio = VoiceActorDetailModel(
        id: 95329,
        nameFull: 'Satoshi Hino',
        nameNative: '日野聡',
        language: 'Japanese',
        age: 48,
        bio: '''**Height:** 170 cm
**Skills:** English, kendo (1st dan)

[Blog](http://ameblo.jp/satoshi-hino) | [Profile](http://www.axl-one.com) | [Twitter](https://twitter.com/Hino_Satoshi_84)

Married to voice actress [Saki Nakajima](https://anilist.co/staff/95329/Saki-Nakajima). He has also voiced many non-anime roles.

**Non-anime roles:**
-Phainon (Honkai: Star Rail)
''',
        socialLinks: sampleSocialLinks,
        roles: sampleRoles,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            voiceActorDetailProvider('Satoshi Hino').overrideWith((ref) async => vaWithMixedBio),
          ],
          child: MaterialApp(
            theme: AppTheme.darkTheme(),
            home: const VoiceActorDetailScreen(identifier: 'Satoshi Hino'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Biography title MUST be present because real narrative text exists
      expect(find.text('Biography'), findsOneWidget);

      // Must NOT contain literal '$1'
      expect(find.textContaining(r'$1'), findsNothing);

      // Must contain resolved in-text name 'Saki Nakajima'
      expect(find.textContaining('Married to voice actress Saki Nakajima.'), findsOneWidget);

      // Must contain clean attributes
      expect(find.textContaining('Height: 170 cm'), findsOneWidget);
      expect(find.textContaining('Skills: English, kendo (1st dan)'), findsOneWidget);
      expect(find.textContaining('-Phainon (Honkai: Star Rail)'), findsOneWidget);

      // Must NOT contain redundant pipe link row
      expect(find.textContaining('Profile | Twitter'), findsNothing);
    });

    testWidgets('Voice actor with pure link header + non-anime roles (Hiroshi Shirokuma) strips link header cleanly', (tester) async {
      const vaWithRolesOnly = VoiceActorDetailModel(
        id: 95330,
        nameFull: 'Hiroshi Shirokuma',
        nameNative: '白熊寛嗣',
        language: 'Japanese',
        age: 47,
        bio: '''[Profile](http://pro-baobab.jp) | [Twitter](https://twitter.com/whitebear_info) | [Youtube](https://www.youtube.com/channel/123)

Non-anime roles:
- Munto in "Utawareru Mono" (Video Game)
- Wein in "Project Sylpheed" (Video Game)''',
        socialLinks: sampleSocialLinks,
        roles: sampleRoles,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            voiceActorDetailProvider('Hiroshi Shirokuma').overrideWith((ref) async => vaWithRolesOnly),
          ],
          child: MaterialApp(
            theme: AppTheme.darkTheme(),
            home: const VoiceActorDetailScreen(identifier: 'Hiroshi Shirokuma'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Biography title MUST be present because non-anime roles exist
      expect(find.text('Biography'), findsOneWidget);

      // Must NOT contain literal '$1' or '|'
      expect(find.textContaining(r'$1'), findsNothing);
      expect(find.textContaining(r"$'"), findsNothing);

      // Non-anime roles must be rendered cleanly
      expect(find.textContaining('Non-anime roles:'), findsOneWidget);
      expect(find.textContaining('Munto in "Utawareru Mono"'), findsOneWidget);
    });
  });
}
