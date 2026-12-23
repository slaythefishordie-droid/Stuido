import Foundation
import KnowledgeCore

/// LoungeLedger can only append or extend its last interval. Keep the original
/// array format at session boundaries. A crash between 30s checkpoints needs
/// only the latest duration for the same interval, never an additive replay.
struct StudyTimeStore {
    private let history: URL
    private let checkpoint: URL
    private var saved: StudyInterval?
    private var pending = false

    init(root: URL) {
        history = root.appendingPathComponent("study-time.json")
        checkpoint = root.appendingPathComponent("study-time-current.json")
    }

    mutating func load() throws -> [StudyInterval] {
        let decoder = JSONDecoder()
        var records: [StudyInterval] = []
        if FileManager.default.fileExists(atPath: history.path) {
            records = try decoder.decode([StudyInterval].self, from: Data(contentsOf: history))
        }
        if FileManager.default.fileExists(atPath: checkpoint.path) {
            let tail = try decoder.decode(StudyInterval.self, from: Data(contentsOf: checkpoint))
            if let index = records.indices.last, records[index].id == tail.id,
                records[index].start == tail.start, records[index].sourceID == tail.sourceID,
                tail.duration > records[index].duration {
                records[index] = tail
                pending = true
            }
        }
        saved = records.last
        return records
    }

    mutating func save(_ records: [StudyInterval], boundary: Bool) throws {
        guard let last = records.last, saved != last || (boundary && pending) else { return }
        if !boundary, saved?.id == last.id {
            try JSONEncoder().encode(last).write(to: checkpoint, options: .atomic)
            pending = true
        } else {
            try FileManager.default.createDirectory(at: history.deletingLastPathComponent(),
                withIntermediateDirectories: true)
            try JSONEncoder().encode(records).write(to: history, options: .atomic)
            if pending { try? FileManager.default.removeItem(at: checkpoint) }
            pending = false
        }
        saved = last
    }
}
