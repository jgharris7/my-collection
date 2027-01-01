# Test report

Run: 2027-01-01T09:11:03

**273 passed, 0 failed, 1 skipped**

| Feature | Result | Tests |
| --- | --- | --- |
| Specimen form layout | PASSED | 3 of 3 |
| Browsing specimens | PASSED | 4 of 4 |
| Collection tab | PASSED | 7 of 7 |
| Other | PASSED | 10 of 10 |
| Selecting specimens | PASSED | 4 of 4 |
| Sync on the desktop | PASSED | 8 of 8 |
| A phone | PASSED | 4 of 4 |
| Editing specimens | PASSED | 8 of 8 |
| Printing labels | PASSED | 4 of 4 |
| Minerals tab | PASSED | 3 of 3 |
| Creating a database in the app | PASSED | 3 of 3 |
| Starting the app | PASSED | 3 of 3 |
| Label designer | PASSED | 10 of 10 |
| Sync on the phone | PASSED | 5 of 5 |
| Phone app | PASSED | 4 of 4 |
| Default specimen number | PASSED | 2 of 2 |
| Configuration window | PASSED | 11 of 11 |
| Entering localities | PASSED | 4 of 4 |
| Windows release | PASSED | 2 of 2 |
| iPhone app | PASSED | 2 of 2 |
| Web app | PASSED | 3 of 3 |
| Mac release | PASSED | 4 of 4 |
| Backups | PASSED | 3 of 3 |
| Settings of this computer | PASSED | 1 of 1 |
| Label storage | PASSED | 4 of 4 |
| Label PDF | PASSED | 3 of 3 |
| Configuration storage | PASSED | 6 of 6 |
| Import into a new copy | PASSED | 7 of 7 |
| Existing photos | PASSED | 1 of 1 |
| Photos of a specimen | PASSED | 1 of 1 |
| Import of the real database | SKIPPED | 1 of 1 |
| Label data | PASSED | 1 of 1 |
| Setup of the online service | PASSED | 2 of 2 |
| Sync | PASSED | 5 of 5 |
| Sync conflicts | PASSED | 9 of 9 |
| Sync with failures | PASSED | 15 of 15 |
| New database | PASSED | 3 of 3 |
| Database upgrade | PASSED | 1 of 1 |
| Specimen storage | PASSED | 6 of 6 |
| Sequence number | PASSED | 4 of 4 |
| Unique specimen number | PASSED | 3 of 3 |
| Collection table | PASSED | 5 of 5 |
| Full-text search | PASSED | 4 of 4 |
| Autocomplete | PASSED | 9 of 9 |
| Dropdown values | PASSED | 2 of 2 |
| New places | PASSED | 4 of 4 |
| Specimen search | PASSED | 6 of 6 |
| Mineral table | PASSED | 4 of 4 |
| Photo links | PASSED | 1 of 1 |
| Settings | PASSED | 1 of 1 |
| Phone database copy | PASSED | 10 of 10 |
| Wildcard search | PASSED | 4 of 4 |
| Search settings | PASSED | 2 of 2 |
| Month and year dates | PASSED | 4 of 4 |
| Associated minerals | PASSED | 2 of 2 |
| Legacy formatted text | PASSED | 3 of 3 |
| Validation | PASSED | 4 of 4 |
| Label sheets | PASSED | 6 of 6 |
| Label content | PASSED | 7 of 7 |
| Label design | PASSED | 5 of 5 |
| Label text | PASSED | 5 of 5 |
| Sync service address | PASSED | 2 of 2 |

## Specimen form layout

- PASSED: has every specified mineral field once
- PASSED: has every specified rock field once
- PASSED: has every specified fossil field once

## Browsing specimens

- PASSED: shows a record and moves between records
- PASSED: finds a specimen number
- PASSED: fields are read-only until Edit
- PASSED: also fits a small window

## Collection tab

- PASSED: sorts when a header is clicked, and reverses
- PASSED: searches as you type, and clears
- PASSED: scrolls sideways to the last column
- PASSED: double-click opens the specimen
- PASSED: shows an edit made in the Specimen tab
- PASSED: toggles, sets and clears flags
- PASSED: a flag survives a later edit

## Other

- PASSED: the guide puts the collection online and adds a phone
- PASSED: the guide explains a problem and lets the user go on
- PASSED: a second computer connects from the welcome page
- PASSED: a photo of the QR code can be read
- PASSED: explains other problems of the setup
- PASSED: gives up when the service does not start
- PASSED: the page for a key asks for no more than is needed
- PASSED: the setup and server/wrangler.jsonc install the same
- PASSED: a connect link can be read back, and others are refused
- PASSED: a wrong address is explained while connecting

## Selecting specimens

- PASSED: one, several, and a range
- PASSED: with checkboxes, and all or none
- PASSED: is kept while searching for more
- PASSED: columns stay right when a field is shown again

## Sync on the desktop

