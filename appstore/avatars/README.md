# Avatars for the App Store data

Put one photo per golfer here, named exactly:

| Golfer | File |
|---|---|
| Mark Tassinari | `mark.jpg` |
| Scottie | `scottie.jpg` |
| Phil | `phil.jpg` |
| Tiger | `tiger.jpg` |

`.jpeg`, `.png` and `.heic` work too, with the same base name (looked for in that order after `.jpg`). Any size or
shape: `scripts/make-appstore-store.sh` crops the centered square and stores it the way Add photo does (a square
JPEG, at most 1024 × 1024). A missing photo means that golfer shows their initials.

Then rebuild the store and commit both the photos and the store:

```sh
scripts/make-appstore-store.sh
```
