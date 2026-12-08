---
status: accepted
---

# Use lazy dependency resolution during app startup

## Context and Problem Statement

`AppDelegate` must register the dependency graph early in launch. Resolving services while startup objects are still being created can initialize parts of that graph too soon and lead to dependency-resolution deadlocks. Startup needs separate points for registering factories and resolving the services that use them.

## Considered Options

The original guidance records the preference and its reason. These options describe the trade-off; no broader evaluation was recorded.

* Resolve startup dependencies eagerly as their consumers are initialized.
* Register factories early and defer routine service resolution until first use.

## Decision Outcome

Chosen option: register factories early and prefer `@LazyInjectService` for services held by early startup objects. Deferring resolution until first use reduces the risk of deadlocks during initialization. Use ordinary `@InjectService` when the dependency graph is ready and the service can be resolved safely at that point.

### Consequences

* First access still resolves the service. Callers must respect registration order and any thread requirements at that point.
* Services with a known initialization constraint can be resolved explicitly at the right point. Matomo is resolved during assembly on the main thread to avoid a known deadlock.

### Confirmation

[`AppDelegate.swift`](../../kDrive/AppDelegate.swift) creates `KDriveTargetAssembly` during startup and declares its launch services with `@LazyInjectService`. [`AppFactoryService.swift`](../../kDrive/Utils/AppFactoryService.swift) shows the explicit Matomo initialization after registration.

## More Information

* [Use lazy injection for `AccountManager` in `AppDelegate`](https://github.com/Infomaniak/ios-kDrive/commit/39b2c420d1c803f4cd86417c86040b4064fc9b99)
* [Resolve Matomo on the main thread to prevent a deadlock (PR #1752)](https://github.com/Infomaniak/ios-kDrive/pull/1752)
