import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// PHPickerViewController for videos. Copies the picked file into tmp before returning it,
/// since the provider's file is deleted when the callback returns.
struct VideoPicker: UIViewControllerRepresentable {
    var onPick: (Result<(url: URL, name: String), Error>?) -> Void

    func makeUIViewController(context: Context) -> PHPickerViewController {
        var config = PHPickerConfiguration()
        config.filter = .videos
        config.selectionLimit = 1
        config.preferredAssetRepresentationMode = .current // avoid a lossy transcode by Photos
        let picker = PHPickerViewController(configuration: config)
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: PHPickerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(onPick: onPick) }

    final class Coordinator: NSObject, PHPickerViewControllerDelegate {
        let onPick: (Result<(url: URL, name: String), Error>?) -> Void
        init(onPick: @escaping (Result<(url: URL, name: String), Error>?) -> Void) { self.onPick = onPick }

        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            guard let provider = results.first?.itemProvider else {
                onPick(nil)
                return
            }
            let type = provider.registeredTypeIdentifiers.first { UTType($0)?.conforms(to: .movie) == true } ?? UTType.movie.identifier
            let suggested = provider.suggestedName ?? "Video"
            provider.loadFileRepresentation(forTypeIdentifier: type) { url, error in
                let result: Result<(url: URL, name: String), Error>
                if let url {
                    do {
                        let copy = try FileStorage.copyToImports(url)
                        result = .success((url: copy, name: suggested))
                    } catch {
                        result = .failure(error)
                    }
                } else {
                    result = .failure(error ?? CocoaError(.fileReadUnknown))
                }
                DispatchQueue.main.async { self.onPick(result) }
            }
        }
    }
}

/// "Save to Files" — exports a copy through the system document picker.
struct DocumentExporter: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        UIDocumentPickerViewController(forExporting: [url], asCopy: true)
    }

    func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {}
}
