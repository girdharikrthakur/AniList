import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:mocktail/mocktail.dart';
import 'package:anitrack/core/constants/app_constants.dart';
import 'package:anitrack/main.dart' show safeOpenBox;

class _MockHive extends Mock implements HiveInterface {}

class _MockBox extends Mock implements Box<dynamic> {}

void main() {
  group('FIX-02 safeOpenBox corruption recovery', () {
    test('user-owned box retries open without calling deleteBoxFromDisk on failure', () async {
      final hive = _MockHive();
      final box = _MockBox();
      var attempts = 0;

      when(() => hive.openBox<dynamic>(AppConstants.watchlistBoxName)).thenAnswer((_) async {
        attempts++;
        if (attempts == 1) {
          throw HiveError('Simulated transient lock');
        }
        return box;
      });

      final opened = await safeOpenBox(
        AppConstants.watchlistBoxName,
        hive: hive,
      );

      expect(opened, same(box));
      expect(attempts, 2);
      verifyNever(() => hive.deleteBoxFromDisk(any()));
    });

    test('user-owned box returns null instead of deleting data when retries still fail', () async {
      final hive = _MockHive();
      when(() => hive.openBox<dynamic>(AppConstants.offlineQueueBoxName))
          .thenThrow(HiveError('Corrupt header'));

      final opened = await safeOpenBox(
        AppConstants.offlineQueueBoxName,
        hive: hive,
      );

      expect(opened, isNull);
      verify(() => hive.openBox<dynamic>(AppConstants.offlineQueueBoxName)).called(2);
      verifyNever(() => hive.deleteBoxFromDisk(any()));
    });

    test('disposable cache box deletes and recreates only when allowDestructiveRecovery is true', () async {
      final hive = _MockHive();
      final box = _MockBox();
      var attempts = 0;

      when(() => hive.openBox<dynamic>(AppConstants.animeBoxName)).thenAnswer((_) async {
        attempts++;
        if (attempts == 1) {
          throw HiveError('Corrupt cache box');
        }
        return box;
      });
      when(() => hive.deleteBoxFromDisk(AppConstants.animeBoxName))
          .thenAnswer((_) async {});

      final opened = await safeOpenBox(
        AppConstants.animeBoxName,
        allowDestructiveRecovery: true,
        hive: hive,
      );

      expect(opened, same(box));
      verify(() => hive.deleteBoxFromDisk(AppConstants.animeBoxName)).called(1);
      verify(() => hive.openBox<dynamic>(AppConstants.animeBoxName)).called(2);
    });
  });
}
