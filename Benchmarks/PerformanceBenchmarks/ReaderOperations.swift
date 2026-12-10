import Foundation
import KnowledgeCore

func readerOperationsBenchmark() throws {
    var output: [[String: Any]] = []
    for size in [100, 2_000, 10_000] {
        var state = fixture(cards: size)
        for i in state.marks.indices {
            state.marks[i].createdAt = Date(timeIntervalSince1970: Double(i % 997))
            if i % 5 == 0 { state.marks[i].deletedAt = .distantPast }
            else if i % 3 == 0 { state.marks[i].organization = .archived }
        }
        let index = LibraryMarkIndex(state.marks)
        func old() -> [LibraryMark] {
            state.marks.filter { $0.deletedAt == nil && $0.organization == .inbox }
                .sorted { $0.createdAt > $1.createdAt }
        }
        precondition(old() == index.inboxMarks(archived: false))
        let before: [String: Any], after: [String: Any]
        if CommandLine.arguments.contains("--reverse") {
            after = measure { index.inboxMarks(archived: false).count }
            before = measure { old().count }
        } else {
            before = measure { old().count }
            after = measure { index.inboxMarks(archived: false).count }
        }
        var edited = state
        edited.marks[1].organization = .archived
        output.append(["cards": size, "marks": state.marks.count, "before": before, "after": after,
            "index_build": measure { LibraryMarkIndex(state.marks).inboxMarks(archived: false).count },
            "publication_preparation": measure { LibraryPublication(edited, previous: state).state.marks.count }])
    }
    print(String(decoding: try JSONSerialization.data(withJSONObject: ["scope": "Inbox projection only; not iPad latency, I/O or energy. Preparation is moved off the UI actor, not eliminated.", "datasets": output], options: [.prettyPrinted, .sortedKeys]), as: UTF8.self))
}
