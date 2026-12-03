---
status: accepted
---

# Serialize File Provider working-set enumeration

## Context and Problem Statement

The system can ask the File Provider extension to enumerate working-set changes while another request is in flight, or invalidate the enumerator while it is still processing a request. The enumerator needs to order change requests and handle invalidation without leaving observers waiting for completion.

## Considered Options

* Process each request independently (previous design).
* Serialize change requests per working-set enumerator and coordinate them with invalidation.

## Decision Outcome

Chosen option: serialize change requests, because the enumerator must process changes in order and complete observers even when it is invalidated. Invalidation cancels outstanding requests instead of letting them continue on an invalidated enumerator.

### Consequences

* Later requests wait for earlier requests on the same enumerator. Other enumerators can continue independently.

### Confirmation

[`WorkingSetEnumerator.swift`](../../kDriveFileProvider/Enumerators/WorkingSetEnumerator.swift) implements request serialization and invalidation. [`UTWorkingSetEnumerator.swift`](../../kDriveTests/kDriveCore/FileProvider/UTWorkingSetEnumerator.swift) covers the request lifecycle.

## More Information

* [Serialize working-set enumeration and handle invalidation safely](https://github.com/Infomaniak/ios-kDrive/commit/5a33766384e12abc54886ce0288587152131637a)
