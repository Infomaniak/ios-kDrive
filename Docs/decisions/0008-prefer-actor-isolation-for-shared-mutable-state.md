---
status: accepted
---

# Prefer actor isolation for shared mutable state

## Context and Problem Statement

Uploads and File Provider receive framework callbacks that can overlap with work already in progress. Shared state needs a clear owner, and callers rely on ordering, cancellation, and completion behavior even when work moves from a synchronous callback into Swift concurrency.

## Considered Options

`AGENTS.md` records the preference and its scope. It does not record a formal comparison of alternatives.

* Coordinate shared state using explicit locks or serial dispatch queues.
* Use actor isolation for shared state and `async/await` with structured concurrency for related work.

## Decision Outcome

Chosen option: prefer actor isolation and structured concurrency where they can express the required behavior. Actor isolation gives shared state a clear owner checked by the compiler. Structured concurrency ties child work to the lifetime of the task that started it. When a synchronous framework callback feeds async work, preserve any required ordering and lifecycle guarantees at the bridge.

### Consequences

* An actor serializes access to its isolated state, but it can run other work during an `await`. Claim a state transition before suspending when it must happen only once.
* When callback arrival order matters, use an ordered handoff. Starting a separate task for each callback does not preserve arrival order by itself.
* Locks and dispatch queues remain options where native concurrency cannot express the required behavior.

### Confirmation

[`DynamicIslandTaskCompletion.swift`](../../kDriveCore/Data/Upload/DynamicIslandTaskCompletion.swift) owns completion state on `MainActor` and claims completion before awaiting cleanup. [`UTDynamicIslandTaskCompletion.swift`](../../kDriveTests/kDriveCore/UTDynamicIslandTaskCompletion.swift) covers competing callbacks and completion after cleanup. [ADR-0004](0004-serialize-file-provider-working-set-enumeration.md) documents a separate example of preserving callback order with a single consumer.

## More Information

* [Record the Swift concurrency preference in `AGENTS.md`](https://github.com/Infomaniak/ios-kDrive/commit/40e888733a5a29f915bc14f17feda1132260269a)
* [Prevent Dynamic Island continuation completion races](https://github.com/Infomaniak/ios-kDrive/commit/cc3c94f3b94c978e14a9ba32c0eae4ed106acf33)
