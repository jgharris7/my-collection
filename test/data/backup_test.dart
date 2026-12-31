import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_collection/src/data/app_database.dart';
import 'package:my_collection/src/data/backup.dart';
import 'package:my_collection/src/data/collection_store.dart';
import 'package:my_collection/src/data/settings_store.dart';
import 'package:path/path.dart' as p;

import '../support/legacy_fixture.dart';

void main() {
  late TestCollection collection;
  late String folder;

  setUp(() {
    collection = TestCollection.create();
    folder = p.join(collection.folder.path, 'backups');
  });
  tearDown(() => collection.dispose());

  AppDatabase database() => collection.store.database;

  group('Backups', () {
    test('are complete, and made once a day', () {
      final file = backUp(database(), folder, now: DateTime(2026, 12, 31))!;
      expect(p.basename(file.path), endsWith(' backup 2026-12-31.db'));
      final copy = CollectionStore(AppDatabase.open(file.path));
      expect(copy.specimens.allSpecNums(), [1, 2, 5]);
      copy.close();
      collection.store.specimens.delete(1);
      expect(backUp(database(), folder, now: DateTime(2026, 12, 31)), isNull);
      backUp(database(), folder, now: DateTime(2026, 12, 31), again: true);
      final newer = CollectionStore(AppDatabase.open(file.path));
      expect(newer.specimens.allSpecNums(), [2, 5]);
      newer.close();
      expect(backupsIn(folder, database().path), hasLength(1));
    });

    test('older than the last 30 are deleted, but no other file is', () {
      Directory(folder).createSync();
      final name = p.basenameWithoutExtension(database().path);
      final others = [
        'my notes.txt',
        '$name.db',
        'x$name backup 2020-01-01.db',
        '$name backup 2020-01-01 keep.db',
      ];
      for (final other in others) {
        File(p.join(folder, other)).writeAsStringSync('mine');
      }
      for (var day = 1; day <= backupsKept; day++) {
        File(
          p.join(
            folder,
            '$name backup 2026-10-${day.toString().padLeft(2, '0')}.db',
          ),
        ).writeAsStringSync('');
      }
      backUp(database(), folder, now: DateTime(2026, 12, 31));
      final backups = backupsIn(folder, database().path);
      expect(backups, hasLength(backupsKept));
      expect(backups.first.path, endsWith('2026-10-02.db'));
      for (final other in others) {
        expect(File(p.join(folder, other)).existsSync(), isTrue);
      }
    });

    test('that cannot be made are reported', () {
      final file = File(p.join(collection.folder.path, 'file'))
        ..writeAsStringSync('');
      expect(
        () => backUp(database(), p.join(file.path, 'x')),
        throwsA(isA<DatabaseException>()),
      );
    });
  });

  group('Settings of this computer', () {
    test('keep the other ones when one changes', () {
      final settings = SettingsStore(p.join(collection.folder.path, 's'));
      const link = (address: 'https://a.example', key: 'k', paused: false);
      settings
        ..lastDatabase = 'a.db'
        ..setLink('one', link)
        ..setLink('two', (address: 'https://b', key: 'l', paused: true))
        ..backupFolder = 'folder'
        ..lastDatabase = 'b.db';
      expect(settings.linkOf('one'), link);
      expect(settings.linkOf('two')!.paused, isTrue);
      expect(settings.backupFolder, 'folder');
      expect(settings.lastDatabase, 'b.db');
      settings
        ..setLink('one', null)
        ..backupFolder = null;
      expect(settings.linkOf('one'), isNull);
      expect(settings.linkOf('two'), isNotNull);
      expect(settings.backupFolder, isNull);
    });
  });
}
