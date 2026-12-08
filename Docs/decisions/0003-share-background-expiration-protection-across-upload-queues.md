---
status: accepted
---

# Share background expiration protection across upload queues

## Context and Problem Statement

Regular uploads and photo sync use separate queues in the same process. Each queue used to own its own background activity and react to expiration independently. Expiration needs a coordinated pause so that neither queue starts more work while running uploads are being rescheduled and their state is saved.

## Considered Options

* Give each queue its own background activity and expiration handler (previous design).
* Coordinate both queues through one shared background activity.

## Decision Outcome

Chosen option: use one main-actor-owned background activity for both queues, because one owner can suspend both queues before collecting running operations. Wait for each operation's rescheduling attempt, including its database work and error handling, to return. Then notify the user if needed and end the activity. Queued work that has not started stays queued.

### Consequences

* The coordinator owns the lifecycle: it ignores duplicate or stale expiration callbacks, releases the activity when both queues are idle, and acquires a fresh one when work resumes.
* The coordinator waits for the attempts to finish even if a database write fails. Ending the activity does not guarantee that every reschedule was persisted.
* If a continued-processing task is already protecting uploads, expiration of the legacy activity ends that activity without pausing the queues.

### Confirmation

[`UploadBackgroundActivity.swift`](../../kDriveCore/Data/Upload/UploadBackgroundActivity.swift) owns the activity lifecycle. [`UploadService.swift`](../../kDriveCore/Data/Upload/Servicies/UploadService/UploadService.swift) implements the ordered pause, and [`UploadOperation+ExpiringActivityDelegate.swift`](../../kDriveCore/Data/Upload/UploadQueue/Operation/UploadOperation+ExpiringActivityDelegate.swift) completes each attempt after handling any error. [`UTUploadBackgroundActivity.swift`](../../kDriveTests/kDriveCore/UTUploadBackgroundActivity.swift) covers sharing, restart after idle, expiration cleanup, and continued-processing protection.

## More Information

* [Share background expiration protection across upload queues](https://github.com/Infomaniak/ios-kDrive/commit/ab0ba6ece2dce09e8cce006f6fa7cc6719b9720b)
* [Prevent legacy expiration from stopping Dynamic Island uploads](https://github.com/Infomaniak/ios-kDrive/commit/d82aea41e603542aac9eda07c7376b1b71acfcd0)
