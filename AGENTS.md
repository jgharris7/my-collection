# Guide for AI agents

Windows and macOS desktop app (Flutter + SQLite/FTS5) for a mineral, rock and fossil
collection, a phone app (iPhone, web), and sync between them. Read this first, then open **only** the files the task table names.

## Save tokens
- Don't read whole folders, `docs/*.png`, `docs/*.pdf`, `pubspec.lock`,
  `windows/`, `macos/`, `ios/`, `web/`, `build/`, `data/` or `assets/`. Search with grep, then read ranges.
- `docs/specs.md` is the original request; `docs/sync-plan.md` explains sync and
  plans label scanning. Read them only for a scope question.
- Run one test file while working, and the full report once at the end. Read it only if something failed:
  `grep -A14 "FAILED:" test_reports/latest.md`
- Don't re-read a file after editing it. `flutter analyze` finds mistakes.

## Rules

- **Never open for writing, change or delete the user's data**: the original
  `SASKlithic_MCC.db` and the live `my_collection.db`, both in
  `%USERPROFILE%/OneDrive/Documents/Mineral Collection`. Test on a copy.
- Never edit a released migration in `migrations.dart`; add the next number.
- Every feature or fix gets a test. A test `group` name is a feature name in the
  report. If tests still fail after 5 rounds of fixes, stop and report the error.
- Layers: `ui` → `data` → `domain`. Domain does no I/O; SQL is only in `data`.
- This repository may be public. Never write a real user name, email address or home
  folder in a file: use `%USERPROFILE%` (Windows) or `$HOME` (Git Bash, Mac).
- Commit only when asked. Do not commit `data/` or anything holding user records.

## Commands
Flutter is at `%USERPROFILE%\flutter\bin` (Windows) or `$HOME/flutter/bin` (Mac),
not on PATH. In Git Bash or zsh first run `export PATH="$HOME/flutter/bin:$PATH"`.

| Purpose | Command |
| --- | --- |
| One test file | `flutter test test/ui/specimen_tab_test.dart` |
| All tests + report (~30 s) | `dart run tool/test_report.dart` |
| Format and check | `dart format lib test tool integration_test && flutter analyze` |
| End-to-end test | `flutter test integration_test -d windows` |
| Sync service tests; sync with many random runs | `cd server && npm test`; `flutter test --dart-define=SEEDS=40 test/data/sync` |
| Release build, with the phone app's address for the QR code | `dart run tool/build_release.dart [windows\|macos\|web]` |

Set `LEGACY_DB` to a *copy* of the SASKlithic file to include the real-import
test. The release build fails if the app is running; ask the user to close it.

## Where things are

Paths are under `lib/src/`; tests are under `test/` in the matching folder.

