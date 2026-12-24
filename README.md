# My Collection

A desktop app for a collection of minerals, rocks and fossils, built from
[docs/specs.md](docs/specs.md) with Flutter, SQLite and FTS5. It runs on Windows;
the same code is meant to be extended to Mac, iPhone and Android later.

## Use

Run `build\windows\x64\runner\Release\my_collection.exe`. The first time, either

- **Import SASKlithic database…** to make a new copy of an original database, or
- **Open a My Collection database…** to use a copy made earlier.

The app remembers the last database. The original SASKlithic file is only ever
read; the app refuses to open one directly. Photos stay where they are and are
linked by path, so moving the photo folder breaks the links.

In an autocomplete list, click or keep typing; the text you type is kept even if
it is not in the list. Double-click a row in Collection to open it.

## Develop

Needs the Flutter SDK and Visual Studio 2022 Build Tools (C++ workload).

| Task | Command |
| --- | --- |
| Run | `flutter run -d windows` |
| Build | `flutter build windows --release` |
| All tests, with a report per feature | `dart run tool/test_report.dart` |
| End-to-end test of the real app | `flutter test integration_test -d windows` |
| Import from the command line | `dart run tool/import_legacy.dart <old.db> <new.db>` |

The report is written to `test_reports/latest.md`. Set `LEGACY_DB` to the path of
a real SASKlithic file to include the test of a full import (on a temporary copy).

## Code

- `lib/src/domain` – specimen, mineral, dates, validation. No I/O.
- `lib/src/data` – migrations, legacy import, one repository per subject.
- `lib/src/ui` – one folder per tab, and shared inputs and table.

## Database

The original tables are kept. `specimens` holds what all types share, plus
`SpecType`. Added:

| Table | Purpose |
| --- | --- |
| `specimen_type` | mineral, rock, fossil |
| `specimen_geology` | formation and period (`geologic_time`) |
| `fossil_details` | genus, species, rock |
| `rocks` | rock names, filled from minerals with status "Rock" |
| `specimen_photos` | links to image files |
| `specimen_fts`, `mineral_fts` | full-text search, kept current by triggers |

The import also trims stray spaces, converts `M/D/YYYY` dates to `YYYY-MM-DD`, and
converts formatted notes to plain text, keeping the original in `LegacyNotesHtml`.

To add a type of specimen: add it to `SpecimenType`, give it fields in
`specimen_form_layout.dart`, and add a migration for its `specimen_type` row and
any new table.
