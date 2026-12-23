import KnowledgeCore
import UIKit
import UniformTypeIdentifiers
import XCTest
@testable import KnowledgeStudio

@MainActor
final class PickerAndPowerTests: XCTestCase {
    private func waitForPresentation(_ host: StudioFilePicker.Host) async throws {
        let deadline = ContinuousClock.now + .seconds(15)
        while host.presentedViewController?.viewIfLoaded?.window == nil && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(50))
        }
        XCTAssertNotNil(host.presentedViewController?.viewIfLoaded?.window)
    }

    func testPickerRequestsPresentationImmediatelyAndRejectsDuplicateCallbacks() async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        let host = StudioFilePicker.Host()
        window.rootViewController = host
        window.makeKeyAndVisible()
        window.layoutIfNeeded()
        XCTAssertNotNil(host.view.window)
        defer { host.dismiss(animated: false); window.isHidden = true }
        var selections: [[URL]] = []
        host.open(.audio) { selections.append($0) }
        let picker = try XCTUnwrap(host.active)
        XCTAssertTrue(picker.allowsMultipleSelection)
        host.open(.image) { _ in XCTFail("Duplicate tap replaced selection") }
        try await waitForPresentation(host)
        let urls = ["one.mp3", "two.mp3"].map { URL(fileURLWithPath: $0) }
        host.documentPicker(picker, didPickDocumentsAt: urls)
        host.documentPicker(picker, didPickDocumentsAt: urls)
        XCTAssertEqual(selections, [urls])
    }

    func testPickerFiltersAndCancellation() async throws {
        XCTAssertEqual(StudioFilePicker.Kind.prompts.types, [.plainText, .commaSeparatedText])
        XCTAssertEqual(StudioFilePicker.Kind.image.types, [.image])
        XCTAssertTrue(StudioFilePicker.Kind.library.types.contains(.pdf))
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        let host = StudioFilePicker.Host()
        window.rootViewController = host
        window.makeKeyAndVisible()
        window.layoutIfNeeded()
        XCTAssertNotNil(host.view.window)
        defer { host.dismiss(animated: false); window.isHidden = true }
        host.open(.library) { _ in XCTFail("Unexpected selection after cancellation") }
        let picker = try XCTUnwrap(host.active)
        XCTAssertFalse(picker.allowsMultipleSelection)
        try await waitForPresentation(host)
        host.documentPickerWasCancelled(picker)
        host.documentPicker(picker, didPickDocumentsAt: [URL(fileURLWithPath: "unused.pdf")])
    }

    func testCheckpointCostAndInterruptedSessionRecovery() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let history = root.appendingPathComponent("study-time.json")
        let tail = root.appendingPathComponent("study-time-current.json")
        var records = (0..<10000).map {
            StudyInterval(start: Date(timeIntervalSinceReferenceDate: Double($0 * 120)), duration: 30, sourceID: UUID())
        }
        var store = StudyTimeStore(root: root)
        try store.save(records, boundary: false)
        let before = try Data(contentsOf: history)
        for _ in 0..<3 {
            records[9999].duration += 30
            try store.save(records, boundary: false)
        }
        XCTAssertEqual(try Data(contentsOf: history), before)
        let delta = try Data(contentsOf: tail)
        XCTAssertLessThan(delta.count, 256)
        XCTAssertGreaterThan(before.count, 1_000_000)
        var reopened = StudyTimeStore(root: root)
        XCTAssertEqual(try reopened.load(), records)
        try reopened.save(records, boundary: true)
        XCTAssertFalse(FileManager.default.fileExists(atPath: tail.path))
        XCTAssertEqual(try JSONDecoder().decode([StudyInterval].self, from: Data(contentsOf: history)), records)
        records.append(StudyInterval(start: .now, duration: 1, sourceID: nil))
        try reopened.save(records, boundary: false)
        try delta.write(to: tail)
        var stale = StudyTimeStore(root: root)
        XCTAssertEqual(try stale.load(), records)
        try Data("broken".utf8).write(to: tail)
        XCTAssertThrowsError(try stale.load())
        XCTAssertEqual(try JSONDecoder().decode([StudyInterval].self, from: Data(contentsOf: history)), records)
    }
}
