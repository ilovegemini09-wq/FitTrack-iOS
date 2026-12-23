# FitTrack Native iOS (`com.minh.fittrack.native`)

Native **iOS 17+ / Swift 6 / SwiftUI** workout tracker sharing live Firestore data and 100% JSON schema parity with the React/Capacitor web app (`M:\Fittrack_Project\simplefittrack`).

---

## 1. Architecture Overview

- **UI Framework:** SwiftUI + Swift Charts (`iOS 17+`), `@Observable` state management (`Observation` framework), floating 3-tab Liquid Glass capsule bar (`Home`, `Workout`, `Stats`) with a top-right Theme/Settings utility pill (`SettingsTabView` presented as a sheet), and responsive portrait/landscape/iPad layouts.
- **Concurrency:** Swift 6 strict concurrency (`SWIFT_VERSION: 6.0`). All UI/store services (`DataStore`, `FirebaseSyncService`, `AudioManager`, `RestTimerManager`, `DiagnosticsLog`) are `@MainActor`; domain models and analytics types are `Sendable`. Firebase, AVFoundation, and UserNotifications are imported with `@preconcurrency`.
- **Canonical Metric Storage:** All stored and in-memory domain data (`AppData`, `ActiveWorkoutDraft`) is strictly canonical metric (`weightKg`, `distanceKm`, `*Cm`). Display conversions (`kg`/`lbs`, `km`/`miles`, `cm`/`in`) happen at the presentation/input boundary via `UnitConverter`.
- **Offline-First Persistence:**
  - `AppData` (`kinetix_app_data_v1.json`), `ActiveWorkoutDraft` (`active_workout_draft_v1.json`), and `RoutineTemplate`s (`fittrack_routines_v1.json`) are atomically persisted in `Application Support/FitTrack/`.
  - `UnitPreferences`, `AppAppearance`, and `uiSoundEnabled` are stored in `UserDefaults`.

---

## 2. Firestore Cloud Sync Contract

To stay 100% compatible with the existing React/Capacitor app on Firebase project `fittrack-987e3`:

- **Document Paths:**
  - `users/{uid}/appData/kinetix_app_data_v1`
  - `users/{uid}/appData/fittrack_unit_preferences`
- **Document Envelope:**
  ```json
  {
    "value": "<compact JSON string of AppData or UnitPreferences>",
    "updatedAt": 1733350000000
  }
  ```
  Always write with `merge: true`.
- **Loop Prevention:**
  - `FirebaseSyncService.subscribeCloudData` ignores `snapshot.metadata.hasPendingWrites`.
  - `DataStore.applyRemoteAppData(_:)` updates in-memory state and local disk **only** (never calls `pushCloudData`).
  - `DataStore.commitLocalAppData(_:)` updates state, saves locally, and pushes to Firestore.
- **Resilient Schema Rules:**
  - All 21 anatomical `MuscleGroup` values + `Cardio` match `fitness.ts` raw strings exactly, with legacy migration (`Back -> Lats`, `Legs -> Quadriceps`, `Shoulders -> Middle delts`, `Arms -> Biceps`, `Core -> Abs`).
  - `SetType` supports `normal`, `warmup`, `failure`, `drop`, and `superset` (`S`), defaulting unrecognized strings to `.normal`.
  - Volume multiplies by `2` when `isUnilateral == true`; warm-up sets (`setType == .warmup`) are excluded from all PR calculations.

---

## 3. Background-Proof Rest Timer & Audio

- **Rest Timer (`RestTimerManager`):** Computes remaining seconds from an exact `endDate: Date` (never a decrementing counter) and schedules a local `UNTimeIntervalNotificationTrigger` with `rest_complete.wav`.
- **Audio (`AudioManager`):** Configures `AVAudioSession` with `.playback` + `.mixWithOthers` so foreground chimes (`set_complete.wav`, `rest_complete.wav`, `workout_complete.wav`) play without pausing Apple Music or Spotify.
- **Bundle Root Requirement:** Sound `.wav` files are flattened into the `.app` bundle root via XcodeGen's `FitTrack` source group so `UNNotificationSound(named: UNNotificationSoundName("rest_complete.wav"))` resolves on the lock screen.

---

## 4. XcodeGen & GitHub Actions CI/CD (`macos-26`)

Because development happens on Windows, `.xcodeproj` is **gitignored** and generated on macOS in CI:

