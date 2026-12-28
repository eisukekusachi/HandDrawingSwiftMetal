//
//  Created by Eisuke Kusachi
//

import SwiftUI

@MainActor
struct HandDrawingBottomToolbarSectionView: View {

    @ObservedObject var viewModel: HandDrawingViewModel

    @ObservedObject var anchorFrames: HandDrawingToolbarPopupAnchorFrames

    let actions: HandDrawingToolbarActions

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
            onPaletteItemSelect: actions.onPaletteItemSelect
        )
        .allowsHitTesting(viewModel.allowsToolbarInteraction)
        .background {
            GeometryReader { geometry in
                Color.clear
                    .onPreferenceChange(PaletteAnchorKey.self) { anchor in
                        guard let anchor else { return }
                        let frame = geometry[anchor]
                        guard anchorFrames.paletteAnchorFrame != frame else { return }
                        anchorFrames.paletteAnchorFrame = frame
                    }
            }
        }
    }
}