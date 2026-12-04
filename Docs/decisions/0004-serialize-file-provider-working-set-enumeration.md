---
status: accepted
---

# Serialize File Provider working-set enumeration

## Context and Problem Statement

File Provider can call `enumerateItems` on a working-set enumerator while an earlier request is in flight. Previously, a new request cancelled the previous task, and a later request could start enumeration again after invalidation. The enumerator needs to preserve request order and stop accepting work once invalidated.

## Considered Options

* Cancel and replace the task on each request (previous design).
* Enqueue requests in a stream and use one consumer per working-set enumerator.

## Decision Outcome

Chosen option: use one consumer per enumerator, because it processes requests in stream enqueue order without sharing mutable task state. Concurrent submissions have no separate callback arrival-order guarantee. Invalidation cancels the consumer and closes the request stream. The consumer checks cancellation before delivering items and again before sending the completion callback.

### Consequences

* Later-enqueued requests wait for earlier-enqueued requests on the same enumerator instead of cancelling them. Other enumerators can continue independently.
* Invalidation discards queued and subsequent requests. In-flight work stops at the next cancellation check and may be discarded without a completion callback.

### Confirmation

[`WorkingSetEnumerator.swift`](../../kDriveFileProvider/Enumerators/WorkingSetEnumerator.swift) implements the request stream and cancellation checks. [`UTWorkingSetEnumerator.swift`](../../kDriveTests/kDriveCore/FileProvider/UTWorkingSetEnumerator.swift) covers request order, invalidation with work in flight or queued, and invalidation during item delivery.

## More Information

* [Serialize working-set enumeration and handle invalidation safely](https://github.com/Infomaniak/ios-kDrive/commit/5a33766384e12abc54886ce0288587152131637a)
