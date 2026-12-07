# 13 — iCloud Sync (CloudKit backup)

**Scope:** non-UI plus one Settings row. Players, rounds, scores and photos are backed up to the user's **private iCloud database** through SwiftData's CloudKit integration. A new or restored device signed in to the same Apple Account gets all data back automatically, and two devices on the same account stay in sync.
**Replaces:** v1 Import / Export (zip backup), which is removed in v2 (02-settings §5).
**Depends on:** 12-data-model (the schema must be CloudKit-compatible, §3 below).

## 1. Behavior
| ID | Requirement |
|----|-------------|
| IC-BH-01 | Sync is **automatic and always on** when the device is signed in to iCloud with iCloud Drive / app iCloud access enabled. There's no in-app on/off switch. |
| IC-BH-02 | The app works fully **offline and signed out**. Data stays in the local store and syncs when iCloud becomes available. Nothing in the UI waits on sync. |
| IC-BH-03 | **Fresh install with existing iCloud data:** the data arrives in the background. While the store is empty and an import is in progress, Home's fresh-install state shows a non-blocking "Restoring from iCloud…" line under the empty-state message (*inferred*; no design). |
| IC-BH-04 | **First launch:** the app starts with an empty store (12-data-model §8). Whatever is in the user's iCloud database downloads into it; nothing local is uploaded first. |
| IC-BH-05 | **Two devices:** edits on either device appear on the other. Conflicts resolve last-writer-wins per record (CloudKit default). Two in-progress rounds at once are allowed (X-14), so two devices scoring different rounds is fine. |
| IC-BH-06 | Trash membership (`Round.deletedAt`) syncs as round data: moving a round to Trash removes it from active screens on other devices while keeping its cards. Permanent removal from Deleted rounds syncs the record/card deletions. |
| IC-BH-07 | Settings stored in UserDefaults **don't** sync; they're per device. Marquee player is stored on Player (DM-PL-11), so it syncs with player data even though it is selected in Settings, including all-false / None. Importing an all-false store never re-applies the first-player default. The empty-store default is local: if a player is created before restoration finishes on a new device, that locally created player remains the default even if restored players all have false flags. #96 must include this restore race in its two-device QA; this story adds no account-wide selection record or restore-completion state. |

## 2. Settings status row
| ID | Requirement |
|----|-------------|
| IC-ST-01 | *Inferred (no design):* a row in Settings › About, "iCloud backup", with a trailing status: "On", "Signed out of iCloud", "iCloud storage full", "Syncing…" or "Sync error". Tapping it does nothing when On. Otherwise it opens a short explanation with a button to open the Settings app. |
| IC-ST-02 | Status comes from an injected `CloudAccountProvider` (wraps `CKContainer.accountStatus()` and the persistent-store sync event notifications; `LiveCloudAccountProvider` observes account changes and mirroring events, and `MockCloudAccountProvider` supplies `-uiTestCloud on\|signedOut\|storageFull\|syncing\|syncError\|importing`), so the row is unit-testable. No account maps to Signed out; restricted, indeterminate and temporarily unavailable accounts map to Sync error. |

