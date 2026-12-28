# Architecture Decision Records

This directory records decisions that shape kDrive for iOS, including target boundaries, data lifecycles, and security assumptions. An ADR explains the context, the options, the choice, and its trade-offs. Use the root [README](../../README.md) for the architecture overview and [AGENTS.md](../../AGENTS.md) for day-to-day contributor rules.

## Add or change a decision

1. Copy [`adr-template.md`](adr-template.md) into this directory. Use the next unused number after the highest existing one and a short, lowercase, hyphenated filename: `NNNN-title-with-dashes.md`. Keep one decision per file.
2. Use [MADR 4.0](https://adr.github.io/madr/): describe the problem, list the options considered, and state what was chosen and why. Include consequences and how to confirm the decision where useful. Link to the supporting issue, PR, implementation, or tests.
3. Use `proposed` for an open decision and `accepted` once agreed. When documenting an older decision, cite the evidence and note any unknown rationale or alternatives. Add optional metadata such as `date` only when it is known.
4. Add the numbered record to the index below in the same commit. If a new decision replaces an accepted one, keep the old file, mark its status `superseded by ADR-NNNN`, and link the two records. A replacement chain must end at a record that has not been superseded.

## Validate changes

Run `python3 scripts/validate_adrs.py` from the repository root before opening a PR. The **ADR validation** check runs the same command in CI. It checks filenames, status, required MADR headings, leftover template placeholders, index entries, supersession links, and repository-relative link paths. CI checks path spelling on a case-sensitive filesystem. External URLs are never fetched.

## Decisions

* [ADR-0001: Centralize app resources in kDriveResources](0001-centralize-app-resources-in-kdrive-resources.md)
* [ADR-0002: Preserve uploads through involuntary disconnection](0002-preserve-uploads-through-involuntary-disconnection.md)
* [ADR-0003: Share background expiration protection across upload queues](0003-share-background-expiration-protection-across-upload-queues.md)
* [ADR-0004: Serialize File Provider working-set enumeration](0004-serialize-file-provider-working-set-enumeration.md)
* [ADR-0005: Bound and prioritize Spotlight indexing](0005-bound-and-prioritize-spotlight-indexing.md)
* [ADR-0006: Preserve the trust level of shared content](0006-preserve-the-trust-level-of-shared-content.md)
* [ADR-0007: Use lazy dependency resolution during app startup](0007-use-lazy-dependency-resolution-during-app-startup.md)
* [ADR-0008: Prefer actor isolation for shared mutable state](0008-prefer-actor-isolation-for-shared-mutable-state.md)
* [ADR-0009: Route background Realm writes through RealmAccessor](0009-route-background-realm-writes-through-realm-accessor.md)
* [ADR-0010: Centralize Drive API operations in kDriveCore](0010-centralize-drive-api-operations-in-kdrive-core.md)
* [ADR-0011: Resolve file action state from surface-owned inputs](0011-resolve-file-action-state-from-surface-owned-inputs.md)
