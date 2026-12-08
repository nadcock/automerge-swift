import Automerge
import Foundation
import Testing

// INKHORN: incremental patches (`updateDiffCursor`, `diffIncremental`, `resetDiffCursor`), which the editor binding
// uses to read the marks Automerge gives newly typed text without a cost that grows with the document.

@Suite("Inkhorn incremental patches")
struct InkhornDiffIncrementalTests {
    private func makeDoc(_ initial: String) throws -> (Document, ObjId) {
        let doc = Document(textEncoding: .utf16)
        let text = try doc.putObject(obj: .ROOT, key: "text", ty: .Text)
        try doc.spliceText(obj: text, start: 0, delete: 0, value: initial)
        doc.commitWith()
        return (doc, text)
    }

    @Test("Without a cursor, incremental patches describe the whole document")
    func noCursor() throws {
        let (doc, _) = try makeDoc("Hello")
        let patches = doc.diffIncremental()
        #expect(!patches.isEmpty)
        #expect(doc.diffIncremental().isEmpty)
    }

    @Test("A local splice gives one patch with the marks the new text got, and the cursor moves")
    func localSpliceMarks() throws {
        let (doc, text) = try makeDoc("make bold")
        try doc.mark(obj: text, start: 5, end: 9, expand: .both, name: "bold", value: .Boolean(true))
        doc.commitWith()
        doc.updateDiffCursor()
        try doc.spliceText(obj: text, start: 9, delete: 0, value: "er")
        doc.commitWith()
        let patches = doc.diffIncremental()
        #expect(patches.count == 1)
        guard case let .SpliceText(_, index, value, marks) = patches.first?.action else {
            Issue.record("expected a splice patch, got \(patches)")
            return
        }
        #expect(index == 9 && value == "er")
        #expect(marks["bold"] == .Scalar(.Boolean(true)))
        #expect(doc.diffIncremental().isEmpty)
    }

    @Test("Turning a mark off makes text typed at its boundary unmarked, as the patch says")
    func nullMarkWins() throws {
        let (doc, text) = try makeDoc("0123456789")
        try doc.mark(obj: text, start: 0, end: 10, expand: .both, name: "bold", value: .Boolean(true))
        try doc.mark(obj: text, start: 5, end: 10, expand: .both, name: "bold", value: .Null)
        doc.commitWith()
        doc.updateDiffCursor()
        try doc.spliceText(obj: text, start: 5, delete: 0, value: "X")
        doc.commitWith()
        guard case let .SpliceText(_, _, _, marks) = doc.diffIncremental().first?.action else {
            Issue.record("expected a splice patch")
            return
        }
        let bold = marks["bold"]
        #expect(bold == nil || bold == .Scalar(.Null))
        #expect(try doc.marks(obj: text).map { "\($0.name) \($0.start)-\($0.end)" } == ["bold 0-5"])
    }

    @Test("Merged changes are included, updateDiffCursor skips them, and reset stops recording")
    func mergedAndReset() throws {
        let (doc, text) = try makeDoc("abc")
        doc.updateDiffCursor()
        let other = doc.fork()
        try other.spliceText(obj: text, start: 0, delete: 0, value: "R")
        other.commitWith()
        try doc.merge(other: other)
        #expect(doc.diffIncremental().count == 1)
        try other.spliceText(obj: text, start: 0, delete: 0, value: "S")
        other.commitWith()
        try doc.merge(other: other)
        doc.updateDiffCursor()
        #expect(doc.diffIncremental().isEmpty)
        doc.resetDiffCursor()
        let whole = doc.diffIncremental()
        #expect(whole.contains { patch in
            if case let .SpliceText(_, _, value, _) = patch.action {
                return value.contains("SRabc")
            }
            return false
        })
    }
}
