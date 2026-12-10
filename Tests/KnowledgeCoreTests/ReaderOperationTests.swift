import Foundation
import XCTest
@testable import KnowledgeCore

final class ReaderOperationTests: XCTestCase {
    func testPageBoundsAndInvalidInput() {
        XCTAssertEqual(ReaderPageNumber.parse(" 12\n", total: 12), 12)
        for value in ["0", "-1", "13", "1.5", "", "999999999999999999999999999"] {
            XCTAssertNil(ReaderPageNumber.parse(value, total: 12))
        }
        XCTAssertNil(ReaderPageNumber.parse("1", total: 0))
    }
    func testMarkUndoConflictAndDurableRecovery() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let repository = try LibraryRepository(url: root.appendingPathComponent("library.sqlite"))
        let source = LibrarySource(kind: .pdf, title: "Reader")
        let mark = LibraryMark(sourceID: source.id, locator: ReadingLocator(kind: "pdf", page: 2), excerpt: "text")
        try repository.update { $0.sources = [source]; $0.marks = [mark] }
        try repository.update { $0.marks[0].note = "Later edit" }
        XCTAssertThrowsError(try repository.update { try $0.undoReaderMark(mark) })
        XCTAssertNil(try repository.read().marks[0].deletedAt)
        let edited = try repository.read().marks[0]
        var card = LibraryCard(type: .word, content: ["word": "linked"])
        card.markIDs = [mark.id]
        try repository.update { $0.cards = [card] }
        XCTAssertThrowsError(try repository.update { try $0.undoReaderMark(edited) })
        try repository.update { $0.cards = []; try $0.undoReaderMark(edited) }
        let reopened = try LibraryRepository(url: root.appendingPathComponent("library.sqlite")).read()
        XCTAssertNotNil(reopened.marks[0].deletedAt)
        XCTAssertEqual(reopened.marks[0].note, "Later edit")
        XCTAssertEqual(reopened.sources, [source])
    }
    func testPreparedPublicationAndInboxOrder() {
        var state = LibraryState()
        let source = LibrarySource(kind: .pdf, title: "Reader")
        state.sources = [source]
        for i in 0..<6 {
            var mark = LibraryMark(sourceID: source.id, locator: ReadingLocator(kind: "pdf", page: 1), createdAt: Date(timeIntervalSince1970: Double(i / 2)))
            if i == 2 { mark.deletedAt = .now }
            if i == 3 { mark.organization = .archived }
            state.marks.append(mark)
        }
        let publication = LibraryPublication(state, previous: LibraryState())
        XCTAssertTrue(publication.sources && publication.marks && publication.changed)
        XCTAssertFalse(publication.cards)
        let expected = state.marks.filter { $0.deletedAt == nil && $0.organization == .inbox }.sorted { $0.createdAt > $1.createdAt }
        XCTAssertEqual(publication.markIndex?.inboxMarks(archived: false), expected)
        XCTAssertEqual(publication.markIndex?.inboxMarks(archived: true).map(\.id), [state.marks[3].id])
        let unchanged = LibraryPublication(state, previous: state)
        XCTAssertFalse(unchanged.changed)
        XCTAssertNil(unchanged.markIndex)
        var next = state
        next.sources[0].lastLocation = ReadingLocator(kind: "pdf", page: 3)
        let position = LibraryPublication(next, previous: state)
        XCTAssertTrue(position.sources)
        XCTAssertFalse(position.marks)
        XCTAssertNil(position.markIndex)
    }
}
