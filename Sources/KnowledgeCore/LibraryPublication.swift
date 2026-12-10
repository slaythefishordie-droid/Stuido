import Foundation

/// Built away from the UI actor against its observed revision. Only apply while
/// that revision is still current; otherwise read and prepare a fresh snapshot.
public struct LibraryPublication: Sendable {
    public let state: LibraryState
    public let changed: Bool
    public let sources, marks, cards, projects, relations, pending, reviews: Bool
    public let markIndex: LibraryMarkIndex?
    public init(_ state: LibraryState, previous: LibraryState) {
        self.state = state
        changed = state != previous
        sources = state.sources != previous.sources
        marks = state.marks != previous.marks
        cards = state.cards != previous.cards
        projects = state.projects != previous.projects
        relations = state.relations != previous.relations
        pending = state.pending != previous.pending
        reviews = state.reviewRecords != previous.reviewRecords
        markIndex = marks ? LibraryMarkIndex(state.marks) : nil
    }
}

extension LibraryState {
    /// Undo a mark created in this session. Keep it in trash for recovery and
    /// leave the current reading position alone. Never undo somebody else's edit.
    public mutating func undoReaderMark(_ expected: LibraryMark, at date: Date = .now) throws {
        guard let index = marks.firstIndex(where: { $0.id == expected.id }),
            marks[index] == expected, expected.deletedAt == nil else {
            throw LibraryError.invalid("该标记已修改或移除，无法撤回。")
        }
        guard !cards.contains(where: { $0.markIDs.contains(expected.id) }) else {
            throw LibraryError.invalid("该标记已关联卡片，请先处理卡片关联。")
        }
        marks[index].deletedAt = date
    }
}
