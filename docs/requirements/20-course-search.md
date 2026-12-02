# 20 — Course search and rating lookup

**Artboards:** Find course, Find course — choose tees, Find course — course rating needed (iPhone C). The screens are in 19-handicap-screen §4 (HS-FC); this file is the data behind them.
**Entry:** Add score › **+ Add** › Find course (19-handicap-screen HS-AS-04).
**Story:** [#287](https://github.com/tassinari/MaynardGolf/issues/287); spike [#295](https://github.com/tassinari/MaynardGolf/issues/295).

## 1. Overview
A golfer adding a course played away from Maynard finds it by typing a few letters. The **course list** comes with the app (no network); the **rating and slope** come from the GolfCore Course Data API only when the golfer taps a course. Anything GolfCore can't answer ends in the rating sheet, where the golfer types the numbers from the scorecard, so the feature never dead-ends.

Sources:
- **Course list:** [opengolfapi/data](https://github.com/opengolfapi/data) (US courses: id, name, city, state, holes, coordinates; **ODbL 1.0**). It has no rating or slope.
- **Ratings:** GolfCore, `https://api.golfcore.org/v1`, Free plan. Its guide (`golfcoreapi.txt`) is kept by the owner, not in the repository.

## 2. Spike results (#295)
Measured on 28 Nov 2026 against OpenGolf **v2.1.0** (15,667 courses, every row `US`).

| Question | Result |
|----|----|
| Data | 15,667 rows; every row has a name, state and coordinates; 214 have no city. `holes` is unreliable (13, 14 and 12 are the commonest values; 1,644 are empty), so it's kept but never trusted. Maynard is in it as "Maynard Golf Course". |
| Size | The compact list (id without dashes, name, city, state, holes, latitude and longitude to 4 decimals, tab-separated) is 1.45 MB as text and **0.69 MB** raw-deflated. The app ships the deflated file (CS-DIR-02). |
| Index | A **sorted token array** with binary search: 83,383 word tokens from the names and cities, built in **~90 ms** (M-series Mac, `-O`). With each course's words precomputed and only the top 20 kept, the worst query ("go", 10,300 matches) takes **2.8 ms**; typical ones ("pine val", "st acres", "hudson") under 0.2 ms. Well inside the 16 ms budget with room for a slower phone, so no trie (CS-SR-04). |
| GolfCore search | `GET /v1/courses?q=pine valley&near=39.7876,-74.9682&radius=5&coverage=rated&limit=5` returned Pine Valley Golf Club at 0.4 miles. `coverage` is an **object of five flags** (`contours`, `traced`, `scorecard`, `rated`, `wind`), not a string. Results also carry `url`, `app_url`, `architect`, `year_built`, `native_name`, ignored. |
| GolfCore course | `GET /v1/courses/pine-valley-golf-club-us` returned one layout whose `name` is the **course's own name** (the guide says null for a one-course club: both are handled), with 18 `holes` and five tees (Back M 76.6/155, Regular M 73.6/153, Regular F 80.1/155, Senior F 77.5/155, Senior M 71.9/150). Layouts carry no `hole_count`. |
| GolfCore errors | An unknown slug answers **404** `{"error":"not_found","detail":"No course carries that slug"}`. |
| Keys | Today GolfCore still answers **without a key**, with `Deprecation` and `Sunset: Fri, 04 Dec 2026` headers: after that, key-less calls answer 401 and the app falls back to the rating sheet until the owner adds the key (CS-RT-07). |
| Fixtures | `MaynardGolfTests/Fixtures/GolfCore/`: the live search and course responses above (no key was used or stored), plus fixtures built from the guide for several layouts, both genders on one tee name, a null gender, a 9-hole layout, missing or out-of-range numbers, and each error body. |

Still open: how `near` and `coverage=rated` behave for more Massachusetts courses; checked with the key once the owner adds it (CS-TS-05).

## 3. Course list on the device
| ID | Requirement |
|----|-------------|
| CS-DIR-01 | `tools/make-course-directory.py` turns an OpenGolf release's `opengolfapi-us.csv.gz` into the app's course list. It downloads the release it's pinned to and checks the file against the release's `SHA256SUMS`; a local copy (`--csv`) is accepted only when its SHA-256 is the pinned release's `.csv.gz` or `.csv` (`SOURCE_SHA256`, `CSV_SHA256`), so an old or edited file can't be stamped with the pinned tag and pass `--check` (#307's review). It keeps only id, name, city, state, holes, latitude and longitude, and writes the resource with a header naming the release tag and the source's SHA-256. `--help`, a README next to it. |
| CS-DIR-02 | The resource is `MaynardGolf/CourseSearch/CourseDirectory.tsv.deflate`: raw DEFLATE of UTF-8 lines, the first a `#` header (format version, release tag, source SHA-256, row count), then one course per line: `id` (32 hex digits), name, city, state, holes (empty when unknown), latitude, longitude, tab-separated. Target ≤ 1.5 MB in the app (0.69 MB for v2.1.0). It carries the ODbL attribution in its header. |
| CS-DIR-03 | **Updates come only with app releases.** The app never downloads the list. Before each release the tool is run against the newest OpenGolf release (its pinned tag raised) and the regenerated resource committed. `make-course-directory.py selftest`, run by `scripts/build.sh`, fails when the bundled resource doesn't match the tool's pinned tag, its recorded row count, or its own checksum, so a stale or hand-edited list can't ship. A course missing from the list is added with **Add manually** (HS-FC). |
| CS-DIR-04 | The home course is never offered: entries within 1 km of the course data's coordinate (X-16) are left out of search, because Maynard rounds already count (HS-AS-05). |

## 4. Search
| ID | Requirement |
|----|-------------|
| CS-SR-01 | Search matches the **start of any word** of the course's **name or city**: every typed word must start a word of either, ignoring case and diacritics, removing straight and curly apostrophes before splitting on other punctuation ("marys", "mary's", "mary’s" and "mary" find "St. Mary's"; "oneill" finds "O'Neill"; "st acres" finds "Stow Acres"; "hudson" finds courses in Hudson). |
| CS-SR-02 | Fewer than 2 characters (after trimming) lists nothing. At most **20** results. |
| CS-SR-03 | Ranking: (1) the name **starts with** the typed words, (2) every typed word starts a word of the name, (3) a typed word matched only the city; then A–Z by name, then city. If location is **already** authorized, courses within 50 miles come first inside each tier; the app never asks for it (X-17). |
| CS-SR-04 | `CourseDirectory` (pure, 100 %) is a sorted array of normalized word tokens searched by binary search, seeded with the typed word that has the fewest matches. Each token records whether it's the name's first word, another name word or only a city word, so a one-word search (the slowest: "go" matches ~10,000) ranks without string work; longer searches check the other words against each course's precomputed words. Each course's A–Z place is precomputed, so ranking sorts integers. Budget: ≤ 16 ms per keystroke on an iPhone 17e with the full list, built off the main actor in ≤ 300 ms; `BundleCourseDirectoryTests` guards it on the full list in the (unoptimized) test build. |
| CS-SR-05 | `CourseDirectoryStore` (on `AppDependencies.courseDirectory`) loads and inflates the bundled resource off the main actor once, and serves searches; tests and previews inject a small fixture list. |

## 5. Rating lookup
| ID | Requirement |
|----|-------------|
| CS-RT-01 | Every lookup goes through `CourseRatingProviding` (`AppDependencies.courseRatings`): `ratings(for: CourseDirectoryEntry) async throws(CourseRatingFailure) -> CourseRatingAnswer`, where the answer is `.rated([RatedLayout])` (each layout with its `RatedTee`s: name, gender, rating, slope) or `.noRating`. |
| CS-RT-02 | **Find:** `GET /v1/courses?q={name}&near={lat},{lng}&radius=5&coverage=rated&limit=5`. **Match** (`GolfCoreMatch`, pure): the nearest result within 5 miles whose normalized name has the same words as the picked course's, or one name's complete word list appears as a contiguous run in the other ("Pine Valley" matches "Pine Valley Golf Club"; "Hill" does not match "Thornhill"). No such result is **no rating**. |
| CS-RT-03 | **Ratings:** `GET /v1/courses/{slug}`. A layout is 18 holes when its `holes` card has 18 entries, or, with an empty card, when the course's `hole_count` is 18. Only 18-hole layouts are offered. |
| CS-RT-04 | A tee is offered only with both numbers and within the WHS ranges: rating 50.0…85.0 (one decimal) and slope 55…155 (DM-OC-04, 05). A tee is identified by **name and gender**. A course left with no offered tee is **no rating**. |
| CS-RT-05 | A layout's display name is null when it's null, empty, or equal to the course's name (ignoring case); otherwise the saved course is named "{Course} {Layout}", trimmed to 60 characters at a word boundary (DM-OC-02). |
| CS-RT-06 | `GolfCoreCourseRatingProvider` (actor) is the only type that sends requests; it decodes through the pure `GolfCoreResponse` (the JSON, URLs, matching, tee filter and status mapping, 100 %) over an injected `HTTPTransport` (`URLSessionTransport` live), with a 10 s timeout per request. At most **two** requests per lookup: a cached answer, then a back-off, are checked first. A network error is `timeout` or `offline`. |
| CS-RT-07 | **No API key is sent yet.** Requests carry no `Authorization` header. One marked spot in `GolfCoreCourseRatingProvider` is where the owner adds `Authorization: Bearer {key}` from the gitignored `Config/Secrets.xcconfig` (`GOLFCORE_API_KEY`). The key is never committed, logged or put in an issue. |
| CS-RT-08 | Tests and previews inject `MockCourseRatingProvider`; UI tests choose it with `-uiTestMockCourseRatings found\|tees\|layouts\|none\|limited\|quota\|fail\|slow` (`tees` is the board's five tees plus White for women; `slow` answers `tees` after 1.5 s). **Any UI test without the argument gets `fail`**, so no test calls GolfCore. |

## 6. Failures and back-off
| ID | Requirement |
|----|-------------|
| CS-FB-01 | **No rating:** no match within 5 miles, a 404, or no offered tee (CS-RT-03, 04). The rating sheet says "Rating Not Found" (HS-FC). |
| CS-FB-02 | **Failure:** 400, 401, 429, any 5xx, a timeout, no network, or a response the mapper can't read. The rating sheet says "Could Not Connect" (HS-FC). There's no automatic retry while the golfer waits. |
| CS-FB-03 | After 429 `rate_limited`, GolfCore is skipped until `Retry-After` seconds have passed. After 429 `quota_exceeded`, or **any** response with `X-RateLimit-Remaining: 0` (a 200 or a 429 `rate_limited` alike), it's skipped until `X-RateLimit-Reset` (never shortened), stored on the device so it holds across launches. The back-off is checked before **every** request, so a search that uses up the quota stops the lookup before its second request (#308's review). After a 401, it's skipped for the rest of the session. A skipped lookup is a failure (`skipped`, CS-FB-02) with no request. The rules are the pure `GolfCoreBackoff`; the quota time is kept in `UserDefaults` (`golfCore.quotaUntil`, `GolfCoreBackoffStore`). Without `Retry-After` the wait is 60 s; without `X-RateLimit-Reset`, a day. |
| CS-FB-04 | Errors are logged with the status and `error` code only: no course name, no key. |

## 7. Cache
| ID | Requirement |
|----|-------------|
| CS-CA-01 | `CourseRatingCache` (actor) keeps each lookup's answer (the layouts and tees, or "no rating") with the time it was saved in `CourseRatingCache.json` in Application Support, keyed by OpenGolf id; never in CloudKit. UI tests and previews keep it in memory. |
| CS-CA-02 | A rated answer is reused for **60 days**, a "no rating" answer for **7 days**; a cached course makes no request. Failures aren't cached. A corrupt cache file is discarded. |

## 8. Plan limits and risks
| ID | Requirement |
|----|-------------|
| CS-PL-01 | The Free plan allows **500 requests a month and 10 a minute, shared by every install** on the account; a new course costs two. Calls refused with 401 or 429 aren't counted; a 5xx gives its request back. |
| CS-PL-02 | **Known risks for the owner before release:** a key in the app can be extracted and spent (the guide says to call GolfCore from a server instead), and the shared quota allows about 250 new-course lookups a month for all users together. `CourseRatingProviding` keeps a move to a server, or a paid plan with a cap, to one type. |

## 9. Testing
| ID | Requirement |
|----|-------------|
| CS-TS-01 | `CourseDirectory`: tokenizing, diacritics, name and city, ranking tiers, the location tier, the 20 limit, short queries, the home course left out, and the budget measured on the full list. |
| CS-TS-02 | `GolfCoreResponse` against the fixtures: one layout, several layouts, M and F on one tee name, null gender, a 9-hole layout, null or out-of-range numbers, unknown fields ignored, each error body, a changed shape → a typed error, never a crash. `GolfCoreMatch`: nearest within 5 miles, the name rules, nothing close enough, no results. |
| CS-TS-03 | `GolfCoreCourseRatingProvider` over an injected transport: the URLs and parameters, no `Authorization` header, every status and `error` code, and the back-off with an injected clock. |
| CS-TS-04 | `CourseRatingCache`: hit, the 60- and 7-day expiries, a corrupt file. `make-course-directory.py selftest` in CI. |
| CS-TS-05 | **Manual**, once the key is added: one live lookup of a Massachusetts course, recorded in a PR. |
