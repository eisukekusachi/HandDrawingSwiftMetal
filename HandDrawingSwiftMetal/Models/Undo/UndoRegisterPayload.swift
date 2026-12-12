//
//  Created by Eisuke Kusachi
//

import Core

/// Data passed to `UndoCanvasCoordinator` when registering an undo action.
struct UndoRegisterPayload {

    let pair: UndoRedoObjectPair

    /// In-memory layer texture for undo. Used for add/remove layer.
    let textureWithId: TextureWithId?

    init(
        pair: UndoRedoObjectPair,
        textureWithId: TextureWithId? = nil
    ) {
        self.pair = pair
        self.textureWithId = textureWithId
    }
}
