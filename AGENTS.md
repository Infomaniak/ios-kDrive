# AGENTS.md

## Project Summary

Infomaniak kDrive — a production iOS cloud storage client supporting iPhone, iPad.

- **Language:** Swift 5.10
- **UI:** UIKit (ViewControllers) with SwiftUI integration (iOS 16.4+)
- **Build system:** Tuist (project generation + SPM dependency management)
- **Database:** RealmSwift (Realm.io)
- **Networking:** Alamofire
- **Linting:** SwiftLint, SwiftFormat
- **CI/CD:** GitHub Actions + Xcode Cloud
- **Commit style:** Conventional Commits (message must begin with an uppercase letter, e.g. `fix: Prevent direct children duplication during deletion`)
- **Tool version manager:** Mise (https://mise.jdx.dev/)

## Architecture Decisions

- Before making or reviewing an architecture-affecting change, scan the [ADR index](Docs/decisions/README.md) and read the records relevant to the affected code.
- Treat accepted ADRs as design constraints, including any documented exceptions. If a change conflicts with an accepted ADR, cite the decision and explain the conflict. If the change intentionally replaces the decision, add a new ADR and link it to the superseded one.
- For significant architectural choices, record one decision per file in `Docs/decisions/`. Follow the [ADR guide](Docs/decisions/README.md), copy the [MADR template](Docs/decisions/adr-template.md) to the next numbered `NNNN-title-with-dashes.md` file, and update the index in the same commit.
- In the PR summary, cite the ADRs that shaped the change.

## Context Map

```
ios-kDrive/
├── kDrive/                      # Main app target — UIKit controllers, views, app lifecycle
│   ├── AppDelegate.swift        #   App lifecycle, background tasks, root initialization
│   ├── AppDelegate+Scene.swift  #   Scene lifecycle configuration
│   ├── AppDelegate+BGNSURLSession.swift  # Background URL session handling
│   ├── SceneDelegate.swift      #   UIWindowSceneDelegate
│   ├── AppRouter.swift          #   Navigation & deep linking coordinator
│   ├── AppRouter+PublicShare.swift     # Public share link handling
│   ├── AppRouter+SharedWithMe.swift    # Shared folders routing
│   ├── AppRouter+BasicLink.swift       # Basic URL scheme handling
│   ├── AppRestorationService.swift     # State restoration
│   ├── UI/                      #   User Interface
│   │   ├── Controller/          #     ViewControllers (UIKit)
│   │   │   ├── Files/           #       File management (FileList, Preview, Search, etc.)
│   │   │   ├── Menu/            #       Navigation menu (PhotoList, Trash, Share)
│   │   │   ├── Home/            #       Home screen
│   │   │   ├── Photo/           #       Photo gallery
│   │   │   └── SwiftUI/         #       SwiftUI integration views
│   │   └── View/                #     Custom UIViews
│   ├── Resources/               #   App-only resources, Info.plist, entitlements
│   │   ├── *.lproj/             #     InfoPlist.strings (app permission and shortcut strings)
│   │   ├── LaunchAssets.xcassets  # App-only assets read by iOS from the app bundle: launch screen, Home Screen shortcut icons, infomaniakColor accent copy
│   │   ├── package-list.json    #     Generated third-party licenses shown in Settings
│   │   └── Info.plist           #     App configuration
│   ├── Utils/                   #   Utility functions, helpers
│   │   └── KSuitePro/           #     KSuite Pro integration utilities
│   ├── Data/                    #   App-level data handling
│   └── IAP/                     #   In-App Purchase handling
│
├── kDriveCore/                  # Business logic framework
│   ├── App Intents/             # App entities, intents and bounded Spotlight indexing
│   ├── Data/
│   │   ├── Api/                 #   REST API layer
│   │   │   ├── DriveApiFetcher.swift      #   Main API fetcher
│   │   │   ├── DriveApiFetcher+Upload.swift      #   Upload operations
│   │   │   ├── DriveApiFetcher+Listing.swift     #   File listing operations
│   │   │   ├── PublicShareApiFetcher.swift       #   Public share API
│   │   │   ├── Endpoint.swift           #   API endpoints
│   │   │   └── Endpoint+*.swift         #   Endpoint extensions
│   │   ├── Models/              #   Data models (Realm compatible)
│   │   │   ├── File.swift       #     Core file model
│   │   │   ├── Drive/           #     Drive account models
│   │   │   │   ├── Drive.swift  #       Drive entity
│   │   │   │   ├── DrivePack+.swift     # Subscription tiers
│   │   │   │   └── DriveCapabilities.swift       # Feature flags
│   │   │   ├── Upload/          #     Upload models
│   │   │   └── ShareLink.swift  #     Share link models
│   │   ├── Cache/               #   Data persistence & management
│   │   │   ├── AccountManager.swift     # User account management
│   │   │   ├── DriveFileManager/        # File/folder operations
│   │   │   ├── DriveInfosManager/       # Drive metadata
│   │   │   └── AvailableOfflineManager.swift     # Offline sync
│   │   ├── Database/            #   Realm configuration
│   │   │   └── RealmAccessor.swift
│   │   ├── DownloadQueue/       #   Download management
│   │   │   └── BackgroundDownloadSessionManager.swift
│   │   ├── Upload/              #   Upload management
│   │   │   ├── UploadBackgroundActivity.swift  # Shared upload background protection and expiration cleanup
│   │   │   ├── DynamicIslandTaskCompletion.swift  # Main-owned, exactly-once background task completion
│   │   │   ├── DynamicIslandUploadProgressTracker.swift  # Main-isolated upload progress observation
│   │   │   ├── Servicies/        #     Upload service, photo scanning/sync, storage cleanup
│   │   │   └── Services/
│   │   │       └── BackgroundUploadSessionManager.swift
│   │   └── MQService/           #   MQTT real-time sync
│   ├── Services/                #   App-level services
│   │   ├── AppContextService.swift
│   │   └── BackgroundTasksService.swift
│   ├── UI/                      #   Shared UI components
│   │   ├── Alert/               #     Alert controllers
│   │   └── Scan/                #     Document scanning
│   ├── Utils/                   #   Core utilities
│   │   ├── ResourceLocalization.swift  # Shared-bundle localization for Interface Builder controls
│   │   ├── PHAsset/             #     Photo library utilities
│   │   ├── FileProvider/        #     File provider utilities
│   │   ├── Files/               #     File operations
│   │   ├── Deeplinks/           #     Deep linking
│   │   └── Sentry/              #     Error tracking
│   ├── AudioPlayer/             #   Audio playback
│   ├── VideoPlayer/             #   Video playback
│   ├── FileProvider/            #   File Provider metadata, services, and action reduction
│   └── DI/                      #   Dependency Injection
│       └── CoreTargetAssembly.swift  # Core service factories
│
├── kDriveResources/             # Shared resources framework (generated KDriveResources* accessors)
│   └── Resources/               #   Single source of shared resources for app and extensions
│       ├── *.lproj/             #     Localizable.strings / .stringsdict (synced from Loco)
│       ├── Assets.xcassets      #     Images, colors, icons
│       └── illu_*.json          #     Shared Lottie illustrations
├── kDriveFileProvider/          # Files app integration (NSFileProviderExtension)
│   ├── FileProviderExtension.swift      # Main provider implementation
│   ├── Enumerators/             #   Directory/file enumeration
│   │   ├── RootEnumerator.swift
│   │   ├── DirectoryEnumerator.swift
│   │   └── WorkingSetEnumerator.swift
│   └── *.entitlements
├── kDriveShareExtension/        # Share sheet extension
├── kDriveActionExtension/       # Action sheet extension
├── kDriveTests/                 # Unit tests (Swift Testing; legacy XCTest)
├── kDriveAPITests/              # API integration tests
├── kDriveUITests/               # UI automation tests
├── kDriveTestShared/            # Shared test utilities
├── TestFlight/                 # English and French TestFlight release notes
├── Docs/                        # Project documentation
│   ├── decisions/               # Architecture Decision Records, index, and MADR template
│   └── test_booklet.MD          # Manual test scenarios
├── Tuist/                       # Tuist configuration
│   ├── Package.swift            #   SPM dependency declarations
│   └── ProjectDescriptionHelpers/   # Build helpers & constants
├── Project.swift                # Tuist project definition
├── scripts/                     # Development scripts
│   └── lint.sh                  #   SwiftLint runner
├── ci_scripts/                  # Xcode Cloud CI — DO NOT run locally
├── .github/
│   ├── github-app.yml           # GitHub app session setup and build/run commands
│   ├── instructions/           # kDrive security review guidance
│   └── workflows/              # GitHub Actions
├── .swiftlint.yml               # SwiftLint rules
├── .swiftformat                 # SwiftFormat config
├── .mise.toml                   # Tool versions
├── .import_loco.yml             # Localization sync config
└── .sonarcloud.properties       # Code quality config
```

## Local Norms

### Command Patterns

```bash
# Install mise if not yet installed
curl https://mise.run | sh

# Bootstrap environment (required before build/lint/test)
mise install
eval "$(mise activate bash --shims)"

# Install SPM dependencies
tuist install

# Generate Xcode project
tuist generate --no-open

# Build
xcodebuild -scheme "kDrive"

# Lint (run before every PR)
scripts/lint.sh

# Run tests
tuist test # Or via Xcode Test Navigator
```

Keep UI tests pinned to an explicit simulator device available in the CI runner's selected Xcode.

### Regenerating Third-Party Licenses

Whenever libraries are updated, regenerate `kDrive/Resources/package-list.json`, the license listing displayed in Settings, and include it in the dependency update commit. Use the Tuist package manifest and checkouts. Run from the repository root:

```bash
mise exec -- tuist install
mise exec -- swift-package-list Tuist/Package.swift --custom-source-packages-path Tuist/.build --output-type json --output-path kDrive/Resources --package-order identity-ascending
```

Commit the generated `kDrive/Resources/package-list.json` with dependency updates. Use `Tuist/Package.swift`, not `Project.swift`, because this project uses Tuist's XcodeProj-based dependency integration.

### Code Style

- **Naming:** Swift standard — `camelCase` for variables/functions, `PascalCase` for types.
- **Max line width:** 130 characters.
- **Indentation:** 4 spaces, LF line endings.
- **Imports:** Alphabetical grouping, blank line after imports.
- **Documentation:** Prefer `///` documentation above protocol declarations to explain their contract and delegate roles. Document stable responsibilities and guarantees, not "current behavior" or temporary implementation details that may quickly change. Keep comments inside implementations sparse; avoid repeating those explanations on stored properties or obvious code.
- **SwiftUI (when used):** Property wrappers must be private (`@State`, `@StateObject`, etc.).
- **Localized strings:** Use localized string keys from `kDriveResources` — never raw string literals.
- **Icons:** Reuse icons from `kDriveResources/Resources/Assets.xcassets` via the generated `KDriveResourcesAsset` accessors (e.g. `KDriveResourcesAsset.close.image`) before falling back to SF Symbols. Use SF Symbols only when no suitable existing icon is available in that catalog.
- **Interface Builder assets:** Configure shared images and colors with typed `KDriveResourcesAsset` accessors in the owning view's `awakeFromNib()` or controller's `viewDidLoad()`. Keep assets in `kDriveResources`; avoid string-based runtime asset attributes and alias lookups. See [ADR-0011](Docs/decisions/0011-ship-shared-resources-only-in-kdrive-resources.md).
- **DI:** Use `@InjectService` from InfomaniakDI for dependency injection. Register core services in [`CoreTargetAssembly.swift`](kDriveCore/DI/CoreTargetAssembly.swift).
- **Early-start DI:** Prefer `@LazyInjectService` during early app startup. See [ADR-0007](Docs/decisions/0007-use-lazy-dependency-resolution-during-app-startup.md).
- **Drive API:** Add authenticated API calls to `DriveApiFetcher` and URL definitions to `Endpoint`, using focused extensions. See [ADR-0010](Docs/decisions/0010-centralize-drive-api-operations-in-kdrive-core.md) for public shares and dedicated transfers.
- **Deep links:** Share matching scheme and host constants between URL construction and parsing; reuse existing constants where available.
- **Concurrency:** Prefer `async/await`, structured concurrency, and actor isolation over locks and queues for shared state. Preserve callback ordering and lifecycle guarantees explicitly. See [ADR-0008](Docs/decisions/0008-prefer-actor-isolation-for-shared-mutable-state.md).
- **Off-actor work:** Prefer `@concurrent` async functions called from `Task { ... }` over `Task.detached` when the goal is to run work off the caller's actor.
- **Data persistence:** Use `RealmAccessor`-backed transactions for background writes and keep live Realm objects on their owning thread. See [ADR-0009](Docs/decisions/0009-route-background-realm-writes-through-realm-accessor.md).
- **Realm migrations:** Any schema-affecting change to a Realm `Object` or `EmbeddedObject` must increment the matching `RealmSchemaVersion` (`drive` or `upload`) in `kDriveCore/Data/Cache/DriveFileManager/DriveFileManagerConstants.swift`. Update the corresponding migration block when existing data needs migration.
- **Manager pattern:** Core data managers follow the *Manager naming (AccountManager, DriveFileManager, DriveInfosManager, AvailableOfflineManager).
- **File Provider:** `BackgroundUploadSessionManager` and `BackgroundDownloadSessionManager` handle background upload/download.

- **Sentry Build Details (app size):** Use Preprod `/api/0/organizations/sentry/preprodartifacts/<buildId>/{build-details,size-analysis}/`.

### Testing

- **Unit tests:** `kDriveTests/` — XCTest-based, fast tests.
- **API tests:** `kDriveAPITests/` — API integration tests requiring network.
- **UI tests:** `kDriveUITests/` — XCTest UI automation.
- **Setup:** Duplicate `kDriveTests/Env.sample.swift` → `kDriveTests/Env.swift` and fill credentials.
- **Run:** `tuist test` or Xcode Test Navigator.
- **CI:** GitHub Actions run tests on PRs.

### PR Checklist

- Run `scripts/lint.sh` — no lint errors.
- Use Conventional Commits for commit messages (must begin with an uppercase letter).
- Localize all user-facing strings via resource files.
- Ensure Realm models define proper primary keys for thread safety.
- When modifying Realm models, verify the matching `RealmSchemaVersion` was incremented and the migration block handles existing data when needed.
- Never use `ci_scripts/` locally.
- Test background uploads/downloads if modifying File Provider.

### Learned Preferences

- When updating TestFlight changelogs, amend the existing notes and keep descriptions high-level.
- Write new tests with Swift Testing (`import Testing`, `@Suite`, `@Test`, `#expect`, and `#require`) rather than XCTest.

## Self-correction

> This section is for you, the future agent.
>
> 1. **Stale Map:** If you encounter a file or folder not listed in the "Context Map", update the map in this file.
> 2. **New Norms:** If the user corrects you (e.g., "Don't use X, use Y"), add that rule to the "Local norms" section immediately so you don't make the mistake again.
> 3. **Refinement:** If you find this file is too verbose, prune it. Keep it high-signal.
