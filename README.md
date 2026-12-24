# My Collection

A desktop app for a collection of minerals, rocks and fossils, built from
[docs/specs.md](docs/specs.md) with Flutter, SQLite and FTS5. It runs on Windows and macOS;
the same code is meant to be extended to iPhone and Android later.

## Use

On Windows run `build\windows\x64\runner\Release\my_collection.exe`. On a Mac
unzip `My-Collection-macOS.zip` (from the *Mac release* GitHub action) and move
**My Collection** to Applications. The app is not signed by Apple, so the first
time Control-click it and choose **Open**, or run
`xattr -dr com.apple.quarantine "/Applications/My Collection.app"`.

The first time, choose one of

- **Import SASKlithic database…** to make a new copy of an original database;
- **Open a My Collection database…** to use a copy made earlier; or
- **Create a new, empty database…** to start with no specimens or places. It has
  the lists of minerals, rocks, nations, states, periods and dropdown values.

All three are also in the File menu.

The app remembers the last database. The original SASKlithic file is only ever
read; the app refuses to open one directly. Photos stay where they are and are
linked by path, so moving the photo folder breaks the links.

Every specimen has a sequence number: how many specimens had been entered when it
was added, itself included. It is never reused, even after a deletion. It is also
the default specimen number, which you can change.

**Settings > Configuration…** sets the label of each field, whether it is shown, and
the values that can be chosen for Acquired by, Color, Condition, Form, Size class,
Status and the ten custom fields. If a list is empty, any text can be typed.
Changing a list does not change specimens already entered. The choices are kept in
the database, so each collection has its own.

In an autocomplete list, click or keep typing; the text you type is kept even if
it is not in the list. Double-click a row in Collection to open it.

### Labels

1. **Labels > Design labels…**: set the label size, drag fields onto the label, move
   and resize them, and save the design under a name. A design has a default font
   (Roboto, Roboto Condensed or a traditional serif) and text color; each field can
   have its own font, color and type size, down to 3 point. **City, state nation** is
   one line made of several fields, without gaps: "Middleburg, Pennsylvania US".
   **Add a field to this line** does the same for any field. States and nations can be
   abbreviated ("Pa." or "PA", "USA" or "US"). **Black background for
   fluorescent paper** prints everything black except the text, so that the paper
   glows through the letters.
2. In **Collection**, select specimens: tick them, Ctrl-click (Command on a Mac),
   Shift-click for a range, or **Select all**. The selection is kept while you search.
3. **Print labels…**: choose the design, a pre-cut label sheet or plain paper, the
   page size, margins and spacing (standard or your own), then print or save a PDF.

Missing values are left blank. Print one page on plain paper and hold it against a
label sheet before using the sheet; print a saved PDF at actual size (100%).

## Develop

Needs the Flutter SDK, plus Visual Studio 2022 Build Tools (C++ workload) on
Windows or Xcode on a Mac. On a Mac, after installing Xcode from the App Store,
run once in Terminal:

```sh
sudo xcode-select --switch /Applications/Xcode.app/Contents/Developer
sudo xcodebuild -license accept
sudo xcodebuild -runFirstLaunch
brew install cocoapods
```

| Task | Command |
| --- | --- |
| Run | `flutter run -d windows` or `flutter run -d macos` |
| Build for Windows | `flutter build windows --release` |
| Build for Mac | `flutter build macos --release` → `build/macos/Build/Products/Release/My Collection.app` |
| Build for Mac without Xcode | run the *Mac release* action on GitHub, or push a tag `v*` |
| All tests, with a report per feature | `dart run tool/test_report.dart` |
| End-to-end test of the real app | `flutter test integration_test -d windows` (or `-d macos`) |
| Import from the command line | `dart run tool/import_legacy.dart <old.db> <new.db>` |
| Rebuild the starting data of new databases | `dart run tool/build_template.dart <my_collection.db>` |

The report is written to `test_reports/latest.md`. Set `LEGACY_DB` to the path of
a real SASKlithic file to include the test of a full import (on a temporary copy).

Working with an AI agent: it should start with [AGENTS.md](AGENTS.md).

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
| `specimen_sequence` | the last sequence number (`SpecNum`) given out |
| `specimen_photos` | links to image files |
| `specimen_fts`, `mineral_fts` | full-text search, kept current by triggers |

The import also trims stray spaces, converts `M/D/YYYY` dates to `YYYY-MM-DD`, and
converts formatted notes to plain text, keeping the original in `LegacyNotesHtml`.

To add a type of specimen: add it to `SpecimenType`, give it fields in
`specimen_form_layout.dart`, and add a migration for its `specimen_type` row and
any new table.
