//
//  Created by Eisuke Kusachi
//

import PaletteEditView
import PopupView
import SwiftUI
import TextureLayerView

/// Layer and palette edit popups only; anchor frames come from `HandDrawingToolbarLayoutView`.
@MainActor
struct HandDrawingToolbarPopupOverlayView: View {

    @ObservedObject var anchorFrames: HandDrawingToolbarPopupAnchorFrames

    @ObservedObject var textureLayerPopupViewModel: PopupViewModel
    @ObservedObject var colorPaletteEditPopupViewModel: PopupViewModel
    @ObservedObject var alphaPaletteEditPopupViewModel: PopupViewModel

    let colorPaletteEditViewModel: ColorPaletteEditViewModel
    let alphaPaletteEditViewModel: AlphaPaletteEditViewModel
    let textureLayerView: TextureLayerView

    let actions: HandDrawingToolbarActions

    var body: some View {
        ZStack {
            textureLayerPopup
                .allowsHitTesting(!textureLayerPopupViewModel.isHidden)

            paletteEditPopups
                .allowsHitTesting(
                    !colorPaletteEditPopupViewModel.isHidden ||
                    !alphaPaletteEditPopupViewModel.isHidden
                )
        }
    }

    private var textureLayerPopup: some View {
        PopupView(
            textureLayerPopupViewModel,
            placement: .belowAnchor,
            content: {
                textureLayerView
                    .frame(height: 315)
            }
        )
        .onAppear {
            textureLayerPopupViewModel.setTargetFrame(anchorFrames.layerButtonFrame)
        }
        .onChange(of: anchorFrames.layerButtonFrame) { frame in
            textureLayerPopupViewModel.setTargetFrame(frame)
        }
    }

    private var paletteEditPopups: some View {
        ZStack {
            PopupView(
                colorPaletteEditPopupViewModel,
                placement: .aboveAnchor,
                content: {
                    ColorPaletteEditView(
                        viewModel: colorPaletteEditViewModel,
                        onRemove: actions.onBrushPaletteRemove,
                        onDuplicate: actions.onBrushPaletteDuplicate
                    )
                },
                onClose: {
                    colorPaletteEditPopupViewModel.hide()
                }
            )

            PopupView(
                alphaPaletteEditPopupViewModel,
                placement: .aboveAnchor,
                content: {
                    AlphaPaletteEditView(
                        viewModel: alphaPaletteEditViewModel,
                        onRemove: actions.onEraserPaletteRemove,
                        onDuplicate: actions.onEraserPaletteDuplicate
                    )
                },
                onClose: {
                    alphaPaletteEditPopupViewModel.hide()
                }
            )
        }
        .onAppear {
            setPaletteTargetFrame(anchorFrames.paletteAnchorFrame)
        }
        .onChange(of: anchorFrames.paletteAnchorFrame) { frame in
            setPaletteTargetFrame(frame)
        }
    }

    private func setPaletteTargetFrame(_ frame: CGRect) {
        [
            colorPaletteEditPopupViewModel,
            alphaPaletteEditPopupViewModel,
        ]
        .forEach { $0.setTargetFrame(frame) }
    }
}