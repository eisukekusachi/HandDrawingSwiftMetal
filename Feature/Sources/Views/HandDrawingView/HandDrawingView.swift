//
//  Created by Eisuke Kusachi
//

import CanvasView
import Combine
import FileView
import PaletteEditView
import PaletteView
import PopupView
import SwiftUI
import TextureLayerView

public struct HandDrawingView: View {

    private let projectConfiguration: ProjectConfiguration

    @StateObject private var viewModel: HandDrawingViewModel

    @MainActor
    public init() {
        self.init(projectConfiguration: .default)
    }

    @MainActor
    public init(projectConfiguration: ProjectConfiguration) {
        self.projectConfiguration = projectConfiguration
        _viewModel = StateObject(
            wrappedValue: HandDrawingViewModel(
                dependencies: .init(),
                fileSuffix: projectConfiguration.fileSuffix,
                thumbnailFileName: projectConfiguration.thumbnailFileName
            )
        )
    }

    @StateObject private var colorPaletteEditPopupViewModel = PopupViewModel()
    @StateObject private var alphaPaletteEditPopupViewModel = PopupViewModel()
    @StateObject private var textureLayerPopupViewModel = PopupViewModel()

    @State private var isShowingActivityIndicator: Bool = false
    @State private var isFileListReady: Bool = false
    @State private var isShowingClearCanvasConfirmation = false
    @State private var toastMessage: ToastMessage?
    @State private var errorMessage: String?

