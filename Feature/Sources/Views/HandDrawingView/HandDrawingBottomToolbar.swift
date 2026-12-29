//
//  Created by Eisuke Kusachi
//

import PaletteView
import SwiftUI
import UIKit

struct HandDrawingBottomToolbar: View {

    private let presentation: HandDrawingBottomToolbarPresentation

    @ObservedObject private var brushPalette: BrushPalette
    @ObservedObject private var eraserPalette: EraserPalette

    private let onToggleDrawingTool: () -> Void
    private let onUndo: () -> Void
    private let onRedo: () -> Void
    private let onPaletteItemSelect: (Int, Bool) -> Void
    private let onPaletteAnchorViewLaidOut: (UIView) -> Void

    init(
        presentation: HandDrawingBottomToolbarPresentation,
        brushPalette: BrushPalette,
        eraserPalette: EraserPalette,
        onToggleDrawingTool: @escaping () -> Void = {},
        onUndo: @escaping () -> Void = {},
        onRedo: @escaping () -> Void = {},
        onPaletteItemSelect: @escaping (Int, Bool) -> Void = { _, _ in },
        onPaletteAnchorViewLaidOut: @escaping (UIView) -> Void = { _ in }
    ) {
        self.presentation = presentation
        self._brushPalette = ObservedObject(wrappedValue: brushPalette)
        self._eraserPalette = ObservedObject(wrappedValue: eraserPalette)
        self.onToggleDrawingTool = onToggleDrawingTool
        self.onUndo = onUndo
        self.onRedo = onRedo
        self.onPaletteItemSelect = onPaletteItemSelect
        self.onPaletteAnchorViewLaidOut = onPaletteAnchorViewLaidOut
    }

    var body: some View {
        HStack(spacing: 8) {
            IconButton(
                systemImage: presentation.drawingToolSymbolName,
                action: onToggleDrawingTool
            )
            .padding(.leading, 8)

            ZStack {
                if presentation.drawingToolType == .brush {
                    ColorPaletteView(palette: brushPalette) { index, didReselect in
                        onPaletteItemSelect(index, didReselect)
                    }
                } else {
                    AlphaPaletteView(palette: eraserPalette) { index, didReselect in
                        onPaletteItemSelect(index, didReselect)
                    }
                }
            }
            .background {
                ToolbarPopupAnchorReporter(onLayout: onPaletteAnchorViewLaidOut)
            }
            .frame(maxWidth: .infinity)

            HStack(spacing: 0) {
                IconButton(
                    systemImage: "arrow.uturn.backward.square",
                    isGrayedOut: presentation.undoRedo.isUndoGrayedOut,
                    action: onUndo
                )

                IconButton(
                    systemImage: "arrow.uturn.forward.square",
                    isGrayedOut: presentation.undoRedo.isRedoGrayedOut,
                    action: onRedo
                )
            }
            .frame(width: 96, height: 44)
            .background(Color.white.opacity(0.01))
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity)
        .background(Color.white.opacity(0.8))
        .contentShape(Rectangle())
    }
}

#Preview("brush") {
    HandDrawingBottomToolbar(
        presentation: .init(
            drawingToolType: .brush,
            isUndoEnabled: false,
            isRedoEnabled: true
        ),
        brushPalette: BrushPalette(),
        eraserPalette: EraserPalette()
    )
}

#Preview("eraser") {
    HandDrawingBottomToolbar(
        presentation: .init(
            drawingToolType: .eraser,
            isUndoEnabled: false,
            isRedoEnabled: true
        ),
        brushPalette: BrushPalette(),
        eraserPalette: EraserPalette()
    )
}