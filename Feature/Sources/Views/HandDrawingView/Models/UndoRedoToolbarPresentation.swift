//
//  Created by Eisuke Kusachi
//

import Foundation

/// Undo/redo toolbar controls derived from canvas undo state.
struct UndoRedoToolbarPresentation: Sendable {

    let isUndoGrayedOut: Bool
    let isRedoGrayedOut: Bool

    init(
        isUndoEnabled: Bool = true,
        isRedoEnabled: Bool = false
    ) {
        isUndoGrayedOut = !isUndoEnabled
        isRedoGrayedOut = !isRedoEnabled
    }

    @MainActor
    init(buttonState: UndoRedoButtonState) {
        self.init(
            isUndoEnabled: buttonState.isUndoEnabled,
            isRedoEnabled: buttonState.isRedoEnabled
        )
    }
}