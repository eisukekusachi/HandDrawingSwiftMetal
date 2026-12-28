//
//  Created by Eisuke Kusachi
//

import SwiftUI

@MainActor
struct HandDrawingBottomToolbarSectionView: View {

    @ObservedObject var viewModel: HandDrawingViewModel

    let actions: HandDrawingToolbarActions

    let onPaletteAnchorViewLaidOut: (UIView) -> Void

    var body: some View {
        HandDrawingBottomToolbar(
            presentation: .init(
                drawingToolType: viewModel.drawingTool.type,
                undoRedoButtonState: viewModel.undoRedoButtonState
            ),
            brushPalette: viewModel.brushPalette,
            eraserPalette: viewModel.eraserPalette,
            onToggleDrawingTool: actions.onToggleDrawingTool,
            onUndo: actions.onUndo,
            onRedo: actions.onRedo,
            onPaletteItemSelect: actions.onPaletteItemSelect,
            onPaletteAnchorViewLaidOut: onPaletteAnchorViewLaidOut
        )
        .allowsHitTesting(viewModel.allowsToolbarInteraction)
    }
}