| To change | Look in | Tests |
| --- | --- | --- |
| Specimen fields, default labels, columns | `domain/specimen_field.dart` | `domain/domain_test` |
| Which fields a type shows, and where | `ui/specimen/specimen_form_layout.dart` | `ui/specimen_tab_test` |
| Labels, hidden fields, lists of values; their window | `domain/configuration.dart`, `data/configuration_repository.dart`; `ui/configuration/` | `*/configuration_test` |
| Input kind per field (text, autocomplete, dropdown, date) | `ui/specimen/specimen_form.dart` `_FieldInput` | `ui/specimen_tab_test` |
| New/Dup/Edit/Apply/Cancel/Delete logic; buttons, slider, prompts | `ui/specimen/specimen_controller.dart`; `specimen_tab.dart` | `ui/specimen_tab_test` |
| Required fields, amounts, dates | `domain/specimen_validator.dart` | `domain/domain_test` |
| Specimen save/find/list, table columns (`CollectionColumn`), sequence number | `data/specimen_repository.dart` | `data/repositories_test` |
| Label design, sheet sizes, what a field prints | `domain/label_design.dart`, `label_sheet.dart`, `label_content.dart` | `domain/label_test` |
| Label fonts, text fitting, PDF; designer, print window | `labels/`; `ui/labels/` (`label_output.dart` calls `printing`) | `domain/label_test`, `ui/labels_test` |
| Autocomplete values, periods, title; nations, states, places | `data/lookup_repository.dart`; `data/location_repository.dart` | `data/repositories_test` |
| Mineral list | `data/mineral_repository.dart`, `ui/minerals/` | `ui/tables_test` |
| Collection tab; sortable table, inputs, toolbar, dialogs | `ui/collection/collection_tab.dart`; `ui/common/` | `ui/tables_test` |
| Photos | `data/photo_repository.dart`, `ui/specimen/photo_panel.dart` | both |
| Sync: what is a record; merging, numbers; states, conflicts; when it runs | `data/sync/`: `sync_records`, `sync_engine`, `sync_repository`, `sync_controller` | `data/sync/`, `ui/sync_test` |
| Sync: change tracking triggers, which tables | `data/sync/sync_schema.dart` (migration 102) | `data/sync/` |
| Sync window, pairing; keys; backups | `ui/sync/`; `data/settings_store.dart`; `data/backup.dart` | `ui/sync_test`, `data/backup_test` |
| Setup guide: pages; calls to Cloudflare | `ui/sync/setup_guide.dart`; `data/sync/cloudflare_setup.dart` | `ui/setup_guide_test`, `data/sync/cloudflare_setup_test` |
| QR code: link, drawing and reading, card; iPhone Home Screen page | `data/sync/connect_link.dart`; `ui/sync/qr_code.dart`, `invite_card.dart`; `ui/companion/home_screen_page.dart`, `data/web_device.dart` | `ui/setup_guide_test` |
| Online service (Cloudflare Worker + D1) | `server/` (its `src` and `schema.sql` are also assets, which the guide installs) | `server/test` |
| Menus and tabs; open, new, import, welcome page | `ui/home_page.dart`; `ui/app.dart` | `ui/app_test` |
| Schema, triggers, search index; creating a database | `data/migrations.dart`; `data/new_database.dart` | `data/new_database_test` |
| Importing SASKlithic | `data/legacy_importer.dart` | `data/import_test` |
| Mac and iPhone name, bundle id, entitlements; CI build | `macos/Runner/Configs/AppInfo.xcconfig`, `macos/Runner/*.entitlements`, `ios/Runner/Info.plist`; `.github/workflows/` | `platform/` |
| Phone app: screens; open copy and its sync | `ui/companion/`; `companion_session.dart` | `ui/companion_test`, `ui/sync_test` |
| Companion search: wildcards, default fields; query | `domain/specimen_search.dart`; `data/specimen_repository.dart` `search` | `*/specimen_search_test` |
| Companion copy and settings: phone files, browser | `data/companion_storage.dart` (`CompanionFiles`, `VfsCompanionStorage`, `web_companion_storage.dart`) | `data/specimen_search_test` |
| Web app: entry, service worker, SQLite, Pages | `lib/main_web.dart`, `web/`, `tool/build_sqlite_wasm.sh`, `.github/workflows/web.yml` | `platform/web_test` |

Test helpers: `support/legacy_fixture.dart` (`TestCollection`: records 1, 2, 5),
`support/app_harness.dart` (`pumpHome`, `press`, `enter`, `fieldText`) and
`support/sync_fixture.dart` (service in memory or real, simulated devices); `support/fake_cloudflare.mjs`.

