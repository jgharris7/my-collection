# Plan: one collection on every device

Status 2026-12-31: **stages 1–4 are built and pass their automatic tests**, on copies.
The service is online and an iPhone is connected. A new user sets it up with the guide in
the app instead of a terminal, and phones connect with a QR code. Not tried yet: a real
Android phone and a Mac. Stage 5 has not been started. `README.md`
says how to use what is built.

## Goal

1. Add, edit and search the collection on a PC, Mac, iPhone and Android phone.
2. Fill in a new specimen from a photo of its label.

## Requirements that must always hold

- **Works fully without the host.** Every PC and Mac has the complete collection in
  the present `my_collection.db` format. Sync is a setting; with it off, the
  desktop app works exactly as it does today.
- **Works offline.** Every device searches and edits its own copy and syncs later.
- **No change is lost silently.** If two devices change the same field, the user
  chooses which value to keep.
- **Private.** Only paired devices can read or change the collection. No keys or
  collection data go into the public repository.
- **Tested on copies.** The live database is not used until the user agrees.

## How it fits together

```
PC app ──┐
Mac app ─┼── changes only ──► sync service ──► online database
Phones ──┘                    (Cloudflare Worker)  (Cloudflare D1, SQLite)
   each with its own complete copy      │
                                        └──► AI service (label photos, stage 5)
```

The phone app stays a web app published on GitHub Pages: no app store and no
reinstalling every 7 days. The same one serves iPhone and Android.

### Online database

One table holds everything as numbered records, so one piece of code syncs all kinds:

`record(kind, id, version, deleted, data)`: `data` is the record as JSON.

- Kinds: specimen (with its geology and fossil details), mineral, rock, location,
  nation, state, contact, setting (labels, lists, label designs), photo link.
- `version` comes from one counter that rises with every change. A device asks for
  "everything after version N", so a sync reads only what changed.
- Deleted records are kept, marked as deleted, so that other devices learn of it.

### On each device

A new schema version (102) adds a table with each record's online id, the last
synced version and value, and whether it has changed since. Triggers fill it in, so
the existing code for saving, flagging and deleting needs little change.

- **Sync runs** when the app opens, shortly after a save, when the connection
  returns, every few minutes while open, and on a **Sync now** button.
- **Different fields changed on two devices:** both changes are kept.
- **Same field changed on two devices:** the other device's value is used, and the app
  lists both so that the user can choose.
- **Deleted on one, edited on another:** the edit is kept and listed.

### Sequence and specimen numbers

Two devices can add specimens while offline, so a number is only final when the sync
service has accepted it.

- An offline specimen shows its number as **provisional**. It becomes final at the
  next sync and may change.
- If the specimen number was left at its default, it changes with it. A specimen
  number the user typed is never changed.
- If two devices typed the same specimen number, one becomes "X-2" and is listed.
- The app warns before printing a label that has a provisional number.

### Access

- The user creates the Cloudflare account and types its secrets themself.
- Each device is paired once with a short-lived code shown on a device that is
  already paired. It then has its own key; a lost phone's key can be cancelled.
- The sync service is small and uses ordinary SQL, with the Cloudflare parts kept
  apart, so that it can be moved to another host or to the user's own computer.

### Backups

- The PC app saves a dated copy to a folder the user chooses (OneDrive), at most
  once a day, and keeps the last 30.
- Cloudflare can restore its database to any point in the last 7 days (free plan).
- `my_collection.db` itself should move out of OneDrive once sync is on: OneDrive
  and an open database file do not mix well. OneDrive then holds only the backups.

## Stages

Each stage is useful on its own, is tested and committed, and ends with the user
trying it. The next begins only when the user agrees.

| Stage | Result | The user's part |
|---|---|---|
| 1. Sync service | Online database, pairing, tests; runs on this computer first | Create the Cloudflare account |
| 2. PC and Mac sync | Both computers stay the same; backups; sync on/off | Try with a copy, then agree to use the live database |
| 3. Phone sync | The phone fetches changes itself; still search only | Pair the phones |
| 4. Phone editing | Add, edit and delete on the phone, offline too | Try on a real iPhone and Android |
| 5. Label scanning | A photo of a label fills in the form | Open an AI account with a spending limit; supply 20–30 label photos |

