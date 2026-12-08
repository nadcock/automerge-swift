// INKHORN PATCH (not upstream). Public wrappers for block functions that exist in the 0.7.2 FFI
// binary but have no Swift API. Upstream equivalents are proposed in automerge/automerge-swift#249.

/// The error thrown when a block index does not fit the FFI's 32-bit index.
public struct BlockIndexOutOfRangeError: Error, Equatable {
    public init() {}
}

public extension Document {
    /// INKHORN: inserts a block marker into a text object at `index` and returns the block's map object.
    ///
    /// Set the block's `type`, `parents`, `attrs`, and `isEmbed` on the returned map, matching the
    /// shape the Automerge JavaScript API uses.
    func splitBlock(obj: ObjId, index: UInt64) throws -> ObjId {
        guard let index = UInt32(exactly: index) else { throw BlockIndexOutOfRangeError() }
        return try inkhornLockedFFI { try ObjId(bytes: $0.splitBlock(obj: obj.bytes, index: index)) }
    }

    /// INKHORN: removes the block marker at `index` from a text object.
    func joinBlock(obj: ObjId, index: UInt64) throws {
        guard let index = UInt32(exactly: index) else { throw BlockIndexOutOfRangeError() }
        try inkhornLockedFFI { try $0.joinBlock(obj: obj.bytes, index: index) }
    }
}

public extension Document {
    /// INKHORN: starts recording patches from the current state, or moves the start to the current state.
    ///
    /// Use with ``diffIncremental()``. Unlike ``difference(since:)``, whose cost grows with the document, the cost
    /// of incremental patches grows only with the changes made since the cursor.
    func updateDiffCursor() {
        inkhornLockedRead { $0.updateDiffCursor() }
    }

    /// INKHORN: stops recording patches and moves the cursor back to the empty document, so a later
    /// ``diffIncremental()`` describes the whole document. Call this when incremental patches are no longer needed.
    func resetDiffCursor() {
        inkhornLockedRead { $0.resetDiffCursor() }
    }

    /// INKHORN: returns the patches for every change since the diff cursor, local or merged, and moves the cursor
    /// to the current state. Without a cursor (never set, or reset), the patches describe the whole document.
    func diffIncremental() -> [Patch] {
        inkhornLockedRead { $0.diffIncremental() }.map { Patch($0) }
    }
}
