import Foundation

public enum ReaderPageNumber {
    public static func parse(_ text: String, total: Int) -> Int? {
        guard total > 0, let page = Int(text.trimmingCharacters(in: .whitespacesAndNewlines)),
            (1...total).contains(page) else { return nil }
        return page
    }
}
