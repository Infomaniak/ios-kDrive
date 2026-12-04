---
status: accepted
---

# Preserve uploads through involuntary disconnection

## Context and Problem Statement

An involuntary disconnection, such as a failed token refresh, can interrupt uploads without the user asking to cancel them. Previously, account removal called the photo-sync disable path even for involuntary disconnections. Temporary loss of authentication needs to stop upload attempts while preserving the work needed to resume them.

## Considered Options

* Use the photo-sync disable path during account removal, including for involuntary disconnections (previous behavior).
* Pause photo sync and persist an authentication block on pending uploads for the disconnected account.

## Decision Outcome

Chosen option: persist an authentication block and pause photo sync, because losing authentication should stop attempts without discarding the user's pending uploads or photo-sync settings. Keep pending regular and photo uploads and their source data. After reauthentication, clear the block only for pending uploads owned by that account whose destination drive is available, then rebuild the queues.

### Consequences

* The block survives a database reopen. Ordinary retry paths and late callbacks must leave blocked records intact.
* Blocking a pending upload replaces its previous error with `uploadAuthenticationRequired`. Unblocking clears that marker and restores the default retry budget. Reauthentication leaves errors on unblocked uploads alone, and completed upload history stays intact.
* Explicitly disabling photo sync can cancel that account's blocked photo uploads; it must preserve other accounts' blocked uploads.

### Confirmation

[`AccountManager.swift`](../../kDriveCore/Data/Cache/AccountManager.swift) coordinates disconnection and reauthentication. [`UploadService.swift`](../../kDriveCore/Data/Upload/Servicies/UploadService/UploadService.swift) persists and clears the block. [`UTUploadAuthentication.swift`](../../kDriveTests/kDriveCore/UTUploadAuthentication.swift) covers retention, retry paths, late callbacks, account and drive scoping, and explicit disablement.

## More Information

* [Preserve uploads on involuntary disconnection](https://github.com/Infomaniak/ios-kDrive/commit/4dd60d58e51cb9d04ade22de5dee8657c5bf6939)
* [Cancel blocked photo uploads when explicitly disabling sync](https://github.com/Infomaniak/ios-kDrive/commit/ff828b20bf68f90ea3b49a892aaa448e6db656ab)