- PASSED: is set up by uploading the collection
- PASSED: sends an edit, and shows one from elsewhere
- PASSED: downloads into a new file, leaving the open one
- PASSED: a failed download leaves no file
- PASSED: shows a conflict, and uses the chosen value
- PASSED: devices can be added and cancelled, sync paused and ended
- PASSED: a device that was cancelled is told so
- PASSED: makes a backup when the app starts

## A phone

- PASSED: opened by the QR code only has to confirm
- PASSED: scans the code in the app
- PASSED: says so if a picture has no code
- PASSED: an iPhone is first told to use the Home Screen

## Editing specimens

- PASSED: adds a mineral using autocomplete
- PASSED: adds a rock and a fossil with a period
- PASSED: refuses a specimen number already in use
- PASSED: asks before discarding changes
- PASSED: buttons respond while suggestions are open
- PASSED: edits the month and year acquired
- PASSED: saves without disturbing untouched values
- PASSED: deletes after confirmation

## Printing labels

- PASSED: prints the page size that was chosen
- PASSED: takes standard and custom margins, and remembers them
- PASSED: refuses a sheet whose labels are too small
- PASSED: from the menu asks for a selection first

## Minerals tab

- PASSED: sorts, finds and shows formulas
- PASSED: adds a mineral, refusing a repeated name
- PASSED: edits and deletes

## Creating a database in the app

- PASSED: works from the welcome page, and is remembered
- PASSED: works from the File menu
- PASSED: does nothing if cancelled, and explains a failure

## Starting the app

- PASSED: offers to import when there is no database
- PASSED: reopens the last database
- PASSED: explains why an original database is not opened

## Label designer

- PASSED: places a field where it is dropped
- PASSED: moves and resizes, but not off the label
- PASSED: has a default font that a field can replace
- PASSED: allows very small type for one field
- PASSED: joins fields into one line
- PASSED: colors the text, all of it or one field
- PASSED: black for fluorescent paper is saved
- PASSED: sets the label size, standard or custom
- PASSED: saves a design, also one still being typed in
- PASSED: asks before losing changes

## Sync on the phone

- PASSED: needs a collection to download
- PASSED: downloads, and shows a change without any step
- PASSED: adds, edits and deletes specimens
- PASSED: keeps offline additions, and shows their new number
- PASSED: warns of changes that wait for long, and can export them

## Phone app

- PASSED: loads a copy of the database, then reopens it
- PASSED: searches with a wildcard and shows a specimen
- PASSED: searches by mass and by several fields
- PASSED: search fields and table columns can be chosen

## Default specimen number

- PASSED: is the sequence number
- PASSED: can be replaced

## Configuration window

- PASSED: changes a label in the form and the table
- PASSED: one name label replaces those of each type
- PASSED: hides a field but keeps its values
- PASSED: cannot hide a field that every specimen needs
- PASSED: resets a field to its default
- PASSED: labels a custom field and gives it a list
- PASSED: reorders, renames and deletes list values
- PASSED: refuses repeated values and warns about unsaved ones
- PASSED: Cancel changes nothing
- PASSED: keeps an edit in progress, and fits a small window
- PASSED: Color takes any text again once its list is empty

## Entering localities

- PASSED: a known place fills in the rest
- PASSED: a new nation and state are added if agreed
- PASSED: a declined nation is saved with the specimen only
- PASSED: cancelling the question saves nothing

## Windows release

- PASSED: keeps the names that lead to its settings
- PASSED: shows the version of the build in About

## iPhone app

- PASSED: is named My Collection
- PASSED: has its own bundle identifier

## Web app

- PASSED: is named My Collection and opens like an app
- PASSED: works offline with its own service worker
- PASSED: has an SQLite that reads UTF-16 (tool/build_sqlite_wasm.sh)

## Mac release

- PASSED: is named My Collection
- PASSED: has an open source license
- PASSED: ships a database without anyone's records
- PASSED: is not sandboxed

## Backups

- PASSED: are complete, and made once a day
- PASSED: older than the last 30 are deleted, but no other file is
- PASSED: that cannot be made are reported

## Settings of this computer

- PASSED: keep the other ones when one changes

## Label storage

- PASSED: starts with the standard design
- PASSED: saves, replaces and deletes designs by name
- PASSED: remembers how labels were last printed
- PASSED: survives damage, and changes of the configuration

## Label PDF

- PASSED: has pages of the exact size, as many as needed
- PASSED: replaces characters the font lacks
- PASSED: every style of every font can be measured and has accents

## Configuration storage

- PASSED: reads the original lists in order, without the placeholder
- PASSED: has default labels and shows every field at first
- PASSED: has the ten custom fields in order
- PASSED: keeps labels, hidden fields and lists
- PASSED: keeps the original format of lists, and other settings
- PASSED: does not change specimens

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

## Photos of a specimen

- PASSED: are linked, reported if missing, and unlinked

## Import of the real database

- SKIPPED: keeps every specimen and every value

## Label data

- PASSED: lists name, locality and number

## Setup of the online service

- PASSED: installs a service that works, and again without loss
- PASSED: explains a wrong key

