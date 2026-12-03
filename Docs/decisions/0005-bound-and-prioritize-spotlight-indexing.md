---
status: accepted
---

# Bound and prioritize Spotlight indexing

## Context and Problem Statement

Spotlight makes kDrive files discoverable outside the app, but a drive can contain more files than a practical on-device index should process in one pass. The app needs to limit background indexing while still surfacing files people are likely to look for.

## Considered Options

* Build a bounded index ordered by most recently modified files (initial design).
* Keep indexing bounded and give favorites and offline files priority.

## Decision Outcome

Chosen option: keep full index rebuilds bounded and prioritize favorites and offline files, so they are more likely to appear within the existing limit. A full rebuild selects up to 500 eligible cached items per drive, ordered by favorite status first, then offline availability, then most recently modified. The original changes do not document why 500 was chosen.

### Consequences

* Spotlight results can omit lower-priority files. The index represents a subset of Drive content.

### Confirmation

Review the candidate sort and per-drive limit in [`SpotlightIndexer.swift`](../../kDriveCore/App%20Intents/SpotlightIndexer.swift). [`SceneDelegate.swift`](../../kDrive/SceneDelegate.swift) starts the full rebuild in the background after the scene setup's refresh routine returns, including when that routine handles a refresh error.

## More Information

* [Introduce Spotlight indexing (PR #2016)](https://github.com/Infomaniak/ios-kDrive/pull/2016)
* [Prioritize favorites and offline files in Spotlight indexing (PR #2027)](https://github.com/Infomaniak/ios-kDrive/pull/2027)
