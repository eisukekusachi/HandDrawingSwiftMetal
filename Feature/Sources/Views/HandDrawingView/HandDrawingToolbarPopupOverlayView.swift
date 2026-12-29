//
//  Created by Eisuke Kusachi
//

import PaletteEditView
import PopupView
import SwiftUI
import TextureLayerView

/// Layer and palette edit popups; anchor frames are in the popup overlay container coordinate space.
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
            textureLayerPopupViewModel.setTargetFrame(anchorFrames.layerButtonFrameInOverlay)
        }
        .onChange(of: anchorFrames.layerButtonFrameInOverlay) { frame in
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
            setPaletteTargetFrame(anchorFrames.paletteAnchorFrameInOverlay)
        }
        .onChange(of: anchorFrames.paletteAnchorFrameInOverlay) { frame in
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