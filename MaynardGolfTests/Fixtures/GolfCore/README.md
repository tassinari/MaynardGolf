# GolfCore fixtures

Responses for `GolfCoreResponse` and `GolfCoreCourseRatingProvider` tests (20-course-search CS-TS-02, 03). No test calls GolfCore.

- `search-pine-valley.json`, `course-pine-valley.json`: **live** responses captured on 28 Nov 2026 by the spike (#295), without an API key (GolfCore still answered key-less calls then). Phone and address are blanked; nothing else is changed.
- Everything else is **built from the API guide's examples**: `course-layouts.json` (three layouts, one 9-hole; one tee name for M and F; a null gender), `course-nine-hole.json` (only a 9-hole layout), `course-empty-card.json` (no hole card: falls back to the course's `hole_count`), `course-bad-numbers.json` (null, out-of-range and two-decimal numbers, an unknown field), `search-empty.json`, `search-too-far.json` (the match is 7.2 miles away), the `error-*.json` bodies, and `changed-shape.json` (a shape the mapper doesn't know).

Never put an API key, account data or a `X-RateLimit` value from a keyed call in these files. Add a new fixture to the `MaynardGolfTests` target's resources so tests read it from the bundle.