## 3. Data model constraints for CloudKit (applies to 12-data-model)
| ID | Requirement |
|----|-------------|
| IC-DM-01 | `ModelConfiguration(cloudKitDatabase: .private("iCloud.{bundle id}"))` for the live container. In-memory and seeded test containers use `.none`. |
| IC-DM-02 | **No `@Attribute(.unique)`.** CloudKit doesn't support unique constraints. `id` stays a plain stored property, and uniqueness is enforced by the app (IC-DM-06). |
| IC-DM-03 | Every stored property is **optional or has a default value**. Every relationship is **optional** (`[RoundEntry]?`, `Player?`, `Round?`) with an inverse. Delete rules stay as in 12-data-model §7. |
| IC-DM-04 | Player photos move from `Documents/pics/` files into the model as `@Attribute(.externalStorage) photoData: Data?` (the cropped square photo, JPEG, max 1024 × 1024 px, about 200 KB) so they sync. `PhotoEncoder.squareJPEG` encodes the Move and Scale crop; `PlayerPhotoModel` hands the bytes to the player form/repository, and avatars read `photoData`. No file migration is needed: first-launch cleanup removes the old `pics` folder. |
| IC-DM-05 | The `strokes: [Int?]` array and the Codable `WeatherSnapshot` are stored as attributes. They're fine for CloudKit as long as they stay small (an entry's strokes are under 100 bytes). |
| IC-DM-06 | **Duplicate handling:** after a CloudKit import, a `DuplicateResolver` merges records that share an `id` (keep the greatest optional `modifiedAt`, with nil older than dated edits and ties broken by the persisted optional `syncRecordID` UUID, initialized on creation and shared across devices; re-point relationships before deleting extras). A surviving child retains non-nil parent links and inherits a missing required parent from the losing copy; OutsideScore.course preserves the newest nil because course deletion intentionally clears it. Round card invariants are checked before mutation; a conflicting or incomplete round alone is deferred, without blocking unrelated repair or token advancement. Deferred round identities retry on later passes and are rediscovered by a first-pass scan after restart. All six entities participate, including RoundTeam, OutsideCourse and OutsideScore. Repositories stamp locally inserted/changed records with the injected clock in the same save. `HistoryProcessor` sends imported inserted/updated identities to `BackgroundStore` before publishing changes or advancing its token; a failed repair still publishes imported changes while leaving the token and history unchanged for retry. Only touched/deferred logical identities are fetched for repair after the initial round scan; deleted imports are filtered by a fetch before reading model data. The selector operates on value metadata and is deterministic and idempotent. Indistinguishable legacy ties (same timestamp and missing or equal record UUID) are deferred until a dated edit or a distinct imported UUID breaks the tie; local SQLite identifiers never decide which shared row to delete. |
| IC-DM-07 | **Schema changes after release must be additive** (new optional properties or new models). Renames and deletes need a new version with a lightweight migration and are avoided. The CloudKit schema is promoted to Production before each App Store release (TestFlight / release checklist). |
| IC-DM-08 | The development CloudKit schema is initialized from the SwiftData models in a debug-only step (`-initializeCloudKitSchema` launch argument on a signed-in debug device build, before the SwiftData container opens), never at runtime in release builds. |
| IC-DM-09 | **Marquee normalization** (DM-PL-11…14, story #197): CloudKit may import several flagged Player records from independent offline selections; record-level last-writer-wins alone cannot enforce a cross-record invariant. After duplicate-id merging, resolve flagged players deterministically by earliest `createdAt`, then ascending UUID string. Home and Settings expose at most that one effective selection immediately, even before repair saves. The repository clears losing flags in one save, never promotes an all-false store, and observes the repaired changes normally. Repair is idempotent; a save failure retains the single effective presentation and retries on the next normalization pass, logging under IC-ER-01. Local selection failures still roll back to the prior choice (DM-PL-13). This tie-break applies to conflicting true flags, not to ordinary user selection. It deliberately keeps the bool-only model requested in #197: there is no cross-record selection timestamp, so simultaneous offline choices converge deterministically rather than promising account-wide last-selection-wins. `MarqueeSelection` is shared by Home, Settings and `PlayerRepository.normalizeMarquee()`, called after each history pass; failure is logged and retried on the next pass. Live sync and restoration QA remain with #96. |

## 4. Errors
| ID | Requirement |
|----|-------------|
| IC-ER-01 | Sync errors never show alerts during play. They only change the Settings status (IC-ST-01) and are logged with `os_log` (no analytics, X-13). |
| IC-ER-02 | **iCloud storage full:** local saves keep working; the status row says "iCloud storage full". |
| IC-ER-03 | **Account change** (a different Apple Account signs in): the local store is kept as-is and syncs to the new account (SwiftData default). *Inferred*; confirm with QA. |

## 5. Entitlements and setup
| ID | Requirement |
|----|-------------|
| IC-EN-01 | iCloud capability with **CloudKit**, container `iCloud.{bundle id}`; **Background Modes › Remote notifications** for silent push sync. |
| IC-EN-02 | The privacy policy (https://maynardgolf.tassinari.org/privacy) states that data is stored in the user's own iCloud account, and the developer can't read it. |

## 6. Testing
| ID | Test |
|----|------|
| IC-TS-01 | Unit: every model passes a **CloudKit-compatibility check**: no unique attributes, every property optional or defaulted, every relationship optional with an inverse (reflection over `Schema` entities; fails the build if someone adds a non-compatible property). |
| IC-TS-02 | Unit: `DuplicateResolver`: two Players / Rounds / RoundEntries with the same `id` merge into one; relationships re-pointed; newest values kept; no-duplicate input unchanged. |
| IC-TS-03 | Unit: `CloudAccountProvider` states → the Settings status text, for every account status and sync event (fake provider). |
| IC-TS-04 | Unit: the cropped photo is at most 1024 × 1024 px, stored as JPEG in `photoData`, and reads back; removing the photo sets it to nil. |
| IC-TS-05 | Unit: the live container factory uses `.private(…)`; test factories use `.none` (no test ever touches iCloud). |
| IC-TS-06 | Manual QA (TestFlight, two devices, same Apple Account): create a player and round on A → appears on B; move a round to Trash on B → hidden from active screens and visible in Trash on A; permanently delete it from Trash → record/cards gone on both; offline edits sync on reconnect; fresh install restores everything including photos. Recorded in the TestFlight checklist. Re-initialize the development schema for all six modifiedAt/syncRecordID fields and promote it before release. Include offline duplicate-parent repair on both devices, verifying child re-parenting/deletions cannot cascade away scores on the peer. |
| IC-TS-07 | Marquee normalization: independent offline selections, equal creation dates, duplicate ids merged first, all-false / None, idempotent second pass and repair-save failure / retry; at most one effective choice is ever presented. With sync (#96), manual two-device QA covers selection, clearing, deletion and conflicting offline selections. |
