# My Collection

A desktop app for a collection of minerals, rocks and fossils, built from
[docs/specs.md](docs/specs.md) with Flutter, SQLite and FTS5. It runs on Windows and macOS.
On an iPhone the same code is a companion app that searches a copy of the
collection; see [iPhone companion app](#iphone-companion-app).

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

## iPhone companion app

The companion app only searches; it never changes the collection. It works on
its own copy of the database, so it needs no connection once loaded. There are
two ways to put it on an iPhone.

### Web app (recommended)

Runs in Safari from the Home Screen: no Apple account, no Developer Mode, and it
does not expire. Your collection is never uploaded; it stays on the phone.

1. In Safari open `https://<GitHub user>.github.io/my-collection/` (published by
   the *Web app* GitHub action on every push to `main`).
2. Tap **Share → Add to Home Screen**, then **Add**. From now on open it from the
   **Collection** icon, not from Safari: the Home Screen app keeps its own copy.
3. Load the collection as below. Once loaded it also works without a connection.

If the app is not opened for many weeks, iOS may clear its copy; just load it
again.

### Native app (needs a free Apple ID and Developer Mode)

A free Apple ID can put the app on your own iPhone from this Mac. Apple then
lets it run for **7 days**, and only while **Developer Mode** is on; after that
it will not open until you install it again (step 6). Your loaded copy and
settings are kept.

1. **Once, in Xcode:** open Xcode, choose **Xcode → Settings → Accounts**, click
   **+**, choose **Apple ID** and sign in.
2. **Once, in the project:** in Terminal run `open ios/Runner.xcworkspace` from
   this folder. Click **Runner** at the top left, then the **Runner** target,
   then **Signing & Capabilities**. Tick **Automatically manage signing** and set
   **Team** to *Your Name (Personal Team)*. If Xcode says the bundle identifier
   is not available, change `io.github.mycollection.myCollection` to something
   only you would use, such as `io.github.mycollection.yourinitials`.
3. **Connect the iPhone** with a cable, unlock it and tap **Trust**.
4. **Turn on Developer Mode** on the iPhone: **Settings → Privacy & Security →
   Developer Mode** (it appears after step 3), then restart the phone.
5. **Install** from Terminal in this folder (`flutter devices` shows the
   phone's id; a simulator cannot run release mode):
   ```sh
   export PATH="$HOME/flutter/bin:$PATH"
   flutter run --release -d <phone id>
   ```
   When it says the app is running, press `q`; the app stays on the phone.
6. **Trust your Apple ID on the iPhone** the first time it refuses to open:
   **Settings → General → VPN & Device Management**, tap your Apple ID, then
   **Trust**. Every 7 days, repeat step 5 (connect the phone first).

### Load the collection

1. Install the **OneDrive** app on the iPhone and sign in. It then appears in the
   **Files** app (if not, open Files → Browse → ⋯ → **Edit** and turn it on).
2. Open **My Collection** and tap **Choose database file**. Go to **Browse →
   OneDrive → Documents → Mineral Collection** and tap `my_collection.db`.
3. To see later changes from the PC, close the app on the PC (so its changes are
   uploaded), then on the iPhone tap **⚙ → Load a new copy of the database**.

If the phone says the database was made by a newer version, the PC app was
updated: update the companion app from the same version (the web app updates
itself when `main` is pushed).

### Search

- Fill in one field or several; a specimen must match all of them. Leave all
  blank and tap **Search** to list everything.
- Text matches the whole value, ignoring capitals: `quartz` finds *Quartz* but not
  *Smoky Quartz*. `*` stands for any letters and `?` for one: `quar*` finds
  *Quartz* and *Quartzite*, `*quartz*` also finds *Smoky Quartz*.
- For mass, give a **min**, a **max** or both (in the units you entered them).
  Specimens without a mass are left out.
- In the table, tap a heading to sort by it (again to reverse), swipe to see more
  columns, and tap a row to see every field of that specimen. Turn the phone
  sideways for more columns.
- **⚙ → Search fields** and **⚙ → Table columns** choose which fields appear:
  tick the ones you want and drag ≡ to change their order. **Restore the default
  fields** goes back to: specimen number, name, the location fields and mass
  (search), plus associations (table).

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
| Put the native app on a connected iPhone | `flutter run --release -d <phone id>` (see above) |
| Check the native iPhone app compiles | `flutter build ios --release --no-codesign` |
| Build the web app | `flutter build web -t lib/main_web.dart --no-web-resources-cdn` → `build/web` |
| Try the web app on this computer | `flutter run -d chrome -t lib/main_web.dart` |
| Rebuild `web/sqlite3.wasm` (after updating `sqlite3`) | `tool/build_sqlite_wasm.sh` |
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
- `lib/src/ui` – one folder per tab, and shared inputs and table;
  `ui/companion` is the companion app, started by `main.dart` on a phone and
  by `main_web.dart` in a browser.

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
