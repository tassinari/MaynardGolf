# App Store data

`appstore.store` is the SwiftData store `scripts/screenshots.sh` shows by default (#400). It's generated; never
edit it by hand. **It stays on this Mac:** the store holds the golfers' real photos and the repository is public, so
the store, `.appstore_SUPPORT/` and the photos in `avatars/` are gitignored. A fresh checkout makes its own:
`scripts/screenshots.sh` runs `scripts/make-appstore-store.sh` when the file is missing (without photos, the golfers
show initials).

**What's in it** (`MaynardGolf/Data/Fixtures/AppStoreStoreBuilder.swift`):
- Four golfers: Mark Tassinari (the marquee golfer), Scottie, Phil and Tiger, with photos from `avatars/`
  (file names in [avatars/README.md](avatars/README.md)).
- 25 finished rounds, one every six days up to 3 days before 1 June 2026 (the screenshots' fixed date): 9 and
  18 holes, stroke play, singles matches and best-ball matches with handicaps. Mark plays 23, Scottie 21, Phil 20
  and Tiger 21.
- One outside score for Mark: 88 at Stow Acres (North), white tees (rating 70.7, slope 127), 17 days before
  1 June. Its differential, 15.4, is his lowest, so his Handicap screen lists it as counting.
- The newest finished round (Round detail, Scorecard): a 9-hole best-ball match Mark and Tiger win 1 UP on the
  last hole after trailing Scottie and Phil 2 down through holes 3 and 4.
- Today's round: a 9-hole best-ball match, Mark and Tiger against Scottie and Phil, standing on hole 4.
- Scores made so the calculated handicap indexes, the Stow Acres score included, come out at Mark 21.0, Phil 3.0,
  Scottie 1.0 and Tiger 10.0 (within 0.3). No starting indexes, so the calculated ones show everywhere.

**Use it:**

```sh
scripts/screenshots.sh                        # uses appstore/appstore.store, writing it first when it's missing
scripts/screenshots.sh --types homeScreen,hole4,scoreEntry,roundDetail
scripts/screenshots.sh --seed                 # the made-up golfers (the appStore seed) instead
```

**App Store images:** `appstore-images.json` lists the listing's images: for each, a palette color, the chip,
the headline and a screenshot from `build/appstore/screenshots/iPhone-18-Pro-Max/`. `scripts/appstore-images.sh` draws them on
the AS-1 artboard into `build/appstore/marketing/6.9/` at 1320×2868 (`--size` for the other sizes: App Store Connect's iPhone 6.1"/6.3" slot takes `--size 1206x2622 --out build/appstore/marketing/6.3`; 6.5" `1242x2688`) (details in [scripts/README.md](../scripts/README.md)). Shoot first with
`scripts/screenshots.sh --types all`.

**Where outputs go** (all ignored, under `build/`; the root [README](../README.md) has the whole layout): raw
captures in `build/appstore/screenshots/<device>/` (a capture replaces that device's previous set), capture logs and
result bundles in `build/appstore/diagnostics/`, composed images in `build/appstore/marketing/<display-size>/`
(`6.9`, `6.3`, `6.5`). Before submission, copy the approved images into
`build/releases/MaynardGolf-<version>-<build>/appstore/`, note the source commit and capture arguments, and back up
that release folder outside Git.

**Regenerate it** after adding photos or changing the builder:

```sh
scripts/make-appstore-store.sh
```

It runs the `AppStoreStoreWriter` unit test on a simulator, which writes `appstore.store` (and the hidden
`.appstore_SUPPORT` folder where large photos live; keep the two together), then folds the write-ahead log into
the file. Never commit `appstore.store`, `.appstore_SUPPORT/` or the photos; `.gitignore` keeps them out.

The golfers' first names are real professional golfers' names. Check that's acceptable before submitting the
listing to App Review: Apple can reject screenshots that use real people's names without permission.