- **`project.yml`:**
  - Bundle ID: `com.minh.fittrack.native` (runs side-by-side with `com.minh.fittrack` Capacitor app)
  - SPM: `https://github.com/firebase/firebase-ios-sdk` (`from: "13.0.0"`, compatible with Xcode 26.2+ on `macos-26`) linking `FirebaseAuth` and `FirebaseFirestore`
  - `GoogleService-Info.plist` marked `optional: true` so offline builds succeed even without the secret.
- **`.github/workflows/build-ios.yml`:**
  1. Runs on `macos-26`, installs `xcodegen` via Homebrew.
  2. Decodes `GOOGLE_SERVICE_INFO_PLIST_BASE64` secret into `FitTrack/Resources/GoogleService-Info.plist` (if present).
  3. Runs `xcodegen generate`.
  4. Runs `FitTrackTests` on an available iOS Simulator (`xcodebuild test ... CODE_SIGNING_ALLOWED=NO`).
  5. Archives unsigned Release build (`CODE_SIGNING_ALLOWED=NO`) and uploads `FitTrack-unsigned.ipa` as a workflow artifact (`FitTrack-unsigned-ipa`).

---

## 5. Firebase MCP & Deployment Safety Rule

Whenever modifying Firestore sync logic, workout data schemas, or Firebase security rules in this project, use the `firebase-mcp-server` tools first to inspect the live `fittrack-987e3` project configuration, collections, or existing security rules before writing code. Never deploy changes to Firebase unless explicitly requested in the user prompt.

---

## 6. Codemagic CI Auto-Watch & Monotonic Build Number Rule

- **Monotonic Build Number (`codemagic.yaml`):** `CM_BUILD_NUMBER` can stay at `1` across Codemagic builds, so `codemagic.yaml` computes `BUILD_NUM = max(35 + CM_BUILD_NUMBER, max_published_in_source_json + 1)` (`MARKETING_VERSION = 2.2.<BUILD_NUM>`, tag `v2.2.<BUILD_NUM>-b<BUILD_NUM>`). Never regress this calculation or reuse an already-published `buildVersion` in `source.json`, otherwise AltStore/SideStore and `UpdateCheckerService` will not detect new updates.

Whenever commits are pushed to `master` or `main` (which triggers `codemagic.yaml` automatically):

1. If `$env:CODEMAGIC_API_TOKEN` (or `$env:CM_API_TOKEN`) is set in the environment, query `https://api.codemagic.io/...` with header `x-auth-token` to watch the triggered Codemagic build for the pushed commit SHA until it finishes.
2. If any step fails, inspect the failed step logs via the Codemagic API, fix the root cause, commit, push, and re-watch (capped at **3 consecutive CI retries**).
3. Once the build passes, verify the GitHub Release and `source.json` update for the new tag using `gh` or the GitHub MCP tools and report the passing build and release links.
4. If no Codemagic API token is set in the environment, check GitHub for a new release/`source.json` commit and let the user know if `CODEMAGIC_API_TOKEN` is missing.

---

## 7. Codemagic-First CI Quota Rule (470-Minute Threshold) & Bitrise / GitHub Actions Fallback

Track monthly CI macOS build usage in the gitignored local file `.ci-quota.json` (`cycleMonth`, `usedMinutes`, `limitMinutes: 470`, `monthlyFreeMinutes: 500`, `activeCI: "codemagic" | "bitrise" | "github"`, `lastCheckedAt`, and `bitrise` sub-object with `configured`, `appSlug`, `cycleMonth`, `usedMinutes`, `limitMinutes: 470`, `monthlyFreeMinutes: 500`, `lastCheckedAt`):

1. **Default (Tier 1 — Codemagic):** Prefer Codemagic over Bitrise and GitHub Actions.
2. **New billing month / reset:** When the current month (`YYYY-MM`) is newer than `cycleMonth`, check Codemagic remaining minutes. If reset (new 500 min available), reset `cycleMonth`, set `usedMinutes` to actual usage (typically `0`), set `activeCI` to `"codemagic"`, and use Codemagic (also reset `bitrise.cycleMonth` / `bitrise.usedMinutes` when a new month starts).
3. **While Codemagic `usedMinutes < 470`:** Do not check Codemagic quota before pushing—push straight to Codemagic, watch the build, and add its exact duration (`finishedAt - startedAt` in minutes from the final Codemagic API response) to `usedMinutes` in `.ci-quota.json`.
4. **When Codemagic `usedMinutes >= 470`:** Check exact Codemagic minutes before pushing (via API/browser). If actually `< 470`, sync `usedMinutes` and stay on Codemagic. If `>= 470`:
   - Pause Codemagic push triggers.
   - **Tier 2 — Bitrise (`bitrise.yml`):** If `bitrise.configured == true` and `bitrise.usedMinutes < 470`, set `activeCI` to `"bitrise"`, push to GitHub, and run `doppler-ci trigger --target bitrise --watch` (which fetches `BITRISE_API_TOKEN` in memory from `dev-platform-admin/prd`, watches until complete, prints a scrubbed log tail on failure, and automatically adds `(finished_at - started_on_worker_at)` minutes to `bitrise.usedMinutes` in `.ci-quota.json`).
   - **Tier 3 — GitHub Actions (`.github/workflows/build-ios.yml`):** If Bitrise is not configured or `bitrise.usedMinutes >= 470`, set `activeCI` to `"github"` and build/release via `doppler-ci trigger --target github --watch` (or `.github/workflows/build-ios.yml` `workflow_dispatch`) until the next monthly reset.

