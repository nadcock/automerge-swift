# Inkhorn fork of automerge-swift

This branch (`inkhorn`) is Inkhorn's fork of automerge-swift, based on the **0.7.2** release (Rust core `automerge` 0.7.2, unchanged). Since `0.7.2-inkhorn.3` it ships its own XCFramework, built from this branch with `scripts/build-xcframework.sh` (pinned toolchain `nightly-2025-11-18`), because it adds FFI functions. From `0.7.2-inkhorn.4` GitHub Actions builds it (see Releases). Earlier tags used the official 0.7.2 release XCFramework.

## What it adds

- `Document.splitBlock(obj:index:)` and `Document.joinBlock(obj:index:)`: wrappers over block functions already in the 0.7.2 FFI.
- `Cursor.bytes` (public), `Cursor(bytes:)`, `Cursor(string:)`, and `Cursor.stringValue`: persistable cursors, with the string form the Automerge JavaScript API uses. Bytes and strings are validated in Swift, because the 0.7.2 FFI unwraps cursor bytes and would crash on invalid input.
- `Document.updateDiffCursor()`, `Document.diffIncremental()`, and `Document.resetDiffCursor()` (from `0.7.2-inkhorn.3`): thin FFI wrappers over the Rust core's `update_diff_cursor`, `diff_incremental`, and `reset_diff_cursor`. `difference(since:)` costs time in proportion to the document; incremental patches cost time in proportion to the change. Inkhorn's editor binding uses them to read the marks Automerge gives typed text (about 0.002 ms instead of 5 ms on a 10,000-word document, and 21 ms on 50,000 words).
- `scripts/build-xcframework.sh` generates the Swift bindings with `--no-format`, so the committed file stays in upstream's shape when SwiftFormat is installed.
- Workflows `inkhorn-xcframework.yml` and `inkhorn-release-verify.yml`, and `scripts/inkhorn-release-package.sh` (see Releases).
- `Document.commitWith()` commits nothing when no operations are pending (from `0.7.2-inkhorn.5`, in `rust/src/doc.rs`). In the 0.7.2 core an empty commit by an actor that has not yet written to the document breaks the next merge or `applyEncodedChangesWithPatches` with a `PatchLogMismatch` panic when that actor sorts before the document's other actors, and the panic poisons the document. Fixed upstream in automerge 0.10.0 (automerge/automerge#1390). A failed operation that leaves an empty transaction open can still reach the same core bug; only a newer core fixes that.
- Tests: `InkhornCursorEncodingTests`, `InkhornRegressionTests`, `InkhornDiffIncrementalTests`, and `InkhornEmptyCommitTests`.
- Cherry-picked from upstream `main`: cd2b9b7 (pins actors in `testMarkPatches`, which fails at random on 0.7.2).

All changes are marked `INKHORN` in the source.

## Releases

Tags are `0.7.2-inkhorn.N`. Inkhorn pins an exact tag. From `0.7.2-inkhorn.3`, each tag's GitHub release carries `automergeFFI.xcframework.zip`, and `Package.swift` points at it with its SHA-256 checksum.

From `0.7.2-inkhorn.4`, GitHub Actions builds the XCFramework, never a developer machine:

1. Push a build tag on the commit to release: `git tag xcframework-0.7.2-inkhorn.N` and `git push origin xcframework-0.7.2-inkhorn.N`. The workflow `inkhorn-xcframework.yml` builds with `scripts/build-xcframework.sh` on the pinned toolchain, fails if the generated bindings differ from the committed ones, runs the tests against the new XCFramework, and creates a draft release with the zip. The release notes name the commit it was built from and the SHA-256.
2. On the `inkhorn` branch, run `scripts/inkhorn-release-package.sh 0.7.2-inkhorn.N <SHA-256>` and commit `Package.swift` (with any `INKHORN.md` or `README.md` change). Nothing else may change.
3. Publish the draft at that commit: `gh release edit 0.7.2-inkhorn.N --target <commit> --draft=false`. That creates the tag.
4. `inkhorn-release-verify.yml` runs on publish. It fails if `Package.swift` does not point at this release's asset, if the asset's SHA-256 differs, if anyone but the workflow uploaded it, or if files other than `Package.swift`, `INKHORN.md`, and `README.md` changed since the build commit. Then it runs the tests against the released XCFramework. Inkhorn pins the tag only after this passes.

A tag `xcframework-dryrun-<anything>` runs the build and tests and keeps the zip as a workflow artifact, without a release.

GitHub sometimes cancels a queued macOS job because no hosted runner picked it up ("The job was not acquired by Runner of type hosted even after multiple attempts"). `inkhorn-capacity-retry.yml` reruns such jobs of the two workflows above with `scripts/inkhorn-rerun-capacity-cancelled.sh`: only jobs cancelled before any step with that annotation, only when nothing else in the run failed, and at most 3 times per job, after which it fails and leaves the run for Nick (Nick, 2026-12-10). It runs because `inkhorn` is the repository's default branch (`workflow_run` workflows run only from the default branch). `scripts/inkhorn-test-rerun-capacity-cancelled.sh` tests it with a fake GitHub CLI. Never a self-hosted runner for this repository: it is public.

To build locally (only to debug the build): `./scripts/build-xcframework.sh`, then `./scripts/compress-framework.sh`, with rustup's proxies first on `PATH`.

## Upstream

`inkhorn` is this repository's default branch (since 2026-12-10, approved by Nick, so that `inkhorn-capacity-retry.yml` runs). `main` is an unmodified mirror of upstream's `main`: nothing is committed to it and no pull request targets it. Nothing else in the repository's settings changed.

The equivalent upstream work is automerge/automerge-swift#249 (blocks and spans), #250 (load with text encoding), plus cursor persistence. The fork is dropped once upstream releases equivalents.
