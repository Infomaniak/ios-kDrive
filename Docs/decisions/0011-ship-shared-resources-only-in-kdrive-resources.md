---
status: proposed
---

# Ship shared resources only in kDriveResources

## Context and Problem Statement

[ADR-0001](0001-centralize-app-resources-in-kdrive-resources.md) removed the duplicate resources from `kDriveCore`, but the app, the Share extension and the Action extension still bundled their own copies of the shared asset catalog, translations and Lottie animations. Each copy is shipped in the final archive, which accounted for most of the app's avoidable size.

Interface Builder resolves named images and colors only in the bundle containing the storyboard or XIB. Removing the app's copies therefore breaks every storyboard and XIB reference to a shared image or color unless those references move elsewhere.

## Considered Options

* Keep a copy of the shared resources in the app and each extension bundle (previous design).
* Ship shared assets and Lottie animations only in `kDriveResources`, and configure shared images and colors in code with typed `KDriveResourcesAsset` accessors.
* Move storyboards and XIBs into the `kDriveResources` bundle so Interface Builder lookups resolve there.

## Decision Outcome

Chosen option: ship shared resources only in `kDriveResources` and configure Interface Builder assets in code, because it removes every duplicate copy while keeping a single, compile-checked access path to shared resources. Moving nibs into the resources framework would mix UI code ownership into a resource-only target and still require bundle-aware loading at every call site.

### Consequences

* The app keeps only `LaunchAssets.xcassets` for assets that iOS reads from the app bundle itself: the launch screen images and background color, the Home Screen shortcut icons referenced by `UIApplicationShortcutItemIconFile`, and the `infomaniakColor` global accent color. The Action extension keeps its own icon catalog.
* Storyboards and XIBs no longer reference shared images or colors. Views set them in `awakeFromNib()` and controllers in `viewDidLoad()`, so Interface Builder no longer previews them, and some outlets exist only for this configuration.
* Translations are out of scope here: LocalizeKit resolves Interface Builder translation keys in `Bundle.main`, so the app and extensions keep their own `Localizable.strings` copies until a dedicated change addresses them.
* Global accent colors cannot be read from a framework catalog. Extensions set their tint color explicitly, and any target using `ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME` must contain that color in its own catalog.
* Unresolved asset references now fail at compile time through generated accessors instead of falling back silently to the color stored in the nib.

### Confirmation

Shared assets (`Assets.xcassets` and the shared Lottie animations) live in `kDriveResources/Resources/`, which only the `kDriveResources` target declares in [`Project.swift`](../../Project.swift). App-only assets such as `LaunchAssets.xcassets` stay in `kDrive/Resources/`, so the app uses plain globs without exclusion lists. `kDriveTests/ResourceAssetsTests.swift` loads nibs and checks that shared images, dynamic colors and button states resolve without the app catalog.

## More Information

* Extends [ADR-0001](0001-centralize-app-resources-in-kdrive-resources.md), which centralized resource access but kept the app's own copies.
* [Reduce binary size by consolidating shared resources (#2059)](https://github.com/Infomaniak/ios-kDrive/pull/2059)
