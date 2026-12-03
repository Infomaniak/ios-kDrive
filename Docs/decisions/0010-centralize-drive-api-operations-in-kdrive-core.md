---
status: accepted
---

# Centralize Drive API operations in kDriveCore

## Context and Problem Statement

Drive operations share URL conventions, authentication, decoding, and API error handling. The app and its extensions need a common interface so feature code can call a Drive operation without assembling its own request.

## Considered Options

The repository documents the adopted structure. The alternatives below describe the design boundary; no historical evaluation was recorded.

* Build URLs and send Drive requests where each feature needs them.
* Define URL builders centrally and expose Drive operations through a shared fetcher, with a separate fetcher for public-share access.

## Decision Outcome

Chosen option: keep authenticated Drive operations in `DriveApiFetcher` and URL builders in `Endpoint`, both in `kDriveCore`. This keeps URL and query construction separate from request execution. Fetcher methods select the endpoint, HTTP method, and request body or parameters, then reuse the authenticated request path, decoding, and error mapping.

### Consequences

* Use focused extensions such as `DriveApiFetcher+Upload.swift`, `DriveApiFetcher+Listing.swift`, `Endpoint+Files.swift`, and `Endpoint+Share.swift` to group related operations.
* Use `PublicShareApiFetcher` for link-scoped public-share access, which has its own request and response handling, including password challenges. Its URL builders still live in `Endpoint+Share.swift`. Actions performed as a signed-in Drive user, such as importing files from a share into a Drive, remain in `DriveApiFetcher`.

### Confirmation

[`DriveApiFetcher.swift`](../../kDriveCore/Data/Api/DriveApiFetcher.swift) shows authenticated operations and shared response handling. [`Endpoint.swift`](../../kDriveCore/Data/Api/Endpoint.swift) defines the common URL building blocks. [`PublicShareApiFetcher.swift`](../../kDriveCore/Data/Api/PublicShareApiFetcher.swift) and [`Endpoint+Share.swift`](../../kDriveCore/Data/Api/Endpoint+Share.swift) show the separate public-share request path and shared location for endpoint definitions.

## More Information

* [Split endpoint definitions into focused extensions](https://github.com/Infomaniak/ios-kDrive/commit/1aff48b17d627a28624d17603e75c4eddd249428)
* [ADR-0006: Preserve the trust level of shared content](0006-preserve-the-trust-level-of-shared-content.md)
