import Automerge
import Foundation
import Testing

// INKHORN: `commitWith()` with nothing pending must not open a transaction. In automerge 0.7.2 an empty
// transaction by an actor that has never written adds that actor to the patch log, then removes it from the
// document. If the actor sorts before the document's other actors, the next merge or
// `applyEncodedChangesWithPatches` panics with `PatchLogMismatch`, and the panic poisons the document's lock.
// Fixed in automerge 0.10.0 (automerge/automerge#1390); this fork keeps the 0.7.2 core.

/// A document written by one actor, and a replica forked from it with an actor that sorts first and has
/// not written. The original then writes again, so the replica has something to merge.
private struct ReplicaPair {
    let original: Document
    let replica: Document
    let text: ObjId
}

private func replicaPair() throws -> ReplicaPair {
    let earlyActor = try #require(ActorId(data: Data(repeating: 0x11, count: 16)))
    let lateActor = try #require(ActorId(data: Data(repeating: 0xEE, count: 16)))
    let original = Document(textEncoding: .utf16)
    original.actor = lateActor
    let text = try original.putObject(obj: .ROOT, key: "text", ty: .Text)
    try original.spliceText(obj: text, start: 0, delete: 0, value: "Hello")
    original.commitWith()
    let replica = original.fork()
    replica.actor = earlyActor
    try original.spliceText(obj: text, start: 5, delete: 0, value: " world")
    original.commitWith()
    return ReplicaPair(original: original, replica: replica, text: text)
}

@Suite("Inkhorn empty commit")
struct InkhornEmptyCommitTests {
    @Test("An empty commit by an actor that has not written, then a merge, works")
    func emptyCommitThenMerge() throws {
        let pair = try replicaPair()
        let (original, replica, text) = (pair.original, pair.replica, pair.text)
        replica.commitWith()
        try replica.merge(other: original)
        #expect(try replica.text(obj: text) == "Hello world")
        // The document is still usable.
        try replica.spliceText(obj: text, start: 0, delete: 0, value: ">")
        replica.commitWith()
        #expect(try replica.text(obj: text) == ">Hello world")
    }

    @Test("An empty commit, then applying changes with patches, works")
    func emptyCommitThenApplyWithPatches() throws {
        let pair = try replicaPair()
        let (original, replica, text) = (pair.original, pair.replica, pair.text)
        replica.commitWith(message: "nothing")
        let patches = try replica
            .applyEncodedChangesWithPatches(encoded: original.encodeChangesSince(heads: replica.heads()))
        #expect(!patches.isEmpty)
        #expect(try replica.text(obj: text) == "Hello world")
    }

    @Test("An empty commit makes no change")
    func emptyCommitMakesNoChange() throws {
        let replica = try replicaPair().replica
        let heads = replica.heads()
        replica.commitWith(message: "nothing")
        #expect(replica.heads() == heads)
    }

    @Test("A commit with pending operations still commits them with its message")
    func commitWithOperations() throws {
        let pair = try replicaPair()
        let (original, replica, text) = (pair.original, pair.replica, pair.text)
        try replica.spliceText(obj: text, start: 0, delete: 0, value: ">")
        replica.commitWith(message: "typed", timestamp: Date(timeIntervalSince1970: 1_000))
        let head = try #require(replica.heads().first)
        let change = try #require(replica.change(hash: head))
        #expect(change.message == "typed")
        try replica.merge(other: original)
        #expect(try replica.text(obj: text) == ">Hello world")
    }
}
