# Maynard Golf website

The app's public pages, served at **https://maynardgolf.tassinari.org**:

| Page | Path | Used by |
|---|---|---|
| Home | `/` | App Store marketing URL |
| Support | `/support/` | App Store support URL |
| Privacy policy | `/privacy/` | App Store privacy policy URL, Settings › Privacy policy (`AppLinks.privacyPolicy`, SET-AB-05) |

Plain static HTML and one stylesheet, no build step. Colors and type follow the Fairway C design system:
`style.css` copies the semantic roles (Light and Dark) from `MaynardUI/Resources/Colors.xcassets`; change them
there first, then here.

## Publishing

`.github/workflows/website.yml` deploys this folder to GitHub Pages on every push to `main` that touches it
(or run it by hand from the Actions tab). One-time setup:

1. Repository **Settings › Pages › Source: GitHub Actions**.
2. Same page, **Custom domain**: `maynardgolf.tassinari.org` (also in `CNAME`), then **Enforce HTTPS**.
3. DNS for `tassinari.org`: a `CNAME` record `maynardgolf` → `tassinari.github.io`.

## Updating

- **App Store link:** replace `APP_STORE_ID` in `index.html` (the link and the commented Smart App Banner) with
  the numeric Apple ID from App Store Connect › App Information.
- **Screenshots:** `images/0N-*.jpg` are the App Store promo shots from `build/appstore/marketing/6.3/`
  (`scripts/screenshots.sh`, then the promo template), scaled to 603 × 1311 JPEG, quality 80.
- **Privacy policy:** `privacy/index.html` holds the summary sections and, under Full policy, the text of the
  repository's `privacy policy.txt`. Change both together and update the date.
- **Icon:** `images/icon-512.jpg`, `apple-touch-icon.png` (180) and `favicon.png` (64) come from the 1024 pt app icon.

Preview locally with `python3 -m http.server -d website 8000` and open http://localhost:8000.
