# RAAHA iOS — Agent & Development Instructions (`AGENTS.md`)

> Permanent repository instructions for AI coding agents (including OpenCode with NVIDIA Nemotron Ultra) working on the RAAHA iOS codebase.

---

## 1. Architecture and Technology

- **Platform & Language:** Native SwiftUI iOS application, Swift 5.0, targeting **iOS 17.0+** (iPhone portrait only, Bundle ID `com.teamkahaani.raaha`).
- **Xcode Project Structure:** Synchronized folder layout (`PBXFileSystemSynchronizedRootGroup` in `Raaha.xcodeproj/project.pbxproj`). New Swift files placed under `Raaha/` or `Tests/` are automatically compiled into the `Raaha` and `RaahaTests` targets—preserve this structure and verify build membership when adding files or resources.
- **State & Concurrency:**
  - Use Swift Concurrency (`async/await`, `Task` cancellation, `actor` repositories where appropriate) and `@Observable` (`Observation`) for ViewModels and app-level state containers.
  - Keep existing `AppRouter` (`Raaha/App/AppRouter.swift`), `AppearanceController` (`Raaha/Theme/AppearanceSettings.swift`), and `LaunchTransitionManager` environment patterns intact.
- **MVVM & Dependency Injection:**
  - Follow the existing MVVM architecture (`View` + `@Observable` `@MainActor` `ViewModel` + `Repository` / `Service` protocols).
  - Use `AppDependencies` (`Raaha/Core/DI/AppDependencies.swift`) as the single dependency injection container, injected into SwiftUI via `@Environment(AppDependencies.self)` in `RootView` (`Raaha/App/RaahaApp.swift`).
  - Keep service protocols (`Raaha/Core/Protocols/ServiceProtocols.swift`), concrete production clients/repositories, offline mock implementations (`Raaha/Core/Mocks/MockServices.swift`), and UI previews cleanly separated.
  - **Strict DI rule:** Never add default mock arguments to production constructors (`AppDependencies.init`, `ExploreViewModel.init`, or future production ViewModels). Production bootstrap must go through `AppDependencies.makeLive(...)`, while `#Preview`s and unit tests use `AppDependencies.preview(...)` or explicit test doubles.
- **Before Creating Anything New:**
  - Always inspect existing files, protocols, models (`ExplorePlace`, `TripPlan`, `RouteOption`, `JourneyLeg`), and UI components (`Raaha/Components/`, `ExploreView.swift`, `PlaceDetailView.swift`, `TripPreviewView.swift`) before introducing new files, abstractions, Swift packages, or dependencies.

---

## 2. Product Requirements

- **Multimodal Transit Focus:** RAAHA plans multimodal journeys across **walk, bike, auto, cab/car, bus, metro, and local train** (`TransportMode` in `Raaha/Models/Models.swift`).
- **Strict Chennai Boundary for Explore:**
  - Explore (`ExploreView`, `ExploreViewModel`, `PlacesRepository`, `PlaceDetailView`) must remain **strictly restricted to the Chennai Metropolitan Area** using `ChennaiServiceArea.shared` (`Raaha/Features/Explore/ChennaiServiceArea.swift`).
  - **Mahabalipuram (`isMahabalipuramIncluded == false`) must remain explicitly excluded** from Explore search, autocomplete, nearby results, featured lists, and place details.
  - Re-validate both remote API responses and cached places through `ChennaiServiceArea.shared` before displaying them.
- **Plan Ahead Geographic & Date Rules:**
  - **Plan Ahead** (`PlanAheadCard` → `TripPreviewView` → `TripSavedView`) must support **destinations outside Chennai** (do not apply `ChennaiServiceArea` rejection to Plan Ahead destinations).
  - **Plan Ahead Date Window:** Date selection must be restricted to **today through the next 7 calendar days inclusive**, using `TripPlan.allowedDateRange(relativeTo:calendar:)`, `TripPlan.isDateAllowed(_:relativeTo:calendar:)`, and `TripPlan.clampedDate(_:relativeTo:calendar:)` (`Raaha/Models/Models.swift`).
- **Planned Integrations & Security:**
  - **Google Places API:** Must be accessed securely through **Supabase Edge Functions** (`AppConfig.placesProxyFunctionName`, default `"places-proxy"`). **Never** embed or commit Google Places API keys in Swift source, `Info.plist`, or Git. Read non-secret runtime endpoints/keys via `AppConfig` (`Raaha/Core/Config/AppConfig.swift`) from `.xcconfig` / `Info.plist`.
  - **CoreLocation:** Use `LocationProviding` / `LocationService` for authorization requests, live location updates, distance calculations, and permission-denied / location-unavailable handling.
  - **Apple MapKit:** Use MapKit (`Map`, `MKLocalSearch`, `MKDirections`) for native map rendering, real distances/ETAs, and supported directions.
  - **Open-Meteo:** Use Open-Meteo (`AppConfig.openMeteoBaseURL`) for date/time-based weather forecasts in Plan Ahead / Trip Preview.
  - **Supabase (Persistent Data):** Prepare and use Supabase for approved persistent data (saved trips, saved places, user-specific trip history), while **keeping real authentication out of the existing login UI for now** (do not redesign or rewrite `LoginView`, `EmailLoginView`, or `SignUpView`).
  - **Saved Trips Persistence:** Saving a trip in Plan Ahead (`TripPreviewView` → `TripSavedView`) must genuinely persist the trip via `TripsRepository` so it appears in `TripsView` immediately and after app relaunch.
