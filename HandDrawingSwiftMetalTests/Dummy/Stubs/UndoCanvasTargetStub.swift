//
//  Created by Eisuke Kusachi
//

import CanvasView
import MetalKit

@testable import HandDrawingSwiftMetal

@MainActor
final class UndoCanvasTargetStub: UndoCanvasTarget {

    let renderer: MTLRendering

    var currentTexture: MTLTexture?

    init(renderer: MTLRendering) {
        self.renderer = renderer
    }

    func saveTextureToLocal(
        layerId: UUID,
        textureData: Data
    ) async throws {}

    func setCurrentTexture(_ texture: MTLTexture?) throws {}

    func throwIfUnsavedDrawing() throws {}

    func updateCanvasDisplay() {}

    func updateFullCanvas() async throws {}
}