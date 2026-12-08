---
status: accepted
---

# Preserve the trust level of shared content

## Context and Problem Statement

kDrive receives user-owned files and content controlled by other people through authenticated Infomaniak APIs. The app needs to decide whether to trust the content based on where it came from and who controls it. A trusted API can deliver files or metadata that another user supplied.

## Considered Options

The security review guidance records the adopted model. It does not record an evaluation of alternatives. The distinction it makes is between these approaches:

* Classify content according to the trust placed in the API or transport delivering it.
* Classify content according to its origin and who controls it, independently of the transport.

## Decision Outcome

Chosen option: preserve the trust level of the content's origin, because an authenticated API response establishes the delivery channel without changing who controls the files and metadata. Treat public-share content as untrusted. Treat private-share and Shared With Me content as untrusted when someone else controls it. A share token grants access only to the scoped resource and permitted operations.

### Consequences

* Keep share routes' authorization contexts separate from each other and from the authenticated Drive context. Check operations against the relevant account, resource, and share capabilities.
* Storing shared content in the app sandbox or in Realm does not change its trust classification.
* User-owned content still needs safe handling when malformed or unexpectedly large.

### Confirmation

Apply the [kDrive security review instructions](../../.github/instructions/kdrive-security.instructions.md#trust-model) when changing share routes, storage, or rendering. Review that validation uses the content's origin and that authorization stays scoped to the intended resource and operation.

## More Information

* [Add kDrive security review instructions](https://github.com/Infomaniak/ios-kDrive/commit/e51287ffd047a5139ecfe0e3dc2afc80bb56f9a9)