---

## 8. Doppler Vault & Zero-Leak Secret Provisioning

`FitTrack-iOS` uses the reusable `doppler-ci` CLI (`doppler-ci-vault` global skill) and the zero-secret manifest [doppler-ci.json](doppler-ci.json) (`fittrack-ios` project, `dev`/`prd` configs; personal admin tokens in `dev-platform-admin/prd`).

- All three CI configs (`codemagic.yaml`, `bitrise.yml`, `.github/workflows/build-ios.yml`) invoke `scripts/ci_fetch_secrets.py` to fetch secrets in memory from Doppler when `DOPPLER_TOKEN` is set, with full backward-compatible fallback to legacy CI environment variables.
- Run `doppler-ci doctor` to check key completeness and `doppler-ci provision --target all --config prd` to mint and push dedicated read-only `DOPPLER_TOKEN` service tokens per CI provider.

---

## 9. Windows Shell & CI Guardrails

- **PowerShell 5.1 URL checks:** Never call `Invoke-WebRequest` without `-UseBasicParsing -TimeoutSec 15` (it can hang indefinitely on Windows PowerShell 5.1). Prefer `curl.exe -sIL --max-time 15 <url>` or GitHub MCP tools to verify releases/assets.
- **Background network timeouts:** Always pass `NotificationTimeoutSeconds` on background network commands so hung checks wake up promptly.
- **`doppler-ci` / `doppler` PATH fallback:** If `doppler-ci` is not on shell `PATH`, invoke it via `C:\Users\Minh\.local\bin\doppler-ci.cmd` (and if `doppler.exe` is not on `PATH`, prepend `C:\Users\Minh\AppData\Local\Microsoft\WinGet\Packages\Doppler.doppler_Microsoft.Winget.Source_8wekyb3d8bbwe` to `$env:Path`).
- **Avoid double-triggering Codemagic:** While `.ci-quota.json` has `activeCI: "bitrise"`, include `[skip ci]` in commit messages so Codemagic skips them automatically.

---

## 10. Joint-Stress Tags Rule (Built-In, OTA & Custom Exercises)

Whenever any new built-in or OTA exercise is added (in `SeedData.swift`, `FitTrack/Resources/ContentBundle/exercises.json`, or `ExerciseGuides.swift`), it **MUST** include accurate `BiomechanicalStress` joint-stress tags:

1. **Built-in exercises (`SeedData.swift`):** Add an explicit entry for the exercise ID in `InjurySafetyEngine.builtInStressTags` (use `[]` only when the movement is genuinely low joint stress across all 7 `InjuryArea`s).
2. **OTA exercises (`FitTrack/Resources/ContentBundle/exercises.json`):** Include `"stressTags": [...]` using canonical `BiomechanicalStress` raw values (validated by `scripts/build_content_manifest.py` against all 16 canonical cases; optional on legacy JSON).
3. **Localization & Guides (`AppLocalization.swift` / `ExerciseGuides.swift` / `exercise_guides.json`):** Include EN/VI names (where applicable) and step-by-step EN/VI form guides.
4. **Precedence (`InjurySafetyEngine.stressTags(for:)`):** `exercise.stressTags` (when non-nil) → `InjurySafetyEngine.builtInStressTags[exercise.id]` → `InjurySafetyEngine.inferredStressTags(for:)`.
5. **Sync Compatibility:** `ExerciseDefinition.stressTags` is optional (`[BiomechanicalStress]?`), omitted on encode when `nil`, and decoded defensively (ignoring unrecognized future strings) so `simplefittrack` web/Capacitor Firestore sync remains safe.
6. **AI Auto-Fill:** `ExerciseAIService` requests `"stressTags"` from Gemini, parses them defensively (falling back to `inferredStressTags(for:)` when omitted), and persists them onto newly created custom `ExerciseDefinition`s.
