---
name: ios-swift6-ci
description: >-
  Workflow, CI/CD templates, and Swift 6 strict-concurrency checklist for
  building iOS 17+ SwiftUI apps from Windows using XcodeGen, SPM, and GitHub
  Actions. Use when bootstrapping a new iOS app, configuring project.yml or
  build-ios.yml, pairing macOS runners with Firebase SDK versions, or fixing
  Swift 6 actor-isolation and CI build/test errors.
---

# iOS Swift 6 + XcodeGen + GitHub Actions CI Playbook

Use this workflow when building or troubleshooting native iOS apps from Windows where `swiftc` and `xcodebuild` are not available locally.

## 1. Walking Skeleton First (Commit #1)
Before writing the full feature set (40+ Swift files), push a minimal walking skeleton on Commit #1:
1. `project.yml` (XcodeGen spec with bundle ID, SPM dependencies, and `optional: true` secrets).
2. `.github/workflows/build-ios.yml` (XcodeGen + Simulator test + unsigned `.ipa` archive).
3. A minimal 10-line `@main` `App.swift` and one trivial `XCTestCase`.
4. Verify in ~3 minutes that the runner image, XcodeGen, `GOOGLE_SERVICE_INFO_PLIST_BASE64`, SPM resolution, and `.ipa` artifact upload succeed before building features.

## 2. Runner ↔ Firebase SDK Pairing & SPM Caching
Match the GitHub Actions macOS runner's Xcode version to the compatible `firebase-ios-sdk` major version:

Runner Image     | Xcode Version | `firebase-ios-sdk` in `project.yml`
:--------------- | :------------ | :----------------------------------
`macos-15-intel` | Xcode 16.4    | `from: "11.0.0"`
`macos-26`       | Xcode 26.2+   | `from: "13.0.0"`

- **Cache SPM packages in CI** to avoid re-downloading Firebase/gRPC/BoringSSL on every run:
  - Use `actions/cache@v4` on `.build/SourcePackages` keyed by `${{ runner.os }}-spm-${{ hashFiles('project.yml') }}`.
  - Pass `-clonedSourcePackagesDirPath .build/SourcePackages` to `xcodebuild test` and `xcodebuild archive`.

## 3. Swift 6 Strict Concurrency & Parser Checklist
Check every new Swift file against these traps before committing:
- **No stored `FileManager` in `Sendable` classes:** `FileManager` is not `Sendable`. Call `FileManager.default` inside methods instead of storing `private let fileManager: FileManager`.
- **Keep `Canvas` helpers in a `private struct ...: Sendable`:** SwiftUI `View`s are `@MainActor`, while `Canvas` drawing closures are nonisolated. Move path/style helpers into a `Sendable` struct outside the `View`.
- **Keep `UNUserNotificationCenterDelegate` classes `Sendable`:** Mark delegate classes `Sendable` (or `@unchecked Sendable` only if wrapping immutable state), use `@MainActor @Sendable` callbacks, and mark static identifiers `nonisolated`.
- **Avoid `@MainActor` Obj-C completion handlers with `@preconcurrency` frameworks:** Closures created inside `@MainActor` classes for `UNUserNotificationCenter` or Firebase listeners inherit main-actor runtime assertions (`_dispatch_assert_queue_fail`) and **crash** if the SDK delivers callbacks on a background XPC/worker queue. Use Swift's native `async` `UNUserNotificationCenter` APIs (`notificationSettings()`, `requestAuthorization`, `add`) inside a `nonisolated static` method (with `max(1, interval)` and a `.default` sound fallback if a `.wav` is missing), or isolate Obj-C listener registrations in `nonisolated static` helpers that dispatch back via `Task { @MainActor in ... }`.
- **Never name a stored property `set`:** In computed property getters or closures like `{ set.id }`, Swift's parser misreads `set` as a property setter (`expected '{' to start setter definition`). Name the property `workoutSet` or `item` instead.
- **Never pass `.indices` to SwiftUI `ForEach`:** On Swift 6 / iOS 18 SDK, `ForEach(items.indices, id: \.self)` collides with `Collection.indices(where:)` (`RangeSet`). Use an `Identifiable` item struct (`ForEach(items)`) or `ForEach(Array(items.enumerated()), id: \.offset)`.
- **Keep `ForEach` closures simple & check `.frame` overloads:** Flexible `.frame(...)` uses `minHeight`/`maxHeight`, never `.frame(minWidth: ..., height: ...)` (mix-ups inside multi-statement `ForEach` closures trigger misleading `Binding<C>` inference errors). Extract row builders into `private func` helpers so the compiler pinpoints real errors.
- **Use measured width (`GeometryReader`) for iPhone landscape responsiveness:** `horizontalSizeClass` remains `.compact` in landscape on most iPhones; measure container width (e.g. `>= 560pt`) to switch compact/wide row layouts across portrait, landscape, and iPad.
- **Unit conversion test precision:** When testing rounded 1-decimal display-to-canonical round-trips (e.g. `100.0 cm -> 39.4 in -> 100.1 cm`), assert against the actual 1-decimal `round1` result rather than the pre-rounded input.

## 4. Inspecting CI Runs from Windows
- If GitHub CLI (`gh`) is installed (`winget install GitHub.cli` + `gh auth login`), inspect runs directly:
  - `gh run watch`
  - `gh run view --log-failed`
- Otherwise, query the GitHub Actions REST API via PowerShell `Invoke-RestMethod` to check run status and URLs.
