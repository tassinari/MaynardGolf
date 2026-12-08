# 02 — Settings

**Artboard:** Settings
**Entry:** Home › gear button (push).

## 1. Overview
A `background` (Gray 50) screen with a `DSNavigationBar` (leading "‹ Home" pill, centered title "Settings"). It has three grouped sections: **Options**, **Local rules** and **About**. Display settings persist on the device through a `SettingsStore`. Marquee player ([story #197](https://github.com/tassinari/MaynardGolf/issues/197)) is stored on Player through the repository and syncs with player data.

## 2. Navigation bar
| ID | Requirement |
|----|-------------|
| SET-NAV-01 | Leading `NeutralPillButton` with a back chevron and "Home", accessibility label "Back to home". Pops to Home. The system back swipe also works. |
| SET-NAV-02 | Centered title "Settings" (Section style). |

## 3. Options section
`SectionHeader` "Options" + `CardContainer`, rows separated by hairlines.

| ID | Requirement |
|----|-------------|
| SET-OPT-01 | **Show to-par scores** toggle, hint "Leaderboard shows −2 instead of 70". Default **on**. When off, the leaderboard, Players panel and Home in-progress card show gross totals. |
| SET-OPT-02 | **Shot line on map** toggle, hint "Dotted line from tee to pin". Default **on**. Controls `ShotLine` on Hole play. |
| SET-OPT-03 | **Auto-advance holes** toggle, hint "Move on when all scores are in". Default **on** for a fresh install; an existing saved preference is preserved. When on, Hole play moves to the next hole that isn't complete (HP-NAV-02, HP-OO-06) after the last player's score for the current hole is saved. |
| SET-OPT-04 | **Default tees** row: label, trailing `TeeDot` + tee name + chevron (White shows a white dot with a 1.5 pt Gray 300 ring). Tapping it opens a menu of buttons, one per course tee (`settings.defaultTees.{tee}`): **Blue, White, Yellow, Red** (Maynard GC's tees, from [course-maynard-gc.md](course-maynard-gc.md) §2), with the chosen one checked. Default **White**. The value preselects the tee on New round (NR-TEE-05). VoiceOver reads "Default tees" with the tee as its value. |
| SET-OPT-05 | Toggles use `DSToggle` with accessibility label = row label. Hint text is the accessibility hint. |

### 3.1 Marquee player

| ID | Requirement |
|----|-------------|
| SET-MQ-01 | After Default tees, show a `SettingsRow` labeled **"Marquee player"**, trailing selected player's full name (first name only without a last name) or **"None"**, plus chevron. Tapping pushes the single-selection screen titled "Marquee player", with a back control labeled "Settings". |
| SET-MQ-02 | The list shows **None first**, then **every player**, alphabetical by first name then full name, ignoring case and accents, with UUID string as a stable tie-breaker. Player rows show avatar and full name. Names may repeat; selection and identifiers use player ids. Exactly one row is checked: the selected player or None. With no players, show None only. |
| SET-MQ-03 | Tapping a player replaces the selection; tapping None clears it. Save immediately through `PlayerRepository`, with no Save button, then pop to Settings after success. Back / edge swipe leaves the selection unchanged. Selecting the already checked row just returns. The first player created in an empty store is the default (DM-PL-12); None is never silently replaced while players remain. |
| SET-MQ-04 | While saving, prevent a second selection. A failure stays on the picker, keeps the previous persisted choice / checkmark and Home layout, and shows **"Your marquee player couldn't be saved."** with **"Try again"** to retry the intended choice. A vanished player is rejected and the list reloads; never save a dangling selection. Fetch failures show the existing localized "The players couldn't be loaded." and "Try again"; do not present an empty list as a successful load. |
| SET-MQ-05 | Settings and the picker observe player repository changes so names, available players and checked selection follow local saves and iCloud imports. Deleting the selected player shows None; no replacement is chosen (DM-PL-14). Home observes the same data (HOME-MQ-05). |
| SET-MQ-06 | Stable identifiers: `settings.marqueePlayer`, `screen.marqueePlayer`, `marqueePlayer.back`, `marqueePlayer.none`, `marqueePlayer.player.{id}`, `marqueePlayer.loading`, `marqueePlayer.error`, `marqueePlayer.retry`. Use existing MaynardUI navigation, rows, avatars and tokens. |

## 4. Local rules section
| ID | Requirement |
|----|-------------|
| SET-LR-01 | `SectionHeader` "Local rules". |
| SET-LR-02 | Navigation row: icon tile, title "{Course name}" ("Maynard Golf Club"), subtitle "{n} local rules" (e.g. "12 local rules", localized plural), chevron. The icon tile is a flag glyph (Green 500, `success`) on Gray 100 (`surfaceRaised`). Opens the **Local rules** sheet. |

## 5. About section
| ID | Requirement |
|----|-------------|
| SET-AB-01 | `SectionHeader` "About". Rows in order: Version, Send feedback, Privacy policy, Rate the app, Weather data, Course data. The four action rows have a trailing chevron. |
| SET-AB-02 | "Version" row with the trailing value `{CFBundleShortVersionString} ({CFBundleVersion})` ("1.2 (211)"), read at runtime through `AppDependencies.about` (`AboutInfo`: `.live` in the app, fixed "1.2 (211)" in UI tests and previews), not hard-coded. A missing value reads as "?". |
| SET-AB-03 | "Rate the app": asks for a review with SwiftUI's `requestReview` (the system decides whether to show the prompt, and never does in TestFlight). **Open:** a tap can do nothing once the system's quota is used; opening the App Store's write-review URL (`https://apps.apple.com/app/id{App Store ID}?action=write-review`) needs the app's App Store ID. |
| SET-AB-04 | "Send feedback": opens a mail composer (`MFMailComposeViewController`) to the support address **tassinari@yahoo.com**, subject "Maynard Golf feedback", with the app version, build, device model and iOS version at the end of the body. Falls back to a `mailto:` link, or an alert ("Mail isn't set up", naming the address) if nothing can send mail. |
| SET-AB-05 | "Privacy policy": opens **https://maynardgolf.tassinari.org/privacy** in the in-app Safari view (`OpenURLAction.inAppBrowser`: `.systemAction(prefersInApp: true)`, set on Settings where it's created). The existing `privacy policy.txt` content must be hosted there. |
| SET-AB-06 | Footer text "Made for weekend foursomes", centered, Caption, `textSecondary`. |
| SET-AB-07 | The support email and privacy URL live in one config constant (`AppLinks`), not inline in views. |
| SET-AB-08 | *Inferred (no design):* an "iCloud backup" status row (On / Signed out of iCloud / iCloud storage full / Syncing… / Sync error). See 13-icloud-sync IC-ST-01. It observes the injected CloudAccountProvider (#95). |
| SET-AB-09 | **Weather attribution** (required by Apple for WeatherKit): a row "Weather data" in About, after "Rate the app", with the trailing Apple Weather mark as text (" Weather"). It opens WeatherKit's own legal attribution page (`WeatherService.shared.attribution.legalPageURL`, through `WeatherProviding.attributionPage()`), read when Settings appears so a tap never waits on the network, or https://weatherkit.apple.com/legal-attribution.html (`AppLinks.weatherAttribution`) until then or when it can't be read (the failure is logged), in the in-app Safari view. This is the **only** place the attribution appears. |
| SET-AB-10 | **Course data attribution** (the ODbL licence of the OpenGolf course list Find course searches, 20-course-search §1, #303): a row "Course data" after Weather data, with "Contains data from OpenGolfAPI (opengolfapi.org)" under it (`caption`) and a chevron (`settings.courseData`). It opens https://opengolfapi.org (`AppLinks.openGolf`) in the in-app browser. |

**Removed from v1:** Import / Export (database backup / restore) is not carried into v2. There's no Data section, and the v1 `Import.swift` / export flow and its ZIPFoundation dependency can be deleted.

## 6. Data
| ID | Requirement |
|----|-------------|
| SET-DT-01 | `SettingsStore` is one `@Observable` class over an injected `SettingsStorage` (a small key-value protocol): `UserDefaultsSettingsStorage` for the app (keys namespaced `settings.*`: `showToPar`, `showShotLine`, `autoAdvance`, `defaultTee`, `lastHoleCount`) and `InMemorySettingsStorage` for tests, previews and UI tests, which always start from the defaults. One class keeps the defaults, the fallbacks and the observation in one place. A missing or wrongly typed value reads as its default (so a fresh install has Auto-advance on, while a saved off stays off, SET-OPT-03); an unknown tee or hole count reads as White or 9 (DM-EN-05). It lives on `AppDependencies.settings`. |
| SET-DT-02 | `SettingsViewModel` is also injected with `PlayerRepository` for the marquee name and picker navigation (SET-MQ-01); it exposes typed values that read and write the shared store: `Bool`s (`showToPar`, `showShotLine`, `autoAdvance`), the default `Tee` (default White) with the course's tees for the picker, and the derived local-rules summary (course name, "12 local rules"). Without course data, the tees and the summary are empty. |
| SET-DT-03 | Changes are written to storage immediately (no Save button) and are seen by other screens through observation. |
| SET-DT-04 | Marquee selection is **not a UserDefaults key**. Player / PlayerSnapshot carry `isMarquee`; the repository owns the atomic update and change stream (DM-PL-11…14). Settings and the picker use injected repositories; previews and tests use isolated seeded / in-memory stores. |

## 7. Accessibility identifiers
`screen.settings` (the scroll view), `settings.back`, `settings.toggle.toPar`, `settings.toggle.shotLine`, `settings.toggle.autoAdvance`, `settings.defaultTees`, `settings.marqueePlayer` (picker identifiers in SET-MQ-06), `settings.localRules`, `settings.version`, `settings.rate`, `settings.feedback`, `settings.privacy`, `settings.icloud`, `settings.weatherAttribution`, `settings.courseData`.
