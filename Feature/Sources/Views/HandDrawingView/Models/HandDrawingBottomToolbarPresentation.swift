//
//  Created by Eisuke Kusachi
//

import Foundation

/// Bottom safe-area toolbar (tool switch, palette slot, undo/redo).
struct HandDrawingBottomToolbarPresentation: Sendable {

    let drawingToolType: DrawingToolType
    let undoRedo: UndoRedoToolbarPresentation

    var drawingToolSymbolName: String {
        drawingToolType == .brush ? "pencil" : "eraser"
    }

    init(
        drawingToolType: DrawingToolType = .brush,
        isUndoEnabled: Bool = true,
        isRedoEnabled: Bool = false
    ) {
        self.drawingToolType = drawingToolType
        undoRedo = UndoRedoToolbarPresentation(
            isUndoEnabled: isUndoEnabled,
            isRedoEnabled: isRedoEnabled
        )
    }

    @MainActor
    init(
        drawingToolType: DrawingToolType,
        undoRedoButtonState: UndoRedoButtonState
    ) {
        self.init(
            drawingToolType: drawingToolType,
            isUndoEnabled: undoRedoButtonState.isUndoEnabled,
            isRedoEnabled: undoRedoButtonState.isRedoEnabled
        )
    }
}