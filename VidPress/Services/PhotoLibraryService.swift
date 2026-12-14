import Photos
import UIKit

/// Saves finished videos to Photos with add-only access.
struct PhotoLibraryService {

    enum SaveError: LocalizedError {
        case denied
        case incompatible
        var errorDescription: String? {
            switch self {
            case .denied: return "VidPress doesn't have permission to add to Photos. You can allow it in Settings › Privacy › Photos."
            case .incompatible: return "Photos can't import this format. Use Share or Save to Files instead."
            }
        }
    }

    func save(videoAt url: URL) async throws {
        guard UIVideoAtPathIsCompatibleWithSavedPhotosAlbum(url.path) else { throw SaveError.incompatible }
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else { throw SaveError.denied }
        try await PHPhotoLibrary.shared().performChanges {
            let request = PHAssetCreationRequest.forAsset()
            let options = PHAssetResourceCreationOptions()
            options.shouldMoveFile = false
            request.addResource(with: .video, fileURL: url, options: options)
        }
    }
}
