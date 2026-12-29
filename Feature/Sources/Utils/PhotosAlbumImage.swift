//
//  Created by Eisuke Kusachi
//

import Photos
import UIKit

enum PhotosAlbumImage {

    enum Failure: LocalizedError {
        case accessDenied
        case saveFailed

        var errorDescription: String? {
            switch self {
            case .accessDenied:
                String(localized: "Photo library access was denied.", bundle: .module)
            case .saveFailed:
                String(localized: "Failed to save the image to Photos.", bundle: .module)
            }
        }
    }

    static func save(_ image: UIImage) async throws {
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else {
            throw Failure.accessDenied
        }

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            PHPhotoLibrary.shared().performChanges({
                PHAssetChangeRequest.creationRequestForAsset(from: image)
            }) { success, error in
                if let error {
                    continuation.resume(throwing: error)
                } else if success {
                    continuation.resume()
                } else {
                    continuation.resume(throwing: Failure.saveFailed)
                }
            }
        }
    }
}