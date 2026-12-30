---
status: proposed
---

# Resolve file action state from surface-owned inputs

## Context and Problem Statement

File actions appear in floating panels and context menus. Some actions depend on state that changes while they are visible. For example, Available Offline depends on a persisted Realm flag, the local copy, and the download queue.

The legacy design has these problems:

* Action definitions are shared static class instances with mutable loading and enabled state, which every panel resets before use.
* Cells query services to decide what to display.
* Derived state is computed in several places with different rules. For example, the single-file cell, the multi-selection cell, the toggle direction, and the file list each define Available Offline differently.

These issues make rules hard to change consistently and leave behavior dependent on the order of callbacks.

## Considered Options

* Keep shared mutable action instances and let cells query services.
* Give each action an observable state object or publisher that cells subscribe to.
* Have each surface build inputs, map them through pure functions to rendering values, and resolve them again when its existing observers report a change.

## Decision Outcome

Chosen option: surfaces build inputs and map them through pure functions to `FileActionItem` values. This gives each rule one authoritative definition and keeps mappings testable without UIKit or a database. It also reuses the existing `ObservationToken` observers instead of adding a reactive framework or a shared action coordinator, and actions can migrate one at a time.

* **Domain state:** Domain-derived state and selection rules live in `kDriveCore`, such as `AvailableOfflineStatus` and `AvailableOfflineChange`. Panels, list cells, and execution share them.
* **Inputs and rendering:** A panel's data source is the only place that reads Realm, the file system, or the download queue for a migrated action. Its `actionItem(for:)` method returns the item rendered by `FloatingPanelActionCollectionViewCell.configure(with:)`. Actions that are not migrated keep their legacy configuration.
* **Execution:** Async APIs replace callback and `DispatchGroup` flows, such as `AvailableOfflineToggle`. Every targeted file completes exactly once. Domain work is owned by `DriveFileManager` and `DownloadQueue`, so it outlives the panel. Surfaces own only feedback.
* **Identity:** Migrated actions are identified by `FloatingPanelAction` identity, not by a captured `IndexPath`.

### Consequences

* To migrate another action, add a `FileActionItem` factory, return it from `actionItem(for:)`, and remove the action's legacy branch from the cell.
* High-frequency progress remains a cell-owned observation keyed by an explicit file or archive identifier, so the whole list is not resolved again on every progress update.
* Migration preserves behavior. Existing quirks are kept and named in tests until they are changed deliberately:
  * A flagged file without a local copy or pending download is displayed as not available. Tapping it removes the flag.
  * A pending download is displayed as downloading even when the file is not flagged.
* Async completion runs one or two main-actor turns later than the previous synchronous callbacks.

### Confirmation

[`AvailableOfflineStatus.swift`](../../kDriveCore/Data/Cache/AvailableOfflineStatus.swift), [`AvailableOfflineChange.swift`](../../kDriveCore/Data/Cache/AvailableOfflineChange.swift), and [`AvailableOfflineToggle.swift`](../../kDriveCore/Data/Cache/AvailableOfflineToggle.swift) hold the domain rules and async execution.

[`FileActionItem.swift`](../../kDrive/UI/Controller/Files/FileActionItem.swift) and [`FileActionItem+AvailableOffline.swift`](../../kDrive/UI/Controller/Files/FileActionItem+AvailableOffline.swift) define the rendering values.

[`FileActionsFloatingPanelViewController.swift`](../../kDrive/UI/Controller/Files/FileActionsFloatingPanelViewController.swift) and [`MultipleSelectionFloatingPanelViewController.swift`](../../kDrive/UI/Controller/Files/MultipleSelectionFloatingPanelViewController.swift) contain the `actionItem(for:)` seam.

Tests in [`kDriveTests/kDriveCore/AvailableOffline`](../../kDriveTests/kDriveCore/AvailableOffline), [`UTFileActionItemAvailableOffline.swift`](../../kDriveTests/kDrive/UTFileActionItemAvailableOffline.swift), and [`UTFloatingPanelActionCollectionViewCell.swift`](../../kDriveTests/kDrive/UTFloatingPanelActionCollectionViewCell.swift) pin the rules, ordering, exactly-once completion, and cell rendering.

## More Information

* [ADR-0008: Prefer actor isolation for shared mutable state](0008-prefer-actor-isolation-for-shared-mutable-state.md)
