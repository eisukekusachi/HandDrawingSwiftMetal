//
//  Created by Eisuke Kusachi
//

import Foundation

/// A struct that manages and configures the display of the Undo/Redo buttons
@MainActor
struct UndoRedoButtonState: Sendable {
    let isUndoEnabled: Bool
    let isRedoEnabled: Bool

    init(
        isUndoEnabled: Bool = false,
        isRedoEnabled: Bool = false
    ) {
        self.isUndoEnabled = isUndoEnabled
        self.isRedoEnabled = isRedoEnabled
    }

    init(_ undoManager: UndoManager) {
        self.init(
            isUndoEnabled: undoManager.canUndo,
            isRedoEnabled: undoManager.canRedo
        )
    }
}
