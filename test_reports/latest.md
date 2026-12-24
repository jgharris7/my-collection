# Test report

Run: 2026-12-24T13:29:18

**110 passed, 0 failed, 1 skipped**

| Feature | Result | Tests |
| --- | --- | --- |
| Mac release | PASSED | 2 of 2 |
| Import into a new copy | PASSED | 7 of 7 |
| Existing photos | PASSED | 1 of 1 |
| Specimen form layout | PASSED | 3 of 3 |
| New database | PASSED | 3 of 3 |
| Database upgrade | PASSED | 1 of 1 |
| Import of the real database | SKIPPED | 1 of 1 |
| Month and year dates | PASSED | 4 of 4 |
| Associated minerals | PASSED | 2 of 2 |
| Legacy formatted text | PASSED | 3 of 3 |
| Validation | PASSED | 4 of 4 |
| Specimen storage | PASSED | 6 of 6 |
| Sequence number | PASSED | 4 of 4 |
| Unique specimen number | PASSED | 3 of 3 |
| Collection table | PASSED | 5 of 5 |
| Creating a database in the app | PASSED | 3 of 3 |
| Full-text search | PASSED | 4 of 4 |
| Autocomplete | PASSED | 9 of 9 |
| Browsing specimens | PASSED | 4 of 4 |
| Dropdown values | PASSED | 3 of 3 |
| New places | PASSED | 4 of 4 |
| Mineral table | PASSED | 4 of 4 |
| Collection tab | PASSED | 7 of 7 |
| Photo links | PASSED | 1 of 1 |
| Settings | PASSED | 1 of 1 |
| Editing specimens | PASSED | 8 of 8 |
| Minerals tab | PASSED | 3 of 3 |
| Starting the app | PASSED | 3 of 3 |
| Default specimen number | PASSED | 2 of 2 |
| Entering localities | PASSED | 4 of 4 |
| Photos of a specimen | PASSED | 1 of 1 |
| Label data | PASSED | 1 of 1 |

## Mac release

- PASSED: is named My Collection
- PASSED: is not sandboxed

## Import into a new copy

- PASSED: never changes the original database
- PASSED: refuses to open an original database directly
- PASSED: refuses to overwrite an existing file
- PASSED: refuses while the original has unfinished changes
- PASSED: leaves nothing behind when the import fails
- PASSED: explains duplicate specimen numbers
- PASSED: converts existing data

## Existing photos

- PASSED: are linked by record number, skipping sync duplicates

## Specimen form layout

- PASSED: has every specified mineral field once
- PASSED: has every specified rock field once
- PASSED: has every specified fossil field once

## New database

- PASSED: has no specimens or places, but has the reference tables
- PASSED: numbers specimens from 1
- PASSED: never replaces an existing file

## Database upgrade

- PASSED: from version 100 adds sequence numbers and keeps specimens

## Import of the real database

- SKIPPED: keeps every specimen and every value

## Month and year dates

- PASSED: reads and shows an ISO date
- PASSED: rejects anything that is not a full valid date
- PASSED: keeps the original day when the month has not changed
- PASSED: converts old M/D/YYYY dates

## Associated minerals

- PASSED: splits into three fields
- PASSED: keeps every entry when there are more than three

## Legacy formatted text

- PASSED: converts HTML notes to plain text
- PASSED: leaves plain text alone
- PASSED: shows formulas with real subscripts

## Validation

- PASSED: requires a specimen number and a name
- PASSED: a fossil may have a genus instead of a common name
- PASSED: checks amounts and dates
- PASSED: does not object to an irregular value that was already there

## Specimen storage

- PASSED: saves and reloads every field of a mineral
- PASSED: saves and reloads every field of a rock
- PASSED: saves and reloads every field of a fossil
- PASSED: updates a specimen in place
- PASSED: changing the type keeps values the new type does not show
- PASSED: deletes a specimen with its details and photo links

## Sequence number

- PASSED: goes up by one with each specimen added
- PASSED: does not change when a specimen is edited
- PASSED: is not reused after the newest specimen is deleted
- PASSED: is not used up when saving fails

## Unique specimen number

- PASSED: is enforced across all types, ignoring case
- PASSED: allows a specimen to keep its own number
- PASSED: finds by exact number first, then by prefix

## Collection table

- PASSED: sorts by every column in both directions
- PASSED: sorts amounts as numbers
- PASSED: puts blanks last in both directions
- PASSED: filters by type and flag
- PASSED: sets and clears flags

## Creating a database in the app

- PASSED: works from the welcome page, and is remembered
- PASSED: works from the File menu
- PASSED: does nothing if cancelled, and explains a failure

## Full-text search

- PASSED: matches all words, by prefix, in any field
- PASSED: finds specimen numbers containing punctuation
- PASSED: follows edits, including rock and fossil details
- PASSED: treats query syntax as plain text

## Autocomplete

- PASSED: mineral names start with matches at the beginning
- PASSED: associated minerals use the mineral table
- PASSED: varieties belong to the chosen mineral
- PASSED: rock names use the rock table
- PASSED: fossil genus, species and formation learn from entries
- PASSED: nations accept abbreviations
- PASSED: states, cities, counties and places are only from the nation
- PASSED: places in the chosen state come first
- PASSED: treats wildcards as plain text

## Browsing specimens

- PASSED: shows a record and moves between records
- PASSED: finds a specimen number
- PASSED: fields are read-only until Edit
- PASSED: also fits a small window

## Dropdown values

- PASSED: come from config_data in order, without size or placeholder
- PASSED: periods come from geologic_time
- PASSED: the collection owner is remembered

## New places

- PASSED: are added with nation, state, city and county
- PASSED: are not added when a known place already covers the entry
- PASSED: nations and states can be added
- PASSED: a known place supplies its state, city and county

## Mineral table

- PASSED: sorts by every column
- PASSED: adds, edits, searches and deletes
- PASSED: search lists names that start with the text first
- PASSED: counts the specimens that use a name

## Collection tab

- PASSED: sorts when a header is clicked, and reverses
- PASSED: searches as you type, and clears
- PASSED: scrolls sideways to the last column
- PASSED: double-click opens the specimen
- PASSED: shows an edit made in the Specimen tab
- PASSED: toggles, sets and clears flags
- PASSED: a flag survives a later edit

## Photo links

- PASSED: are added in order without repeats, and removed

## Settings

- PASSED: remember the last database and survive damage

## Editing specimens

- PASSED: adds a mineral using autocomplete
- PASSED: adds a rock and a fossil with a period
- PASSED: refuses a specimen number already in use
- PASSED: asks before discarding changes
- PASSED: buttons respond while suggestions are open
- PASSED: edits the month and year acquired
- PASSED: saves without disturbing untouched values
- PASSED: deletes after confirmation

## Minerals tab

- PASSED: sorts, finds and shows formulas
- PASSED: adds a mineral, refusing a repeated name
- PASSED: edits and deletes

## Starting the app

- PASSED: offers to import when there is no database
- PASSED: reopens the last database
- PASSED: explains why an original database is not opened

## Default specimen number

- PASSED: is the sequence number
- PASSED: can be replaced

## Entering localities

- PASSED: a known place fills in the rest
- PASSED: a new nation and state are added if agreed
- PASSED: a declined nation is saved with the specimen only
- PASSED: cancelling the question saves nothing

## Photos of a specimen

- PASSED: are linked, reported if missing, and unlinked

## Label data

- PASSED: lists name, locality and number