## Recipes
**Add a specimen field.** (1) Migration: `ALTER TABLE specimens ADD COLUMN …`;
drop and recreate `specimen_view` and `specimen_search_source` (SQLite fixes the
view's `s.*` columns only when it is created), and, to make the field searchable,
trigger `specimens_fts_update`, then refill `specimen_fts`. (2) `SpecimenField`
value. (3) `specimen_form_layout.dart`. (4) If not plain text, `_FieldInput` (and
`LookupRepository`). Fields that can have a list go in `Configuration.listFields`
(and `ConfigurationRepository.listKeys`). (5) Optionally `CollectionColumn`. (6) The expected
fields in `specimen_tab_test`. Loading, saving and sync then need no more code, but raise `syncProtocol` (both places) so that older apps stop.

**Add a specimen type.** Follow the last paragraph of `README.md`; a new side
table also needs a `FieldTable` value and a `_saveSideTable` call.

**Change the schema.** Add `103: _name` to `_migrations`. A new table that all
devices need goes in `syncedTables`, and the migration must drop and recreate the `sync_*` triggers. Do not regenerate
`assets/empty_collection.db`: new databases are upgraded when created.

## Things that are easy to get wrong
- `SpecNum` is the **sequence number**: primary key, set in `SpecimenRepository.save`,
  never reused (`specimen_sequence`). `SpecId` is the user's unique **specimen number**.
- `Cust1`–`Cust10`, `Dimension` (= mass), `Mine` (= place) and `AcqLoc` (= from)
  are old column names; `SpecimenField` maps them.
- Show a field's label with `Configuration.labelOf`, never `field.label`, and skip it
  unless `isShown`. A field with a non-empty list is a dropdown, whatever it is.
- Labels and hidden fields are `config_data` rows (`FieldLabel`, `FieldHidden`) by
  column name, not SASKlithic's `SpecLbl`, `SpecFieldVis`, `SpecList`.
- `sync_engine` merges per field against `Base` (last common values). The service only
  stores records and refuses stale ones; the device decides everything.
- Triggers note changes only while `sync_state.Tracking` is 1; applying remote changes
  sets it to 0 in the same transaction. Never `INSERT OR REPLACE` into synced tables.
- Sync never applies during an edit or while a window is open (`canSync`). After it,
  reload: `configuration.reload()`, `SpecimenController.refresh`, `_revision`.
- Device keys are in the settings file or local storage, never in the database. The
  Cloudflare key is never stored. `schema.sql` must stay safe to rerun.
- On an iPhone, Safari and the Home Screen app have separate storage: pair in the latter.
- Label sizes are mm, type points. Designer and PDF both use `LabelFonts.fit`. A new
  font in `assets/fonts` needs a `LabelFont` value, its licence and a line-spacing check.
- Label designs and print settings are `config_data` rows (`LabelDesign`,
  `LabelSettings`) holding JSON; a new property must be optional when read.
- Widget tests that open a label window need `setUpAll(LabelFonts.load)`. In
  lazy lists (field chooser) use `scrollUntilVisible` before `press`.
- `CompanyName` and `ProductName` in `windows/runner/Runner.rc` locate the settings: never change them.
- Schema `user_version`: SASKlithic 3, this app 100+; that is how originals are refused.
- Specimen values are all text, `''` when blank. `Specimen` is immutable.
- Increase `_formRevision` when values change other than by typing, or fields go stale.
- Triggers keep the FTS tables current; app code must not write to them.
- Import widgets from `package:material_ui/material_ui.dart`, not `flutter/material.dart`.
- In widget tests use `press`/`enter`: they handle scrolling and duplicate text.
- The Mac app is unsigned and not sandboxed (it reopens files by saved path).
- `CompanionApp` opens only its own copy, and edits only when synced. It must not import
  `photo_panel.dart`, `specimen_tab.dart` or other files that use `dart:io`.
- Web-reachable code uses `package:sqlite3/common.dart` (`CommonDatabase`), not
  `sqlite3.dart` or files. `AppDatabase.open` is native only; browsers use `adopt`.
- Collections are UTF-16; the published `sqlite3.wasm` cannot read them. Keep
  `web/sqlite3.wasm` from `tool/build_sqlite_wasm.sh`, matching `pubspec.lock`.

## Keep this file current
In the same change as any update to the app, before finishing:
1. Correct every line here that the change made wrong, add what would have saved you
   time, and delete what no longer applies.
2. Keep it under 150 lines: facts that are not obvious from the code, no history.
3. If use, commands or tables changed, update `README.md` too. Add one line to the top of
   the list below; keep only the latest 10.
### Recent changes
- 2027-01-01: MIT license; Mac and Windows releases (`release.yml`, on a tag `v*`; raise the version in `pubspec.yaml` and `home_page.dart`).
- 2026-12-31: sync service, sync, backups, phone editing (schema 102); setup guide, QR code.
- 2026-12-24: companion app: iPhone (`ios/`) and web (`web/`, `main_web.dart`).
- 2026-12-24: label designer, colors, sheet printing; Configuration window (no schema change).