    public var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .bottomLeading) {
                HandDrawingViewRepresentable(
                    viewModel: viewModel,
                    projectConfiguration: projectConfiguration
                )
                .ignoresSafeArea()

                ZStack(alignment: .bottomLeading) {
                    BrushVerticalDiameterSlider(
                        brushDiameter: viewModel.brushDiameterBinding,
                        currentTool: viewModel.drawingTool.type
                    )

                    EraserVerticalDiameterSlider(
                        eraserDiameter: viewModel.eraserDiameterBinding,
                        currentTool: viewModel.drawingTool.type
                    )
                }
                .frame(width: 44)
                .frame(maxHeight: .infinity, alignment: .bottomLeading)
            }
            .safeAreaInset(edge: .top, spacing: 0) {
                HandDrawingTopToolbar(
                    buttons: [
                        AnyView(
                            HandDrawingTopToolbarResetZoomButton(
                                resetZoom: viewModel.resetZoomToolbarPresentation,
                                action: { viewModel.onTapResetCanvasTransform() }
                            )
                        ),
                        AnyView(
                            IconButton(
                                systemImage: "square.and.arrow.down",
                                action: { viewModel.onTapSave() }
                            )
                        ),
                        AnyView(
                            IconButton(
                                systemImage: "photo",
                                action: { viewModel.onTapExportImageToPhotos() }
                            )
                        ),
                        AnyView(
                            IconButton(
                                systemImage: "folder",
                                isGrayedOut: !(isFileListReady && viewModel.hasSavedFiles),
                                action: { openFileView() }
                            )
                        ),
                        AnyView(
                            IconButton(
                                systemImage: "trash",
                                enabledColor: Color(.destructiveControlLabel),
                                action: { isShowingClearCanvasConfirmation = true }
                            )
                        ),
                        AnyView(
                            IconButton(
                                systemImage: "square.3.layers.3d",
                                action: { toggleTextureLayerPopup() }
                            )
                            .anchorPreference(
                                key: TextureLayerAnchorKey.self,
                                value: .bounds,
                                transform: { $0 }
                            )
                        ),
                    ]
                )
                .allowsHitTesting(viewModel.allowsToolbarInteraction)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                HandDrawingBottomToolbar(
                    presentation: .init(
                        drawingToolType: viewModel.drawingTool.type,
                        undoRedoButtonState: viewModel.undoRedoButtonState
                    ),
                    brushPalette: viewModel.brushPalette,
                    eraserPalette: viewModel.eraserPalette,
                    onToggleDrawingTool: {
                        let wasPaletteEditPopupVisible =
                            !colorPaletteEditPopupViewModel.isHidden ||
                            !alphaPaletteEditPopupViewModel.isHidden
                        viewModel.toggleDrawingTool()
                        updatePalettePopupOnToolSwitch(wasVisible: wasPaletteEditPopupVisible)
                    },
                    onUndo: { viewModel.onTapUndo() },
                    onRedo: { viewModel.onTapRedo() },
                    onPaletteItemSelect: { index, didReselect in
                        onBottomToolbarPaletteItemSelect(index: index, didReselect: didReselect)
                    }
                )
                .allowsHitTesting(viewModel.allowsToolbarInteraction)
            }
            .overlayPreferenceValue(PaletteAnchorKey.self) { anchor in
                if let anchor {
                    paletteEditView(targetAnchorFrame: geometry[anchor])
                        .allowsHitTesting(
                            !colorPaletteEditPopupViewModel.isHidden ||
                            !alphaPaletteEditPopupViewModel.isHidden
                        )
                }
            }
            .overlayPreferenceValue(TextureLayerAnchorKey.self) { anchor in
                if let anchor {
                    textureLayerPopup(targetAnchorFrame: geometry[anchor])
                        .allowsHitTesting(!textureLayerPopupViewModel.isHidden)
                }
            }
        }
        .overlay(alignment: .bottom) {
            if let toastMessage {
                Toast(
                    message: toastMessage,
                    onDismiss: {
                        self.toastMessage = nil
                    }
                )
                .id(toastMessage.id)
                .padding(.horizontal, 36)
                .padding(.bottom, 8)
            }
        }
        .overlay {
            if isShowingActivityIndicator {
                ActivityIndicatorView()
            }
        }
        .task {
            await viewModel.setupFileListFromDocumentsDirectory()
            isFileListReady = true
        }
        .sheet(isPresented: $viewModel.isShowingFileView) {
            FileView(
                fileList: viewModel.fileList,
                eventHandler: FileViewEventHandler(
                    onTapCreate: {
                        viewModel.onTapCreate()
                    },
                    onTapRename: { index, newName in
                        viewModel.onTapRename(index, newName)
                    },
                    onTapDelete: { index in
                        viewModel.onTapDeleteFile(index)
                    },
                    onSelectItem: { index in
                        viewModel.onSelectFile(at: index)
                    }
                ),
                currentOpenProjectTitle: viewModel.currentProjectName
            )
            .overlay {
                if isShowingActivityIndicator {
                    ActivityIndicatorView()
                }
            }
        }
        .onReceive(viewModel.requestingShowActivityIndicator) { isShown in
            isShowingActivityIndicator = isShown
        }
        .onReceive(viewModel.requestingShowToast) { message in
            toastMessage = message
        }
        .onReceive(viewModel.requestingShowAlert) { message in
            errorMessage = message
        }
        .alert(
            String(localized: "Error"),
            isPresented: Binding(
                get: { errorMessage != nil },
                set: { if !$0 { errorMessage = nil } }
            )
        ) {
            Button(String(localized: "OK"), role: .cancel) {
                errorMessage = nil
            }
        } message: {
            Text(errorMessage ?? "")
        }
        .confirmationDialog(
            FileViewStrings().resetCanvasTitle,
            isPresented: $isShowingClearCanvasConfirmation,
            titleVisibility: .visible
        ) {
            Button(FileViewStrings().clear, role: .destructive) {
                viewModel.onTapClearCanvas()
            }
            Button(FileViewStrings().cancel, role: .cancel) {}
        } message: {
            Text(FileViewStrings().resetCanvasMessage)
        }
    }
}

private extension HandDrawingView {
    func openFileView() {
        textureLayerPopupViewModel.hide()
        Task {
            await viewModel.setupFileListFromDocumentsDirectory()
            viewModel.isShowingFileView = true
        }
    }

