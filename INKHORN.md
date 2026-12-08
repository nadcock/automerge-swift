# Inkhorn fork of automerge-swift

This branch (`inkhorn`) is Inkhorn's fork of automerge-swift, based on the **0.7.2** release (Rust core `automerge` 0.7.2, unchanged). Since `0.7.2-inkhorn.3` it ships its own XCFramework, built from this branch with `scripts/build-xcframework.sh` (pinned toolchain `nightly-2025-11-18`), because it adds FFI functions. Earlier tags used the official 0.7.2 release XCFramework.

## What it adds

- `Document.splitBlock(obj:index:)` and `Document.joinBlock(obj:index:)`: wrappers over block functions already in the 0.7.2 FFI.
- `Cursor.bytes` (public), `Cursor(bytes:)`, `Cursor(string:)`, and `Cursor.stringValue`: persistable cursors, with the string form the Automerge JavaScript API uses. Bytes and strings are validated in Swift, because the 0.7.2 FFI unwraps cursor bytes and would crash on invalid input.
- `Document.updateDiffCursor()`, `Document.diffIncremental()`, and `Document.resetDiffCursor()` (from `0.7.2-inkhorn.3`): thin FFI wrappers over the Rust core's `update_diff_cursor`, `diff_incremental`, and `reset_diff_cursor`. `difference(since:)` costs time in proportion to the document; incremental patches cost time in proportion to the change. Inkhorn's editor binding uses them to read the marks Automerge gives typed text (about 0.002 ms instead of 5 ms on a 10,000-word document, and 21 ms on 50,000 words).
- `scripts/build-xcframework.sh` generates the Swift bindings with `--no-format`, so the committed file stays in upstream's shape when SwiftFormat is installed.
- Tests: `InkhornCursorEncodingTests`, `InkhornRegressionTests`, and `InkhornDiffIncrementalTests`.
- Cherry-picked from upstream `main`: cd2b9b7 (pins actors in `testMarkPatches`, which fails at random on 0.7.2).

All changes are marked `INKHORN` in the source.

## Releases

Tags are `0.7.2-inkhorn.N`. Inkhorn pins an exact tag. From `0.7.2-inkhorn.3`, each tag's GitHub release carries `automergeFFI.xcframework.zip`, and `Package.swift` points at it with its SHA-256 checksum. To rebuild: `./scripts/build-xcframework.sh`, then `./scripts/compress-framework.sh`, with rustup's proxies first on `PATH`.

## Upstream

The equivalent upstream work is automerge/automerge-swift#249 (blocks and spans), #250 (load with text encoding), plus cursor persistence. The fork is dropped once upstream releases equivalents.
