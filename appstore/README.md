# App Store assets

Keep reusable copy, layouts and generation settings here. Generated PNGs go under
`build/appstore/`; routine exports are not committed.

```sh
scripts/screenshots.sh
scripts/screenshots.sh --types homeScreen,hole4,scoreEntry
scripts/screenshots.sh --store appstore/local/appstore.store
```

The default uses the synthetic `AppStoreFixture` in app source. Local store files,
their matching hidden external-storage folders and avatar inputs belong in ignored
`appstore/local/`. They may contain personal data and are not portable test fixtures.
When moving a store, keep its matching `.appstore_SUPPORT` folder beside it.

Raw captures: `build/appstore/screenshots/<device>/`. Capture diagnostics:
`build/appstore/diagnostics/`. A capture replaces that device's previous raw set.
Finished compositions: `build/appstore/marketing/<display-size>/`.

`marketing-job.json` preserves the existing eight-image composition settings with
repository-relative input/output paths. It is a layout recipe, not an executable
generator: no compositor implementation was checked into this revision. Run the
matching raw capture set before using the recipe; do not substitute another screen
merely because its numeric prefix matches. Existing exports are preserved for review.

The recipe expects this capture order (use `--store appstore/local/appstore.store`
to reproduce the local input data instead of the synthetic fixture):

```sh
scripts/screenshots.sh --types \
  homeScreen,hole1,hole4,scoreEntry,courseMap,scorecard,roundDetail,playerCard,handicap,newRound,allRounds,allPlayers,settings
```

Before submission, copy the approved images into
`build/releases/MaynardGolf-<version>-<build>/appstore/`, record the source commit,
capture arguments and input fixture, and back up that release folder outside Git.
