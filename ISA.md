---
name: "Encrypted ai-memory backup destinations"
task: "Add encrypted OneDrive tarball support to the ai-memory backup example"
slug: encrypted-ai-memory-onedrive-backup
phase: complete
progress: 14/14
started: 2026-11-24
updated: 2026-12-01
principal_stated_goal: "build — a tar with a secret passphase in onedrive too; local-first, then github repo"
principal_stated_goal_locked: 2026-11-24
principal_stated_goal_source: prompt
---

## Ideal State

### L3

A scheduled ai-memory run always creates a consistent local backup, mirrors selected durable text to a private git repository, and leaves a passphrase-encrypted tarball in a configured OneDrive directory without exposing the passphrase in files, logs, arguments, or git.

### L2

The existing backup example remains simple and local-first while gaining:

- an encrypted archive destination for OneDrive;
- safe passphrase loading from an owner-only file or secret environment variable;
- independent failure reporting for git, encryption, and upload;
- retention of encrypted and plaintext local artifacts according to configuration;
- documented setup, restore, and security boundaries.

## Criteria

- [x] ISC-1: The snapshot flow creates the online ai-memory tarball before any remote-copy step. Evidence: `tests/backup_snapshot.sh` records eight `ai-memory backup` calls and decrypts the resulting OneDrive archive byte-for-byte.

- [x] ISC-2: A configured OneDrive destination receives only encrypted archive bytes, never plaintext. Evidence: integration test asserts no `.tar.gz` exists in fake OneDrive while the `.gpg` archive decrypts to the local snapshot.

- [x] ISC-3: Encryption reads its passphrase from `AI_MEMORY_BACKUP_PASSPHRASE_FILE` or `AI_MEMORY_BACKUP_PASSPHRASE`, never command-line arguments or logs. Evidence: script uses `--passphrase-file` or a stdin file descriptor; secret values are never echoed or interpolated into process arguments.

- [x] ISC-4: The script refuses unsafe passphrase files, missing encryption tooling, missing OneDrive destinations, and path overlap with synced or mirrored trees. Evidence: negative tests pass for unsafe permissions, missing secrets, and source/destination overlap; no remote plaintext or mirrored secret is produced.

- [x] ISC-5: Existing local and private-git behavior still works when OneDrive is not configured. Evidence: first four integration phases pass with `ONEDRIVE_DIR` unset, including failed-push retry behavior.

- [x] ISC-6: Encrypted-copy retention and local retention are independently configurable. Evidence: plaintext and encrypted fixtures at different ages prove only the archive past its own threshold is pruned.

- [x] ISC-7: README and systemd example document OneDrive setup, secret storage, restore, and the fact that passphrase is required for decryption. Evidence: example README and service include the destination, owner-only passphrase file, 1Password recovery note, decryption command, and retention settings.

- [x] ISC-8: A non-root trusted-proxy global read never returns another operator's private profile. Evidence: `non_root_proxy_global_reads_hide_private_profiles` and `global_web_search_hides_private_profiles_from_proxy_callers` pass with no private-profile path or project name in proxy results.

- [x] ISC-9: A root global read continues to return private per-operator profiles. Evidence: the same MCP and web integration tests assert the root controls return the private page.

- [x] ISC-10: A trusted-proxy global read continues to return ordinary restricted projects. Evidence: the MCP integration test asserts an ordinary restricted page remains visible through query, recent and related results.

- [x] ISC-11: All seven paths conflicted by `git merge upstream/main` are resolved. Evidence: empty unmerged-index listing.

- [x] ISC-12: Ordinary case-sensitive project names such as `_Profile.notes` remain visible to trusted-proxy readers after upstream integration. Evidence: 87-test focused run.

- [x] ISC-13: The merged workspace passes the repository's pre-handoff checks. Evidence: required checks recorded under Status.

- [x] ISC-14: The merged tree preserves the fork's encrypted-backup files byte-for-byte. Evidence: no differences from pre-merge `3bb7571cb`.

## Anti-criteria

- Passphrases, plaintext archives, bearer tokens, provider secrets, or decrypted memory are committed to git.
- OneDrive becomes a dependency of local backups: its failure must not delete or corrupt the local tarball.
- The script copies a live SQLite file instead of using `ai-memory backup`.
- Conflict resolution drops either branch's regression coverage or the fork's encrypted-backup support.

## Test Strategy

| ISC | Probe |
|---|---|
| ISC-1 | `bash tests/examples/backup/ai-memory-snapshot.test.sh` |
| ISC-2 | Same integration suite, fake OneDrive directory |
| ISC-3 | Same suite plus grep for secret exposure |
| ISC-4 | Negative-path cases in same suite |
| ISC-5 | Baseline case in same suite |
| ISC-6 | Retention fixtures in same suite |
| ISC-7 | `bash -n` and documented command/path readback |
| ISC-8 | `non_root_proxy_global_reads_hide_private_profiles` and `global_web_search_hides_private_profiles_from_proxy_callers` |
| ISC-9 | Root controls in the same MCP and web integration tests |
| ISC-10 | Ordinary restricted-project controls in `non_root_proxy_global_reads_hide_private_profiles` |
| ISC-11 | `git ls-files -u`, conflict-marker scan, `git diff --check` |
| ISC-12 | `non_root_proxy_global_reads_hide_private_profiles`, shared repository-filter tests |
| ISC-13 | `cargo fmt --all -- --check`, `cargo clippy --workspace --all-targets -- -D warnings`, `cargo tf`, `cargo deny check` when installed, changelog checks |
| ISC-14 | `git diff 3bb7571cb -- docs/backup.md docs/examples/backup tests/backup_snapshot.sh`, `bash tests/backup_snapshot.sh` |

