//
//  Created by Eisuke Kusachi
//

import Foundation

struct HandDrawingToolbarActions {
    var onResetTransform: () -> Void = {}
    var onTapLayer: () -> Void = {}
    var onTapClearCanvas: () -> Void = {}
    var onTapSave: () -> Void = {}
    var onTapOpenFiles: () -> Void = {}
    var onToggleDrawingTool: () -> Void = {}
    var onUndo: () -> Void = {}
    var onRedo: () -> Void = {}
    var onPaletteItemSelect: (Int, Bool) -> Void = { _, _ in }
    var onBrushPaletteRemove: () -> Void = {}
    var onBrushPaletteDuplicate: () -> Void = {}
    var onEraserPaletteRemove: () -> Void = {}
    var onEraserPaletteDuplicate: () -> Void = {}
}