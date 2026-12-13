//
//  Created by Eisuke Kusachi
//

import Foundation

/// Writes layer texture bytes to the app’s local texture cache.
@MainActor
protocol TextureLayerPersisting: AnyObject {

    func saveTextureToLocal(
        layerId: UUID,
        textureData: Data
    ) async throws
}