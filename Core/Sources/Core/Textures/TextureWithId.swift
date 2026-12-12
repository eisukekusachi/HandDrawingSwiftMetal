//
//  Created by Eisuke Kusachi
//

import Foundation

@preconcurrency import MetalKit

/// An `MTLTexture` instance with the storage key.
public struct TextureWithId {

    public let texture: MTLTexture
    public let id: UUID

    public init(texture: MTLTexture, id: UUID) {
        self.texture = texture
        self.id = id
    }
}