    func onBottomToolbarPaletteItemSelect(index: Int, didReselect: Bool) {
        switch viewModel.drawingTool.type {
        case .brush:
            if didReselect {
                if colorPaletteEditPopupViewModel.isHidden {
                    showColorPalettePopup(selectedIndex: index)
                } else {
                    colorPaletteEditPopupViewModel.hide()
                }
            } else {
                viewModel.updateBrushColor()
            }
        case .eraser:
            if didReselect {
                if alphaPaletteEditPopupViewModel.isHidden {
                    showAlphaPalettePopup(selectedIndex: index)
                } else {
                    alphaPaletteEditPopupViewModel.hide()
                }
            } else {
                viewModel.updateEraserAlpha()
            }
        }
    }

    /// Layer list popup, positioned below the layer button.
    @ViewBuilder
    func textureLayerPopup(
        targetAnchorFrame: CGRect
    ) -> some View {
        PopupView(
            textureLayerPopupViewModel,
            placement: .belowAnchor,
            content: {
                TextureLayerView(
                    textureLayers: viewModel.undoableTextureLayers,
                    onClose: {
                        textureLayerPopupViewModel.hide()
                    },
                    onError: { error in
                        viewModel.showError(error)
                    }
                )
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
    func paletteEditView(
        targetAnchorFrame: CGRect
    ) -> some View {
        ZStack {
            PopupView(
                colorPaletteEditPopupViewModel,
                placement: .aboveAnchor,
                content: {
                    ColorPaletteEditView(
                        viewModel: viewModel.colorPaletteEditViewModel,
                        onRemove: {
                            viewModel.brushPalette.removeSelected()
                            viewModel.updateBrushColor()
                        },
                        onDuplicate: {
                            viewModel.brushPalette.duplicateSelected()
                        }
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
                        viewModel: viewModel.alphaPaletteEditViewModel,
                        onRemove: {
                            viewModel.eraserPalette.removeSelected()
                            viewModel.updateEraserAlpha()
                        },
                        onDuplicate: {
                            viewModel.eraserPalette.duplicateSelected()
                        }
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
    func setTargetAnchorFrame(_ frame: CGRect) {
        [
            colorPaletteEditPopupViewModel,
            alphaPaletteEditPopupViewModel
        ]
        .forEach { $0.setTargetFrame(frame) }
    }

    func updatePalettePopupOnToolSwitch(wasVisible: Bool) {
        guard wasVisible else { return }
        switch viewModel.drawingTool.type {
        case .brush:
            showColorPalettePopup(
                selectedIndex: viewModel.brushPalette.selectedIndex,
                immediately: true
            )
        case .eraser:
            showAlphaPalettePopup(
                selectedIndex: viewModel.eraserPalette.selectedIndex,
                immediately: true
            )
        }
    }

    func showColorPalettePopup(selectedIndex: Int, immediately: Bool = false) {
        alphaPaletteEditPopupViewModel.hide()
        viewModel.brushPalette.select(selectedIndex)
        colorPaletteEditPopupViewModel.bringToFront()
        colorPaletteEditPopupViewModel.show(immediately: immediately)
    }

    func showAlphaPalettePopup(selectedIndex: Int, immediately: Bool = false) {
        colorPaletteEditPopupViewModel.hide()
        viewModel.eraserPalette.select(selectedIndex)
        alphaPaletteEditPopupViewModel.bringToFront()
        alphaPaletteEditPopupViewModel.show(immediately: immediately)
    }

    func toggleTextureLayerPopup() {
        if textureLayerPopupViewModel.isHidden {
            textureLayerPopupViewModel.bringToFront()
            textureLayerPopupViewModel.show()
        } else {
            textureLayerPopupViewModel.hide()
        }
    }
}

#Preview {
    HandDrawingView()
}