Later, not in this plan: showing photos on every device. There are 207 (102 MB),
now stored as paths on the PC. Until then their links sync, and a device without the
file says so.

### Stage 1: sync service

- New folder `server/`: the service, its database schema and its tests.
- Requests: pair a device, cancel a device, fetch changes after N, send changes.
- A change is refused if the record has moved on since the device last saw it; the
  device then merges and sends it again.
- **Done when** automatic tests show that: unpaired devices get nothing; simultaneous
  changes are never lost; numbers are never given out twice; the first upload of a
  copy of the real collection stays inside the free limits, by measurement.

### Stage 2: PC and Mac sync

- Schema 102, a sync engine in `lib/src/data/sync/` with no user interface or
  platform code (phones use it too), Settings > Sync, and a status in the window.
- The first device uploads the collection; later ones download it.
- **Done when** tests with several simulated devices, making random changes with the
  connection failing at random, always end with identical collections; and the app
  passes all of today's tests with sync off.

### Stage 3: phone sync

- The web app uses the same sync engine in place of choosing a file. Choosing a
  file stays available for use without a host.
- **Done when** a change on the PC appears on the phone without any manual step.

### Stage 4: phone editing

- A phone form with the same fields, labels, lists and checks as the PC form.
- Unsynced changes are marked, and can be exported to a file. iOS may clear a web
  app's storage, so the app asks for lasting storage, syncs after every save and
  warns if changes have waited more than a day.
- **Done when** specimens added offline on a real iPhone and Android reach the PC.

### Stage 5: label scanning

1. **Trial first.** Read 20–30 real labels, some difficult, with two or three AI
   services. Report accuracy per field and cost per label; the user chooses.
2. **Add specimen > From a label:** take a photo or choose one. It is made smaller on
   the phone and goes through the sync service, which holds the AI key.
3. The answer is matched with the collection's own minerals, varieties, nations,
   states and places. "Pa." becomes "Pennsylvania".
4. The form opens with the photo beside it. Uncertain values are marked, unreadable
   ones are blank, and nothing is saved until the user taps **Save**.
5. Without a connection the photo waits. A daily limit on scans guards the cost.
- Text on a label is only ever data: it cannot make the app do anything.

## Expected use of the free plan

Limits checked 2026-12-31: 100,000 database rows written, 5 million read and
100,000 requests a day; 500 MB per database. Measured with
a copy of the real collection in Cloudflare's own runtime on this computer.

| | Rows written | Rows read |
|---|---|---|
| First upload: 9,024 records | 21,436, once | 63,400 |
| Edit one specimen | 5 | 17, and 3 for each other device |
| Sync with nothing new | 0 | 2 |
| Set up another device | 4 | 9,062, once |

Over a limit, syncing waits until the next day (midnight UTC) and nothing is
charged. The free plan also allows only 10 ms of computing per request, so the
service must send and receive changes in small groups.

## Risks

| Risk | What the plan does |
|---|---|
| A mistake syncs to every device | Daily backups on the PC; 7-day restore online |
| Cloudflare changes its prices or terms | Complete local copies; service can be moved |
| A phone loses unsynced changes | Sync after every save, warnings, export |
| Two versions of the app disagree | The service refuses versions that are too old, with a clear message |
| Labels are misread | Trial first; the user checks every one |
| Privacy | The collection, with values and localities, is stored by Cloudflare; label photos go to the AI company. Fields to leave out can be chosen in stage 1 |

## Decisions

Assumed when the user asked for stages 1–4 without other wishes: the whole collection,
including cost and value, may be stored with Cloudflare; numbers may be provisional
until they sync; one person uses it, with several devices.

Still open: Which AI company, after the trial in stage 5?
