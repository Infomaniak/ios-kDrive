---
status: accepted
---

# Bound and prioritize Spotlight indexing

## Context and Problem Statement

Spotlight makes kDrive files discoverable outside the app, but a drive can contain more files than a practical on-device index should process in one pass. The app needs to limit background indexing while still surfacing files people are likely to look for.

## Considered Options

* Build a bounded index without giving favorites and offline files explicit priority (initial design).
* Keep indexing bounded and give favorites and offline files priority.

## Decision Outcome

Chosen option: keep indexing bounded and prioritize favorites and offline files, because the index should surface useful files within the amount of work the app can do on-device.

### Consequences

* Spotlight results can omit lower-priority files. The index represents a subset of Drive content.

### Confirmation

Review the candidate selection and limits in [`SpotlightIndexer.swift`](../../kDriveCore/App%20Intents/SpotlightIndexer.swift) and [`KDriveFileEntity.swift`](../../kDriveCore/App%20Intents/KDriveFileEntity.swift). [`SceneDelegate.swift`](../../kDrive/SceneDelegate.swift) starts indexing in the background after scene setup refreshes the cache.

## More Information

* [Introduce Spotlight indexing (PR #2016)](https://github.com/Infomaniak/ios-kDrive/pull/2016)
* [Prioritize favorites and offline files in Spotlight indexing (PR #2027)](https://github.com/Infomaniak/ios-kDrive/pull/2027)
