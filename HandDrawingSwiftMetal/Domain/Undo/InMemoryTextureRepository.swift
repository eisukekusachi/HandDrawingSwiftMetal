//
//  Created by Eisuke Kusachi
//

import Core
import MetalKit

/// In-memory GPU textures.
extension InMemoryTextureRepository {
    @MainActor
    public static let shared: MTLTextureRepositoryProtocol = InMemoryTextureRepository(
        textures: [:]
    )
}