- **Hybrid Multimodal Routing:**
  - Use MapKit (`MKDirections`) for supported real routes, polylines, distances, and ETAs.
  - Clearly identify/label estimated segments for transport modes not natively supported by MapKit transit routing.

---

## 3. Data Accuracy and Reliability

- **No Fabrication:** Never fabricate routes, transit schedules, fares, travel times, business details, opening hours, ratings, review counts, or weather forecasts in production code paths. Keep existing mock data in `Raaha/Models/MockData.swift` and `Raaha/Models/ExploreMockData.swift` strictly isolated for `#Preview`s, offline baseline adapters, and unit tests.
- **Explicit Estimates vs. Live Data:** Whenever a route leg, ETA, or fallback is estimated rather than returned by a live feed/API (such as `RouteEstimate.isEstimated` or unsupported multimodal transit legs), surface it clearly and honestly.
- **State Handling:**
  - Always handle loading, empty, error (`AppError` in `Raaha/Core/Networking/NetworkError.swift`, `PlacesLoadState`), and location permission-denied / out-of-Chennai states cleanly using existing UI states (`PlacesSkeletonView`, `ErrorBannerView`, `ChennaiEmptyResultsView`, `LocationDeniedBanner`, `OutsideChennaiBanner`).
  - Debounce interactive search input and cancel in-flight `Task`s cleanly to prevent race conditions, stale responses overwriting newer queries, and redundant API calls.
  - Handle Open-Meteo forecast horizon limits and unavailable weather/directions gracefully without crashing or showing fake numbers.

---

## 4. UI and Design Restrictions

- **Preserve Existing Design:** Keep all existing UI layouts, spacing, typography (`Font.raaha*`), colors, semantic `Theme` tokens (`Raaha/Theme/Theme.swift`), navigation flows (`AppRouter`), and interactions intact unless explicitly approved.
- **Follow Apple HIG:** Respect `accessibilityReduceMotion`, `accessibilityReduceTransparency`, Dynamic Type, VoiceOver labels/hints/traits, and iOS 17–26 progressive Glass/Material behavior.
- **Off-Limits Unless Approved:**
  - Do not redesign screens or introduce unrequested visual changes.
  - Do not modify authentication screens (`Raaha/Features/Auth/`).
  - Do not modify `Theme` colors or weaken `Tests/ThemeTests.swift` assertions without explicit approval.
  - Keep `SponsoredDiscoverySection` (`Raaha/Features/Ads/SponsoredDiscoverySection.swift`) **inactive** unless explicitly approved.
- **Reuse Existing UI:** Prefer wiring new ViewModels/repositories behind existing SwiftUI views and reusable components (`Raaha/Components/Chrome.swift`, `Controls.swift`, `BottomPanel.swift`, `PlaceImageView.swift`, etc.) rather than rebuilding views.

---

## 5. Development, Testing, and Git Rules

- **Phased Execution:**
  - Never implement multiple phases in a single task. Work strictly on **one approved phase at a time**, starting from the exact phase scope and stopping for review/approval before starting the next phase.
  - **Current Roadmap Baseline:** Phase 1 (Architecture & Dependency Preparation) is complete on branch `feature/phase-1-architecture` (commit `9cb169c` from `origin/main` `17902ea`). The next approved task is **Phase 2: CoreLocation Integration**.
- **Pre-Implementation & Reporting Discipline:**
  - Inspect existing code before making changes, state the exact file-change plan when starting a phase, and after implementation report every created/modified file, diff summary, build status, and test results.
- **Git Workflow:**
  - Work on dedicated feature branches branched from the latest intended `main` (e.g., `feature/phase-2-corelocation`).
  - Never overwrite or discard existing work, never run destructive Git commands (`reset --hard`, `push --force`, `clean -fd`), and never merge into `main` or push without explicit approval.
  - Keep unrelated changes (auth, theme, navigation, user assets) out of phase commits.
- **Build & Test Verification (`Raaha` + `RaahaTests`):**
  - Run Debug build, Release build, and the full `RaahaTests` XCTest suite (`Tests/*.swift`) after edits, **sequentially** (never run concurrent `xcodebuild` commands sharing the same `-derivedDataPath`, which locks `build.db`):
    ```zsh
    # Debug Build
    xcodebuild -project Raaha.xcodeproj -scheme Raaha -configuration Debug -destination 'platform=iOS Simulator,name=iPhone 17 Pro' -derivedDataPath /tmp/raaha_dd build

    # Release Build
    xcodebuild -project Raaha.xcodeproj -scheme Raaha -configuration Release -destination 'generic/platform=iOS Simulator' -derivedDataPath /tmp/raaha_dd CODE_SIGN_IDENTITY="" CODE_SIGNING_REQUIRED=NO build

    # Full XCTest Suite
    xcodebuild -project Raaha.xcodeproj -scheme Raaha -configuration Debug -destination 'platform=iOS Simulator,name=iPhone 17 Pro' -derivedDataPath /tmp/raaha_dd test
    ```
  - **Never conceal, skip, or weaken failing tests.** Report every failure accurately. *(Known baseline issue from `main`: `ThemeTests.testWCAGContrastValidation()` fails on `Dark accent (#8F89FF) on surfaceElevated (#4A476C): 2.98:1 < 4.5:1`; do not alter theme colors or test thresholds without user approval.)*
