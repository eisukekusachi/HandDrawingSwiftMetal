//
//  Created by Eisuke Kusachi
//

import CanvasView

/// Canvas surface that undo/redo operations act on.
@MainActor
protocol UndoCanvasTarget:
    CurrentTextureEditing,
    TextureLayerCanvasUpdating,
    TextureLayerPersisting
{}