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
An 18 pt bold secondary-color title and a 22 pt-radius card with 16 pt horizontal padding. Rows use 16 pt medium labels, 12 pt hints, hairline separators and minimum 52 pt / 56 pt heights (without / with hints), growing with Dynamic Type. Options appear in this order: Shot line on map, Auto-advance holes, Default tees, Marquee player, iCloud Sync.

| ID | Requirement |
|----|-------------|
| SET-OPT-01 | The Settings artboard omits Show to-par scores. Preserve the existing stored preference and its default (on); score presentation continues to respect it. |
| SET-OPT-02 | **Shot line on map** toggle, hint "Dotted line from tee to pin". Default **on**. Controls `ShotLine` on Hole play. |
| SET-OPT-03 | **Auto-advance holes** toggle, hint "Move on when all scores are in". Default **on** for a fresh install; an existing saved preference is preserved. When on, Hole play moves to the next hole that isn't complete (HP-NAV-02, HP-OO-06) after the last player's score for the current hole is saved. |
| SET-OPT-04 | **Default tees** row: label, trailing `TeeDot` + tee name + chevron (White shows a white dot with a 1.5 pt Gray 300 ring). Tapping it opens a menu of buttons, one per course tee (`settings.defaultTees.{tee}`): **Blue, White, Yellow, Red** (Maynard GC's tees, from [course-maynard-gc.md](course-maynard-gc.md) §2), with the chosen one checked. Default **White**. The value preselects the tee on New round (NR-TEE-05). VoiceOver reads "Default tees" with the tee as its value. |
| SET-OPT-05 | Toggles use `DSToggle` with accessibility label = row label. Hint text is the accessibility hint. |

| SET-OPT-06 | **iCloud Sync** switch, hint "Keep rounds and players on all your devices". Default on. Save the device-local preference immediately. Explain "Reopen to apply iCloud Sync" with "Fully close and reopen Maynard Golf to apply this change. Your players and rounds stay on this device. Existing iCloud data is kept." While different from the launch setting, show "Reopen the app to apply this change". Reverting the switch clears that notice. The next process launch opens the same store with CloudKit private mirroring or `.none`; preserve history in both modes so later sync includes offline edits. |

### 3.1 Marquee player

| ID | Requirement |
|----|-------------|
| SET-MQ-01 | After Default tees, a compact `SettingsRow` labeled **"Marquee player"** shows the selected player's full name (first name only without a last name) or **"None"**, plus chevron. The name stays on one line, using all the width beside the label and truncating at the end when it still doesn't fit. Tapping pushes the single-selection screen titled "Marquee player", with a back control labeled "Settings". *The Settings artboard omits this row; the app keeps it (#460). Why: without it nobody can change or clear the player Home and New round feature.* |
| SET-MQ-02 | The list shows **None first**, then **every player**, alphabetical by first name then full name, ignoring case and accents, with UUID string as a stable tie-breaker. Player rows show avatar and full name. Names may repeat; selection and identifiers use player ids. Exactly one row is checked: the selected player or None. With no players, show None only. |
| SET-MQ-03 | Tapping a player replaces the selection; tapping None clears it. Save immediately through `PlayerRepository`, with no Save button, then pop to the previous screen after success. Back / edge swipe leaves the selection unchanged. Selecting the already checked row just returns. The first player created in an empty store is the default (DM-PL-12); None is never silently replaced while players remain. |
| SET-MQ-04 | While saving, prevent a second selection. A failure stays on the picker, keeps the previous persisted choice / checkmark and Home layout, and shows **"Your marquee player couldn't be saved."** with **"Try again"** to retry the intended choice. A vanished player is rejected and the list reloads; never save a dangling selection. Fetch failures show the existing localized "The players couldn't be loaded." and "Try again"; do not present an empty list as a successful load. |
| SET-MQ-05 | Settings and the picker observe player repository changes so names, available players and checked selection follow local saves and iCloud imports. Deleting the selected player shows None; no replacement is chosen (DM-PL-14). Home observes the same data (HOME-MQ-05). |
| SET-MQ-06 | Stable identifiers: `settings.marqueePlayer`, `screen.marqueePlayer`, `marqueePlayer.back`, `marqueePlayer.none`, `marqueePlayer.player.{id}`, `marqueePlayer.loading`, `marqueePlayer.error`, `marqueePlayer.retry`. Use existing MaynardUI navigation, rows, avatars and tokens. |

## 4. Local rules section
| ID | Requirement |
|----|-------------|
| SET-LR-01 | An 18 pt bold secondary-color heading "Local rules". |
| SET-LR-02 | Navigation row: icon tile, title "{Course name}" ("Maynard Golf Club"), subtitle "{n} local rules" (e.g. "12 local rules", localized plural), chevron. The icon tile is a flag glyph (Green 500, `success`) on Gray 100 (`surfaceRaised`). Opens the **Local rules** sheet. |

## 5. About section
| ID | Requirement |
|----|-------------|
| SET-AB-01 | An 18 pt bold secondary-color heading "About". Rows in order: Version, Send feedback, Privacy policy, Rate the app, Contribute on Github, Weather data, Course data. Action rows have a trailing chevron. Retain Privacy policy even though the artboard omits it. |
| SET-AB-02 | "Version" row with the trailing value `{CFBundleShortVersionString} ({CFBundleVersion})` ("1.2 (211)"), read at runtime through `AppDependencies.about` (`AboutInfo`: `.live` in the app, fixed "1.2 (211)" in UI tests and previews), not hard-coded. A missing value reads as "?". |
| SET-AB-03 | "Rate the app": opens `https://apps.apple.com/app/id6737635348?action=write-review` through SwiftUI's `openURL`, using `AppLinks.rateApp` (#429). The URL uses the system handler rather than Settings' in-app browser. This is an explicit action, so it opens the App Store review page rather than requesting a system prompt that may not appear. |
| SET-AB-04 | "Send feedback": opens a mail composer (`MFMailComposeViewController`) to the support address **tassinari@icloud.com**, with no CC or BCC recipients, subject "Maynard Golf feedback", with the app version, build, device model and iOS version at the end of the body. Falls back to a `mailto:` link, or an alert ("Mail isn't set up", naming the address) if nothing can send mail. |
| SET-AB-05 | "Privacy policy": opens **https://maynardgolf.tassinari.org/privacy** in the in-app Safari view (`OpenURLAction.inAppBrowser`: `.systemAction(prefersInApp: true)`, set on Settings where it's created). The existing `privacy policy.txt` content must be hosted there. |
| SET-AB-06 | Centered footer: "Maynard Golf by Mark Tassinari" (13 pt bold, primary, +0.02 em tracking), then "Not affiliated with Maynard Golf Course" (12 pt regular, secondary), with an 8 pt gap. |
| SET-AB-07 | The support email, privacy URL and App Store review URL live in one config constant (`AppLinks`), not inline in views. |
| SET-AB-08 | An "iCloud backup" status row appears under the Options switch only when the running sync status is not On (Off / Signed out of iCloud / iCloud storage full / Syncing… / Sync error). Tapping explains the status; Off directs the user to Options, other states offer Open Settings. This conditional row and the reopen notice are functional additions to the artboard. It observes CloudAccountProvider; a pending switch does not misrepresent the running configuration. |
| SET-AB-09 | **Weather attribution** (required by Apple for WeatherKit): a row "Weather data" in About, after "Contribute on Github", with the trailing Apple Weather mark as text (" Weather"). It opens WeatherKit's own legal attribution page (`WeatherService.shared.attribution.legalPageURL`, through `WeatherProviding.attributionPage()`), read when Settings appears so a tap never waits on the network and only while the `weatherData` switch is on (X-23), or https://weatherkit.apple.com/legal-attribution.html (`AppLinks.weatherAttribution`) until then or when it can't be read (the failure is logged), in the in-app Safari view. This is the **only** place the attribution appears. |
| SET-AB-10 | **Course data attribution** (the ODbL licence of the OpenGolf course list Find course searches, 20-course-search §1, #303): a row "Course data" after Weather data, with "Contains data from OpenGolfAPI (opengolfapi.org)" under it (`caption`) and a chevron (`settings.courseData`). It opens https://opengolfapi.org (`AppLinks.openGolf`) in the in-app browser. |
| SET-AB-11 | "Contribute on Github", hint "Maynard golf is free and open source", opens https://github.com/tassinari/MaynardGolf (`AppLinks.sourceCode`) in the in-app browser. |

**Removed from v1:** Import / Export (database backup / restore) is not carried into v2. There's no Data section, and the v1 `Import.swift` / export flow and its ZIPFoundation dependency can be deleted.

## 6. Data
| ID | Requirement |
|----|-------------|
| SET-DT-01 | `SettingsStore` is one `@Observable` class over an injected `SettingsStorage` (a small key-value protocol): `UserDefaultsSettingsStorage` for the app (keys namespaced `settings.*`: `iCloudSyncEnabled`, `showToPar`, `showShotLine`, `autoAdvance`, `defaultTee`, `lastHoleCount`) and `InMemorySettingsStorage` for tests, previews and UI tests, which always start from the defaults. One class keeps the defaults, the fallbacks and the observation in one place. A missing or wrongly typed value reads as its default (so a fresh install has Auto-advance on, while a saved off stays off, SET-OPT-03); an unknown tee or hole count reads as White or 9 (DM-EN-05). It lives on `AppDependencies.settings`. |
| SET-DT-02 | `SettingsViewModel` exposes typed values that read and write the shared store: `Bool`s (`iCloudSyncEnabled`, `showToPar`, `showShotLine`, `autoAdvance`), the default `Tee` (default White) with the course's tees for the picker, and the derived local-rules summary (course name, "12 local rules"). Without course data, the tees and the summary are empty. |
| SET-DT-03 | Changes are written to storage immediately (no Save button) and are seen by other screens through observation. |
| SET-DT-04 | Marquee selection is **not a UserDefaults key**. Player / PlayerSnapshot carry `isMarquee`; the repository owns the atomic update and change stream (DM-PL-11…14). Settings and the picker use injected repositories; previews and tests use isolated seeded / in-memory stores. |

## 7. Accessibility identifiers
`screen.settings` (the scroll view), `settings.back`, `settings.toggle.shotLine`, `settings.toggle.autoAdvance`, `settings.defaultTees`, `settings.marqueePlayer` (picker identifiers in SET-MQ-06), `settings.localRules`, `settings.version`, `settings.rate`, `settings.feedback`, `settings.privacy`, `settings.cloud`, `settings.toggle.iCloudSync`, `settings.syncRestartRequired`, `settings.sourceCode`, `settings.footer`, `settings.weatherAttribution`, `settings.courseData`.
