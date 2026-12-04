---
status: accepted
---

# Route background Realm writes through RealmAccessor

## Context and Problem Statement

kDrive writes to Realm from background work such as uploads and downloads. Live Realm instances and the managed objects they return are thread-confined. Background callers need a safe way to open the correct database and apply updates without borrowing a Realm from another thread. The transaction API also gives writes a place to request protection from sudden termination.

## Considered Options

* Have callers obtain a Realm directly and manage their own writes (the earlier design exposed `DriveFileManager.getRealm()`).
* Give callers a transaction API backed by a `RealmAccessor` for the appropriate database.

## Decision Outcome

Chosen option: use `Transactionable` for background writes, backed by a `TransactionExecutor` and `RealmAccessor`. The accessor opens and refreshes a Realm on the executing thread. The caller fetches and mutates managed objects inside the write transaction, so the code that launches background work does not need to own a Realm for it.

### Consequences

* Pass identifiers into a write and look up the live objects inside the transaction. To use results across threads, pass values or frozen snapshots rather than live managed objects.
* Select the transaction instance for the data being written. Drive data and pending uploads have separate Realm configurations and schema versions.
* `TransactionExecutor` uses an expiring activity by default for writes to request protection from sudden termination. Reads do not get this protection. A write can opt out with `withExpiringActivity: false`, as the upload operation's transaction does.

### Confirmation

[`RealmAccessor.swift`](../../kDriveCore/Data/Database/RealmAccessor.swift) opens the configured Realm, [`DriveFileManager.swift`](../../kDriveCore/Data/Cache/DriveFileManager/DriveFileManager.swift) exposes its database through `Transactionable`, and [`UploadOperation+Database.swift`](../../kDriveCore/Data/Upload/UploadQueue/Operation/UploadOperation+Database.swift) shows a background write through the uploads database.

## More Information

* [Introduce the transaction API for safe Realm access (PR #1167)](https://github.com/Infomaniak/ios-kDrive/pull/1167)
* [Remove `BackgroundRealm` and migrate its callers](https://github.com/Infomaniak/ios-kDrive/commit/2ecd23cbf54bdf8c8b8761fa489e70f05fda611c)
