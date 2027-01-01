# My Collection

A desktop app for a collection of minerals, rocks and fossils, built from
[docs/specs.md](docs/specs.md) with Flutter, SQLite and FTS5. It runs on Windows and macOS.
On a phone the same code is a companion app; see
[Phone app](#phone-app).

**New here?** 1. Start the app and choose or create a collection ([Use](#use)).
2. Choose a folder for [backups](#backups). 3. To have it on a phone or another computer
too, [set up sync](#set-it-up-once-about-5-minutes) and [scan the code](#connect-a-phone).

## Use

On Windows (10 or 11, 64-bit):

1. Download `My-Collection-Windows.zip` from the
   [latest release](https://github.com/jgharris7/my-collection/releases/latest).
   Right-click it, choose **Extract All…**, and keep the whole **My Collection**
   folder together, for example in your Documents.
2. Open `my_collection.exe` in that folder. The app is free and not signed, so
   Windows may say it protected your PC: click **More info**, then **Run anyway**.

To update, close the app and replace that folder; do not keep your collection in it.

On a Mac (macOS 12 or later, Apple silicon or Intel):

1. Download `My-Collection-macOS.zip` from the
   [latest release](https://github.com/jgharris7/my-collection/releases/latest),
   unzip it and move **My Collection** to Applications.
2. Open it. The app is free and not signed by Apple, so macOS blocks it the first
   time: close the message, open **System Settings → Privacy & Security**, scroll
   down and click **Open Anyway**. On macOS 14 or earlier you can instead
   Control-click the app and choose **Open**. Or run
   `xattr -dr com.apple.quarantine "/Applications/My Collection.app"`.

The download holds no one's collection, only an empty one with the reference lists.
Replacing the app with a newer one leaves your collection file where it is.

The first time, choose one of

- **Import SASKlithic database…** to make a new copy of an original database;
- **Open a My Collection database…** to use a copy made earlier; or
- **Create a new, empty database…** to start with no specimens or places. It has
  the lists of minerals, rocks, nations, states, periods and dropdown values; or
- **Connect to my collection on another device…** if you already use sync.

The first three are also in the File menu.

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

## Sync between devices

Sync keeps the collection the same on a PC, a Mac and phones. It is optional:
every device has a complete copy and works without a connection, and with sync
off the app works as before.

### Set it up (once, about 5 minutes)

You need an email address, and the computer that has your collection. It is free,
and no payment card is needed.

1. Choose **Settings > Sync and backups… > Set up sync…**, then **Start**.
2. **Your free account.** Choose **Open the sign-up page** and make a Cloudflare
   account there. Open the email that Cloudflare sends, and choose the link in it.
   Back in the app choose **I have an account**.
3. **Let the app set it up.** Choose **Open the page for the key**. Everything there
   is filled in: choose **Continue to summary**, then **Create token**, and copy the
   long key. Back in the app choose **Paste**, then **Set up and upload**.
4. Wait. For a new account this can take several minutes. Then the window says
   **Your collection is online**. Choose **Connect my phone** to go on.

The key lets the app install the service in your account. It is used only then and
is not saved. Afterwards you can delete it: the last page of the guide opens the
place. Your collection is stored in that account, and Cloudflare could technically
read it, as with any online storage. Photos are not sent.

If something goes wrong, the app says what to do; choose **Set up and upload** again.
Repeating it does no harm and loses nothing.

### Connect a phone

1. On a computer with sync choose **Settings > Sync and backups… > Add a device**. A
   square code (QR code) appears. It works once, for 10 minutes; choose **Another
   code** for a new one.
2. Point the phone's camera at the code, and tap the link that appears.
3. **On an iPhone** the page explains how to put the app on the Home Screen: **Share →
   Add to Home Screen → Add**. Open the new **Collection** icon, tap **Connect to my
   collection**, then **Scan the code**, and take a picture of the same code.
   **On an Android phone** tap **Connect**. Then choose **Add to Home screen** in
   Chrome's menu.

The computer says when the phone is connected, and the phone downloads the collection.

On an iPhone always open the app from its icon. Safari keeps a copy of its own, and
not for long.

### Connect another computer

1. On the first computer choose **Add a device**, as above.
2. On the other one open My Collection and choose **Connect to my collection on
   another device…**. If a collection is already open there, it is under
   **Settings > Sync and backups… > Connect to my collection**.
3. Enter the address and the pairing code that the first computer shows, and choose
   where to keep the copy. It is a new file, never mixed with one that is open.

### Every day

Nothing to do: devices exchange changes when the app opens, a few seconds after a
change, and every few minutes. The button at the top right (at the top of the search
page on a phone) shows how it is doing; click it for details.

- Changes to different fields of a specimen on two devices are both kept. If the
  same field was changed, the other device's value is used and both are listed
  under **To check**, where you can choose yours instead.
- A specimen added without a connection has a **provisional** sequence number. If
  another device used it first, it gets the next free one, and so does the specimen
  number if you left it at that number. Printing a label for one gives a warning.
- Photos are not sent, only their links. Print settings stay on each computer.
- Whoever has a pairing code can read and change the collection: do not send it to
  anyone. If a device is lost, choose **Show devices** and cancel it.
- To stop, choose **Turn sync off…**: the collection stays complete on each device.

### If it does not work

| Message | What to do |
| --- | --- |
| *There is no answer from …* or *There is no sync service at this address* | The address was probably typed wrong: scan the code instead, or compare every letter. Otherwise check the internet connection. |
| *This pairing code is wrong, used or too old* | Choose **Another code** on the computer; each works once, for 10 minutes. |
| *No code was found in the picture* | Hold the phone closer, so that the code fills most of the picture, and avoid reflections. |
| *Cloudflare did not accept this key* | Copy the whole key again, or make a new one without changing the page. |
| *Cloudflare has not confirmed your email address yet* | Open the email from Cloudflare and choose the link in it. |
| *The service is installed but does not answer yet* | Wait 15 minutes and choose **Set up and upload** again. |
| *This device is not paired with the collection* | It was cancelled. Choose **Pair this device again** and use a new code. |
| *The daily limit … has been reached* | Nothing is lost; changes are sent the next day. |

The free plan allows 100,000 written database rows a day. The first upload of a
collection with 1,671 specimens and 5,207 minerals writes about 21,500, an edit about 5.

### Backups

Under **Settings > Sync and backups…** choose a folder, such as one in OneDrive. A
dated copy is saved there every day the app is used, and the last 30 are kept. Once
sync is on, keep the collection itself outside OneDrive, which can disturb a
database that is open.

## Phone app

The phone app has its own copy of the collection, so it also works without a
connection. Connected to the online service, it follows the other devices by itself
and can add (**+**), edit and delete specimens.

### Web app (recommended)

To install and connect it, scan the code on your computer: see
[Connect a phone](#connect-a-phone). It needs no Apple account or Developer Mode, and
does not expire. Your collection goes only to your own online service.

If the app is not opened for many weeks, iOS may clear its copy. The app sends every
change as soon as it can, and warns if some have waited for more than a day; **⚙ → Save
a copy as a file** then saves them.

Without sync, open `https://<GitHub user>.github.io/my-collection/` in Safari or Chrome,
add it to the Home Screen, and [load a file](#or-load-a-file-only-to-search).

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

### Or load a file, only to search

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
| Build for Windows | `dart run tool/build_release.dart` |
| Build for Mac | `dart run tool/build_release.dart` → `build/macos/Build/Products/Release/My Collection.app` |
| Build for Mac and Windows on GitHub | run the *Release* action to try it; to publish, raise the version in `pubspec.yaml` and `home_page.dart`, then push a tag `v*` |
| Put the native app on a connected iPhone | `flutter run --release -d <phone id>` (see above) |
| Check the native iPhone app compiles | `flutter build ios --release --no-codesign` |
| Build the web app | `dart run tool/build_release.dart web` → `build/web` |
| Try the web app on this computer | `flutter run -d chrome -t lib/main_web.dart` |
| Rebuild `web/sqlite3.wasm` (after updating `sqlite3`) | `tool/build_sqlite_wasm.sh` |
| Tests of the sync service | `cd server && npm test` |
| Sync service on this computer | `cd server && npm run local` |
| All tests, with a report per feature | `dart run tool/test_report.dart` |
| End-to-end test of the real app | `flutter test integration_test -d windows` (or `-d macos`) |
| Import from the command line | `dart run tool/import_legacy.dart <old.db> <new.db>` |
| Rebuild the starting data of new databases | `dart run tool/build_template.dart <my_collection.db>` |

`build_release.dart` puts the address of your phone app (GitHub Pages of this
repository, or the variable `WEB_APP`) in the app, for the QR code. Without it the code
can only be scanned inside the phone app.

The report is written to `test_reports/latest.md`. Set `LEGACY_DB` to the path of
a real SASKlithic file to include the test of a full import (on a temporary copy).

Working with an AI agent: it should start with [AGENTS.md](AGENTS.md).

### The online service without the guide

The guide in the app does the same as these commands, in the `server` folder (needs
[Node.js](https://nodejs.org) 22.13 or newer):

```sh
npm install
npx wrangler login     # opens your browser to sign in and approve
npx wrangler d1 create my-collection-sync   # answer no to changing wrangler.jsonc
npm run schema         # makes the tables
npm run deploy         # shows the address, https://….workers.dev
npm run code           # shows a pairing code, for 10 minutes
```

Then choose **Settings > Sync and backups… > Connect to my collection** and enter both.
After a change in `server/`, only `npm run deploy` is needed. The service can also run
elsewhere (`server/src/local.js` runs it on this computer).

## Code

- `lib/src/domain` – specimen, mineral, dates, validation. No I/O.
- `lib/src/data` – migrations, legacy import, one repository per subject.
- `lib/src/data/sync` – sync without any user interface, shared by all devices.
- `lib/src/ui` – one folder per tab, and shared inputs and table;
  `ui/companion` is the companion app, started by `main.dart` on a phone and
  by `main_web.dart` in a browser.
- `server` – the online service: `service.js` does not depend on Cloudflare.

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
| `sync_state`, `sync_record`, `sync_issue` | what sync has sent, received and has to ask; filled by triggers once sync is set up |

The import also trims stray spaces, converts `M/D/YYYY` dates to `YYYY-MM-DD`, and
converts formatted notes to plain text, keeping the original in `LegacyNotesHtml`.

To add a type of specimen: add it to `SpecimenType`, give it fields in
`specimen_form_layout.dart`, and add a migration for its `specimen_type` row and
any new table.

## License

Free to use, change and share under the [MIT License](LICENSE). The fonts in
`assets/fonts` have their own licenses, which are in that folder.
