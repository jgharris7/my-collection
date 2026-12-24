import 'app_database.dart';

/// A link from a specimen to an image file.
typedef SpecimenPhoto = ({int id, String path});

/// Links photos to specimens. The image files themselves are never changed.
class PhotoRepository {
  PhotoRepository(this._database);

  final AppDatabase _database;

  List<SpecimenPhoto> forSpecimen(int specNum) => [
    for (final row in _database.raw.select(
      'SELECT PhotoId, Path FROM specimen_photos WHERE SpecNum = ? '
      'ORDER BY SortOrder, PhotoId',
      [specNum],
    ))
      (id: row['PhotoId'] as int, path: row['Path'] as String),
  ];

  void link(int specNum, Iterable<String> paths) => _database.transaction(() {
    for (final path in paths) {
      _database.raw.execute(
        'INSERT OR IGNORE INTO specimen_photos (SpecNum, Path, SortOrder) '
        'SELECT ?1, ?2, ifnull(max(SortOrder) + 1, 0) '
        'FROM specimen_photos WHERE SpecNum = ?1',
        [specNum, path],
      );
    }
  });

  void unlink(int photoId) => _database.raw.execute(
    'DELETE FROM specimen_photos WHERE PhotoId = ?',
    [photoId],
  );
}
