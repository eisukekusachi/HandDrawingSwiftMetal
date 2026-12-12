//
//  Created by Eisuke Kusachi
//

@preconcurrency import MetalKit

/// Read and replace the layer texture used for drawing.
@MainActor
public protocol CurrentTextureEditing: AnyObject {

    var renderer: MTLRendering { get }

    var currentTexture: MTLTexture? { get }

    func setCurrentTexture(_ texture: MTLTexture?) throws
}