## Sync

- PASSED: a new device gets the whole collection
- PASSED: nothing is noted or sent until sync is set up
- PASSED: additions, changes and deletions go both ways
- PASSED: settings and label designs are synced, print settings are not
- PASSED: saving without a change sends nothing

## Sync conflicts

- PASSED: changes to different fields are both kept
- PASSED: of two values for a field the user chooses
- PASSED: photo links from both devices are kept
- PASSED: a specimen deleted on one device and changed on another is kept
- PASSED: specimens added offline get different numbers
- PASSED: a number is not used again after its specimen was deleted
- PASSED: the same specimen number typed twice is told apart
- PASSED: specimen numbers can be exchanged
- PASSED: a mineral received does not take the place of one deleted

## Sync with failures

- PASSED: changes wait while there is no connection
- PASSED: nothing is changed during an edit
- PASSED: records of a newer version of the app are refused
- PASSED: random changes on four devices end the same (memory, 1)
- PASSED: random changes on four devices end the same (memory, 2)
- PASSED: random changes on four devices end the same (memory, 3)
- PASSED: random changes on four devices end the same (memory, 4)
- PASSED: random changes on four devices end the same (memory, 5)
- PASSED: random changes on four devices end the same (memory, 6)
- PASSED: random changes on four devices end the same (service, 1)
- PASSED: random changes on four devices end the same (service, 2)
- PASSED: random changes on four devices end the same (service, 3)
- PASSED: random changes on four devices end the same (service, 4)
- PASSED: random changes on four devices end the same (service, 5)
- PASSED: random changes on four devices end the same (service, 6)

## New database

- PASSED: has no specimens or places, but has the reference tables
- PASSED: numbers specimens from 1
- PASSED: never replaces an existing file

## Database upgrade

- PASSED: from version 100 adds sequence numbers and keeps specimens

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

## Dropdown values

- PASSED: periods come from geologic_time
- PASSED: the collection owner is remembered

## New places

- PASSED: are added with nation, state, city and county
- PASSED: are not added when a known place already covers the entry
- PASSED: nations and states can be added
- PASSED: a known place supplies its state, city and county

## Specimen search

- PASSED: without criteria finds everything
- PASSED: plain text matches the whole value, ignoring case
- PASSED: * matches any text
- PASSED: several fields must all match
- PASSED: mass between a min and a max, skipping blanks
- PASSED: returns the asked-for fields, sorted

## Mineral table

- PASSED: sorts by every column
- PASSED: adds, edits, searches and deletes
- PASSED: search lists names that start with the text first
- PASSED: counts the specimens that use a name

## Photo links

- PASSED: are added in order without repeats, and removed

## Settings

- PASSED: remember the last database and survive damage

## Phone database copy

- PASSED: (files) copies the database, leaving the original unchanged
- PASSED: (files) keeps the old copy if the new file is unusable
- PASSED: (files) keeps edits and the sync key, and can be exported
- PASSED: (files) refuses an original SASKlithic database
- PASSED: (files) remembers the search settings
- PASSED: (browser) copies the database, leaving the original unchanged
- PASSED: (browser) keeps the old copy if the new file is unusable
- PASSED: (browser) keeps edits and the sync key, and can be exported
- PASSED: (browser) refuses an original SASKlithic database
- PASSED: (browser) remembers the search settings

## Wildcard search

- PASSED: * is any text and ? one character
- PASSED: % _ and \ are taken literally
- PASSED: blank text searches nothing
- PASSED: a range reads amounts and ignores the rest

## Search settings

- PASSED: default to number, name, location and mass
- PASSED: are kept as JSON, skipping unknown fields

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

## Label sheets

- PASSED: pre-cut sheets have the number of labels on the package
- PASSED: labels on Avery 5160 start where the sheet is cut
- PASSED: plain paper is divided to suit the design, margins and gaps
- PASSED: counts pages, also from a partly used sheet
- PASSED: a smaller design is centred, a larger one refused
- PASSED: are kept exactly as JSON

## Label content

- PASSED: has the values of the specimen
- PASSED: is blank for a missing value, with the text before it too
- PASSED: the full locality leaves out missing parts
- PASSED: joined fields follow each other without gaps
- PASSED: a missing joined field goes with its separator
- PASSED: abbreviates states and nations, or gives the full name
- PASSED: offers shown fields under their configured labels

## Label design

- PASSED: is kept exactly as JSON, with its fonts
- PASSED: saved before there were colors is black on white
- PASSED: text has its own color or the default, and none if it glows
- PASSED: keeps its proportions on another size
- PASSED: the standard design lies within its label

## Label text

- PASSED: keeps its size if it fits, and wraps between words
- PASSED: shrinks to fit
- PASSED: ends in an ellipsis if it cannot fit
- PASSED: may be chosen smaller than the size it shrinks to
- PASSED: keeps the lines of notes

## Sync service address

- PASSED: is completed, and must be encrypted unless local
- PASSED: works with the real service
