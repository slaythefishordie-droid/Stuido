import UIKit
import SwiftUI
import UniformTypeIdentifiers
import os

/// Keep presentation local to the initiating window (including nested sheets).
/// Opening Files never publishes a change to the surrounding SwiftUI list.
@MainActor
final class StudioFilePicker: ObservableObject {
    enum Kind {
        case library, audio, prompts, json, image, backup, attachment

        var types: [UTType] {
            switch self {
            case .library: [.pdf, UTType(filenameExtension: "epub") ?? .data, .movie]
            case .audio: [.audio]
            case .prompts: [.plainText, .commaSeparatedText]
            case .json: [.json]
            case .image: [.image]
            case .backup: [.zip]
            case .attachment: [.pdf, .movie, .data]
            }
        }

        @MainActor func makeController() -> UIDocumentPickerViewController {
            let controller = UIDocumentPickerViewController(forOpeningContentTypes: types, asCopy: false)
            controller.allowsMultipleSelection = self == .audio
            return controller
        }
    }

    fileprivate weak var host: Host?

    func open(_ kind: Kind, receive: @escaping ([URL]) -> Void) {
        host?.open(kind, receive: receive)
    }

    final class Host: UIViewController, UIDocumentPickerDelegate, UIAdaptivePresentationControllerDelegate {
        var preferredKind: Kind?
        private var preparation: Task<Void, Never>?
        private var prepared: UIDocumentPickerViewController?
        private(set) weak var active: UIDocumentPickerViewController?
        private var receive: (([URL]) -> Void)?

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            guard let preferredKind, prepared == nil, active == nil else { return }
            preparation?.cancel()
            preparation = Task { [weak self] in
                do { try await Task.sleep(for: .milliseconds(500)) } catch { return }
                guard let self, viewIfLoaded?.window != nil, active == nil else { return }
                let controller = preferredKind.makeController()
                controller.loadViewIfNeeded()
                prepared = controller
            }
        }

        private func discardPreparation() {
            preparation?.cancel()
            preparation = nil
            prepared = nil
        }

        override func viewDidDisappear(_ animated: Bool) {
            super.viewDidDisappear(animated)
            discardPreparation()
        }

        override func didReceiveMemoryWarning() {
            super.didReceiveMemoryWarning()
            discardPreparation()
        }

        func open(_ kind: Kind, receive: @escaping ([URL]) -> Void) {
            guard active == nil, viewIfLoaded?.window != nil else { return }
            let trace = PerformanceTrace.signposter
            let interval = trace.beginInterval("FilePickerPresentation", id: trace.makeSignpostID())
            let controller = (kind == preferredKind ? prepared : nil) ?? kind.makeController()
            discardPreparation()
            self.receive = receive
            active = controller
            controller.delegate = self
            controller.presentationController?.delegate = self
            present(controller, animated: false) {
                trace.endInterval("FilePickerPresentation", interval)
            }
        }

        private func finish(_ controller: UIViewController, urls: [URL] = []) {
            guard active === controller else { return }
            let action = receive
            receive = nil
            active = nil
            if !urls.isEmpty { action?(urls) }
        }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            finish(controller, urls: urls)
        }

        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            finish(controller)
        }

        func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
            finish(presentationController.presentedViewController)
        }
    }
}

private struct PickerAnchor: UIViewControllerRepresentable {
    let picker: StudioFilePicker
    let prepare: StudioFilePicker.Kind?

    func makeUIViewController(context: Context) -> StudioFilePicker.Host {
        let host = StudioFilePicker.Host()
        host.preferredKind = prepare
        picker.host = host
        return host
    }

    func updateUIViewController(_ host: StudioFilePicker.Host, context: Context) {}
}

extension View {
    func filePickerHost(_ picker: StudioFilePicker, prepare: StudioFilePicker.Kind? = nil) -> some View {
        background(PickerAnchor(picker: picker, prepare: prepare).frame(width: 0, height: 0).allowsHitTesting(false))
    }
}
