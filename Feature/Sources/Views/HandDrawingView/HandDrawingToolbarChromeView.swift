//
//  Created by Eisuke Kusachi
//

import PaletteEditView
import PaletteView
import PopupView
import SwiftUI
import TextureLayerView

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

@MainActor
struct HandDrawingToolbarChromeView: View {

    @ObservedObject var viewModel: HandDrawingViewModel

    @ObservedObject var textureLayerPopupViewModel: PopupViewModel
    @ObservedObject var colorPaletteEditPopupViewModel: PopupViewModel
    @ObservedObject var alphaPaletteEditPopupViewModel: PopupViewModel

    let colorPaletteEditViewModel: ColorPaletteEditViewModel
    let alphaPaletteEditViewModel: AlphaPaletteEditViewModel
    let textureLayerView: TextureLayerView

    let actions: HandDrawingToolbarActions

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                VStack(spacing: 0) {
                    topToolbar
                    Spacer(minLength: 0)
                        .allowsHitTesting(false)
                    bottomToolbar
                }
                .allowsHitTesting(viewModel.allowsToolbarInteraction)

                overlayPreferenceValue(PaletteAnchorKey.self) { anchor in
                    if let anchor {
                        paletteEditView(targetAnchorFrame: geometry[anchor])
                            .allowsHitTesting(
                                !colorPaletteEditPopupViewModel.isHidden ||
                                !alphaPaletteEditPopupViewModel.isHidden
                            )
                    }
                }

                overlayPreferenceValue(TextureLayerAnchorKey.self) { anchor in
                    if let anchor {
                        textureLayerPopup(targetAnchorFrame: geometry[anchor])
                            .allowsHitTesting(!textureLayerPopupViewModel.isHidden)
                    }
                }
            }
        }
    }

    private var topToolbar: some View {
        HandDrawingTopToolbar(
            buttons: [
                AnyView(
                    HandDrawingTopToolbarResetZoomButton(
                        resetZoom: viewModel.resetZoomToolbarPresentation,
                        action: actions.onResetTransform
                    )
                ),
                AnyView(
                    IconButton(
                        systemImage: "square.and.arrow.down",
                        action: actions.onTapSave
                    )
                ),
                AnyView(
                    IconButton(
                        systemImage: "folder",
                        isGrayedOut: !(viewModel.isFileListReady && viewModel.hasSavedFiles),
                        action: actions.onTapOpenFiles
                    )
                ),
                AnyView(
                    IconButton(
                        systemImage: "trash",
                        isGrayedOut: viewModel.isShowingActivityIndicator,
                        enabledColor: Color(.destructiveControlLabel),
                        action: actions.onTapClearCanvas
                    )
                ),
                AnyView(
                    IconButton(
                        systemImage: "square.3.layers.3d",
                        action: actions.onTapLayer
                    )
                    .textureLayerPopupAnchor()
                ),
            ]
        )
    }

    private var bottomToolbar: some View {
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
    }

    /// Layer list popup, positioned below the layer button.
    @ViewBuilder
    private func textureLayerPopup(targetAnchorFrame: CGRect) -> some View {
        PopupView(
            textureLayerPopupViewModel,
            placement: .belowAnchor,
            content: {
                textureLayerView
                    .frame(height: 315)
            }
        )
        .onAppear {
            let frame = targetAnchorFrame
            Task { @MainActor in
                textureLayerPopupViewModel.setTargetFrame(frame)
            }
        }
        .onChange(of: targetAnchorFrame) { newTargetAnchorFrame in
            Task { @MainActor in
                textureLayerPopupViewModel.setTargetFrame(newTargetAnchorFrame)
            }
        }
    }

    /// Palette edit popups, positioned from the palette's anchor frame.
    @ViewBuilder
    private func paletteEditView(targetAnchorFrame: CGRect) -> some View {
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
            let frame = targetAnchorFrame
            Task { @MainActor in
                setTargetAnchorFrame(frame)
            }
        }
        .onChange(of: targetAnchorFrame) { newTargetAnchorFrame in
            Task { @MainActor in
                setTargetAnchorFrame(newTargetAnchorFrame)
            }
        }
    }

    /// Updates both palette-edit popups to follow the same anchor frame.
    private func setTargetAnchorFrame(_ frame: CGRect) {
        [
            colorPaletteEditPopupViewModel,
            alphaPaletteEditPopupViewModel,
        ]
        .forEach { $0.setTargetFrame(frame) }
    }
}