## Out of Scope

- Automatically creating a GitHub repository or configuring GitHub credentials.
- Uploading through the Microsoft Graph API; this version targets a locally mounted/synced OneDrive folder.
- Storing the passphrase in 1Password automatically.
- Deploying or scheduling this host configuration.

## Decisions

- 2026-11-24: Use GPG symmetric encryption in the backup example because it is widely available and avoids embedding passphrases in process arguments by reading from file descriptor 3/stdin.
- 2026-11-24: OneDrive means a configured local mount/sync directory (`ONEDRIVE_DIR`), which the script copies encrypted archives into atomically.
- 2026-11-26: Trusted-proxy callers remain unrestricted for ordinary projects; global retrieval and related-page expansion filter private per-operator profiles because a proxy caller has no database-user identity.
- 2026-12-01: Resolve the upstream merge with its shared `ScopeCaller` filtering and retain both branches' privacy regressions. Preserve the core's case-sensitive private-profile classification in the shared SQL filter. Existing multi-session coverage verifies that shared-page reads and per-actor scope isolation still hold; this merge adds no owner filter to page rows.
- 2026-12-01: The retained MCP regression failed against upstream's `LIKE` prefix filter because `_Profile.notes` disappeared from global results. Use the fork's case-sensitive `GLOB` semantics in upstream's shared filter and cover both bound and spliced SQL paths.
- 2026-12-01: ISC-14 measures preservation of the merged tree; the merge commit's parent links and clean state are checked at finalization, after the evidence record is staged.

## Status

- acceptance: pass 2026-12-01 — the merged index has no unmerged entries, both branches' regression coverage is retained, and the complete workspace test run passed (nextest run `c1deba8a-0acc-428e-89db-51e5c5e30f47`: 8,814 passed, 22 skipped).
- 2026-12-01: Changelog uniqueness and frozen-release checks passed; both branches' MCP test bodies were preserved byte-for-byte; the encrypted-backup integration and 525 shell-hook checks passed. `cargo deny` is not installed, so its optional check is unavailable.
- 2026-12-01: All 87 focused MCP/store/web tests passed, including proxy privacy, case-sensitive project names, related traversal, multi-session isolation, and blank-query authorization. Independent read-only merge review found no issues. The client companion passed formatting, clippy, and 18 tests; the importer passed formatting, clippy, and 130 tests.
- 2026-12-01: Workspace clippy passed with warnings denied. The ISA prose checker reports compound wording in pre-existing ISC-1, ISC-3–ISC-10; new merge criteria are kept atomic.
- 2026-12-01: Upstream's direct/scoped profile-read protections are included; its MCP/web privacy regressions passed alongside the fork's global-read controls.

- acceptance: pass 2026-11-26 — focused MCP/web integration output proves proxy results omit the private profile while root results include it.
- `bash -n docs/examples/backup/ai-memory-snapshot.sh tests/backup_snapshot.sh` passed.
- `shellcheck docs/examples/backup/ai-memory-snapshot.sh tests/backup_snapshot.sh` passed.
- `bash tests/backup_snapshot.sh` passed.
- `cargo test -p ai-memory-cli repo_layout -- --nocapture` passed (5/5 selected tests).
- `git diff --check` passed.
- Acceptance: real local workflow exercised through fake git remote and fake OneDrive sync directory; encrypted archive decrypted byte-for-byte to the local online snapshot; overlap, unsafe-secret, missing-secret, inherited-config, and independent-retention cases passed (2026-11-24).
- Review mitigation: addressed Sourcery comments 1–13 and CodeRabbit's inherited-environment, private-staging, and systemd findings.
- `cargo t -p ai-memory-mcp -p ai-memory-web -p ai-memory-store -E 'test(/non_root_proxy_global_reads_hide_private_profiles|global_web_search_hides_private_profiles_from_proxy_callers|a_trusted_proxy_user_is_not_subject_to_restricted_without_a_db_identity|related_walk/)'` passed (18/18).
- `cargo t` passed (8,544 tests; 116 skipped).
- `cargo clippy --workspace --all-targets -- -D warnings`, `cargo fmt --all -- --check`, `git diff --check`, and `scripts/check-changelog-sections.sh` passed.
- `IsaCheck.ts bar` still reports pre-existing compound criteria ISC-1, ISC-3–ISC-7; the new ISC-8–ISC-10 are atomic.
- Review triage: ordinary restricted-project proxy access is preserved per the existing trust-proxy contract; separate pre-existing web scoped/direct profile paths are deferred in `_bmad-output/implementation-artifacts/deferred-work.md`.
