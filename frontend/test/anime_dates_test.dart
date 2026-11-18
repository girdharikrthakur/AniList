import 'package:flutter_test/flutter_test.dart';
import 'package:anitrack/features/anime_detail/models/anime_detail_model.dart';
import 'package:anitrack/shared/models/anime_model.dart';

void main() {
  group('AnimeModel & AnimeDetailModel Date Telemetry Tests', () {
    test('releaseYearText correctly extracts season year or start date year', () {
      const animeWithSeason = AnimeModel(
        id: 1,
        titleRomaji: 'Dandadan',
        season: 'FALL',
        seasonYear: 2024,
        startDate: '2024-10-04',
        endDate: '2024-12-19',
        status: 'FINISHED',
      );
      expect(animeWithSeason.releaseYearText, equals('Fall 2024'));

      const animeWithYearOnly = AnimeModel(
        id: 2,
        titleRomaji: 'Cowboy Bebop Movie',
        seasonYear: 2001,
        startDate: '2001-09-01',
      );
      expect(animeWithYearOnly.releaseYearText, equals('2001'));

      const animeWithDateOnly = AnimeModel(
        id: 3,
        titleRomaji: 'Classic Anime',
        startDate: '1998-04-03',
      );
      expect(animeWithDateOnly.releaseYearText, equals('1998'));
    });

    test('premieredMonthText formats full date and month/year cleanly', () {
      const finishedAnime = AnimeModel(
        id: 11,
        titleRomaji: 'Dandadan',
        startDate: '2024-10-04',
        endDate: '2024-12-19',
        status: 'FINISHED',
      );
      expect(finishedAnime.premieredMonthText, equals('October 4, 2024'));
      expect(finishedAnime.finishedMonthText, equals('December 19, 2024'));

      const releasingAnime = AnimeModel(
        id: 19,
        titleRomaji: 'ONE PIECE',
        startDate: '1999-10-20',
        status: 'RELEASING',
      );
      expect(releasingAnime.premieredMonthText, equals('October 20, 1999'));
      expect(releasingAnime.finishedMonthText, equals('Currently Airing'));

      const upcomingAnime = AnimeModel(
        id: 99,
        titleRomaji: 'Upcoming 2026',
        season: 'SPRING',
        seasonYear: 2026,
        status: 'NOT_YET_RELEASED',
      );
      expect(upcomingAnime.premieredMonthText, equals('Spring 2026'));
      expect(upcomingAnime.finishedMonthText, equals('Upcoming'));
    });

    test('AnimeDetailModel.fromJson parses start_date, end_date, and aired_string', () {
      final json = {
        'id': 11,
        'title_romaji': 'Dandadan',
        'title_english': 'Dan Da Dan',
        'status': 'FINISHED',
        'format': 'TV',
        'episodes': 12,
        'season': 'FALL',
        'season_year': 2024,
        'start_date': '2024-10-04',
        'end_date': '2024-12-19',
        'aired_string': 'Oct 2024 – Dec 2024',
      };

      final detail = AnimeDetailModel.fromJson(json);
      expect(detail.startDate, equals('2024-10-04'));
      expect(detail.endDate, equals('2024-12-19'));
      expect(detail.airedString, equals('Oct 2024 – Dec 2024'));
      expect(detail.releaseYearText, equals('Fall 2024'));
      expect(detail.premieredMonthText, equals('October 4, 2024'));
      expect(detail.finishedMonthText, equals('December 19, 2024'));
    });
  });
}
