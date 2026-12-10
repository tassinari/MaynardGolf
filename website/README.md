# Maynard Golf website

The app's public pages, served at **https://maynardgolf.tassinari.org**:

| Page | Path | Used by |
|---|---|---|
| Home | `/` | App Store marketing URL |
| Support | `/support/` | App Store support URL |
| Privacy policy | `/privacy/` | App Store privacy policy URL, Settings › Privacy policy (`AppLinks.privacyPolicy`, SET-AB-05) |
| Feature switches | `/appcontrol.json` | App launch configuration; currently `weatherData` |

Plain static HTML and one stylesheet, no build step. Colors and type follow the Fairway C design system:
`style.css` copies the semantic roles (Light and Dark) from `MaynardUI/Resources/Colors.xcassets`; change them
there first, then here.

## Publishing

The site uses **Firebase Hosting**, project `maynardgolf-83e59`. `firebase.json` selects
`website/` as the public directory; `.firebaserc` contains the public project ID, not credentials.
GitHub Pages is not used. The Website workflow validates the files on pull requests and
pushes to `main`; it does not deploy and needs no cloud credentials.

From the repository root, after reviewing the website changes:

```sh
firebase deploy --only hosting --project maynardgolf-83e59
```

Authenticate locally with `firebase login` when needed. Never commit login tokens or
service-account keys. Manage the custom domain in Firebase Hosting; do not point it at GitHub Pages.

This is a static site, with real `/support/` and `/privacy/` directories. There is no
catch-all rewrite: missing files must return 404 instead of the home page. In particular,
`/appcontrol.json` must return JSON, with `Content-Type: application/json` and
`Cache-Control: no-store, max-age=0`. The app reads it once per launch and defaults
switches to off if the file is unavailable or invalid. Editing the repository alone
does not change the live switches; deploy the file and restart the app.

After deployment, verify `/`, `/support/`, `/privacy/`, and `/appcontrol.json` on the
custom domain. Confirm the JSON body and headers, and confirm a nonexistent `.json`
path returns 404. Merely setting a JSON content type on a home-page response does not fix it.

## Updating

- **App Store link:** replace `APP_STORE_ID` in `index.html` (the link and the commented Smart App Banner) with
  the numeric Apple ID from App Store Connect › App Information.
- **Screenshots:** `images/0N-*.jpg` are the App Store promo shots from `build/appstore/marketing/6.3/`
  (`scripts/screenshots.sh`, then the promo template), scaled to 603 × 1311 JPEG, quality 80.
- **Privacy policy:** `privacy/index.html` holds the summary sections and, under Full policy, the text of the
  repository's `privacy policy.txt`. Change both together and update the date.
- **Icon:** `images/icon-512.jpg`, `apple-touch-icon.png` (180) and `favicon.png` (64) come from the 1024 pt app icon.

Preview locally with `python3 -m http.server -d website 8000` and open http://localhost:8000.
