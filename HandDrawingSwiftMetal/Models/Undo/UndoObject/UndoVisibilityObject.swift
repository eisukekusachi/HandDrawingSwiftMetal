//
//  Created by Eisuke Kusachi
//

import Combine
import TextureLayerView

/// An undo object for reverting layer visibility
final class UndoVisibilityObject: UndoObject {

    let undoTextureId: UndoTextureId? = nil

    let textureLayer: TextureLayerModel

    let deinitSubject = PassthroughSubject<UndoObject, Never>()

    deinit {
        deinitSubject.send(self)
    }

    init(
        layer: TextureLayerModel,
    ) {
        self.textureLayer = layer
    }
}
