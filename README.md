# GymTracker

A SwiftUI workout tracker for iPhone. Plan workout days, run a workout set by set
with rest timers, and follow along from the Lock Screen and Dynamic Island with a
Live Activity (the current weight and reps, a rest countdown, and **Set done** /
**Skip rest** buttons).

## Requirements

- Xcode 27.2 or later
- iOS 27.2 or later

## Project layout

| Path | Contents |
| --- | --- |
| `GymTracker/App` | App entry point, root view, routing, environment |
| `GymTracker/Models` | SwiftData models |
| `GymTracker/Logic` | Workout session, rest notifications, Live Activity, backup |
| `GymTracker/UI` | Screens: Home, Workout Day, Active Workout, Settings |
| `GymTrackerWidget` | Live Activity widget extension |
| `Shared` | Activity attributes and App Intents used by both targets |
| `scripts` | Test-only helpers (e.g. `load-sample-data.sh`) |

## Running locally

Open `GymTracker.xcodeproj`, pick the **GymTracker** scheme, and run on a simulator
or your device. To launch a simulator with sample data:

```sh
scripts/load-sample-data.sh home "iPhone 18 Pro"
```

## Automatic builds (GitHub Actions)

`.github/workflows/build-ipa.yml` builds an **unsigned** `GymTracker.ipa` from `develop`:

- on every push to `develop`
- every Monday at 03:00 UTC
- on demand from **Actions → Build IPA → Run workflow**

Each run replaces the **`develop-latest`** pre-release on the Releases page with the
new `GymTracker.ipa` (it's also attached to the run as an artifact).

> GitHub only runs scheduled workflows from the default branch, so the workflow file
> must also be on `main` (or make `develop` the default branch) for the weekly build to run.

## Installing on your iPhone (and staying signed past 7 days)

Apps signed with a free Apple ID expire after 7 days. GitHub can't sign with a free
Apple ID, so the CI build is unsigned and your phone signs it instead:

1. Install [SideStore](https://sidestore.io) (or [AltStore](https://altstore.io)) on your iPhone and sign in with your Apple ID.
2. Download `GymTracker.ipa` from the latest `develop-latest` release.
3. Open it with SideStore/AltStore to install it.
4. SideStore/AltStore refreshes the signature in the background before the 7 days run out.
   Open it now and then so the refresh keeps working.
5. To update, download the newest IPA and install it the same way. Your data is kept.

With a paid Apple Developer account you can skip all this: sign in CI and ship
through TestFlight, where builds last 90 days.
