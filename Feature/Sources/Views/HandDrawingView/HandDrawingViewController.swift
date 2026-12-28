//
//  Created by Eisuke Kusachi
//

import CanvasView
import Combine
import Core
import FileView
import PaletteEditView
import PopupView
import SwiftUI
import TextureLayerView
import UIKit

@preconcurrency import MetalKit

@MainActor
public class HandDrawingViewController: UIViewController {

    @IBOutlet private weak var contentView: HandDrawingContentView!

    @IBOutlet private weak var activityIndicatorView: UIView!

    private var configuration: ProjectConfiguration = .init(canvasConfiguration: .init())

    private let dialogPresenter = DialogPresenter()

    private var textureLayerViewModel = PopupViewModel()
    private var colorPaletteEditPopupViewModel = PopupViewModel()
    private var alphaPaletteEditPopupViewModel = PopupViewModel()

    private let toolbarPopupAnchorFrames = HandDrawingToolbarPopupAnchorFrames()

    private var topToolbarHostingController: UIHostingController<HandDrawingTopToolbarHost>?

    private var bottomToolbarHostingController: UIHostingController<HandDrawingBottomToolbarHost>?

    private var toolbarPopupHostingController: UIHostingController<HandDrawingToolbarPopupOverlayView>?

    private weak var toolbarPopupPassthroughView: ToolbarPopupPassthroughHostingView?

    private var cancellables = Set<AnyCancellable>()

    private let undoRedoThrottle = Throttle(delay: 0.05)

    private var didInstallToolbarChrome = false
    private var didEmbedCanvasControls = false

    /// The `MTLDevice` used throughout the app
    private(set) lazy var sharedDevice: MTLDevice = {
        guard let device = MTLCreateSystemDefaultDevice() else {
            fatalError("Metal is not supported on this device.")
        }
        return device
    }()

    private let drawingRenderers: [DrawingToolType: any HighPrecisionDrawingRenderer] = [
        .brush: BrushDrawingRenderer(),
        .eraser: EraserDrawingRenderer()
    ]

    private lazy var canvasViewDependencies: TextureLayerCanvasViewDependencies = {
        let device = sharedDevice
        guard let commandQueue = device.makeCommandQueue() else {
            fatalError("Failed to create command queue.")
        }
        let renderer = MTLRenderer(device: device, commandQueue: commandQueue)
        return .init(
            textureLayers: viewModel.undoableTextureLayers,
            localTextureFileRepository: viewModel.dependencies.localTextureFileRepository,
            renderer: renderer
        )
    }()

    private(set) lazy var canvasView: TextureLayerCanvasView = {
        .init(
            dependencies: canvasViewDependencies,
            device: sharedDevice,
            configuration: configuration.canvasConfiguration,
            onUpdateLayerThumbnail: { [weak viewModel] id, thumbnail in
                viewModel?.undoableTextureLayers.updateLayerThumbnail(id, thumbnail: thumbnail)
            }
        )
    }()

    private(set) lazy var textureLayerView: TextureLayerView = {
        TextureLayerView(
            textureLayers: viewModel.undoableTextureLayers,
            onClose: { [weak self] in
                self?.textureLayerViewModel.hide()
            },
            onError: { [weak self] error in
                self?.viewModel.showError(error)
            }
        )
    }()

    private lazy var textureLayerUndoRegister: TextureLayerUndoRegister = {
        .init(
            device: sharedDevice,
            textureRepository: viewModel.dependencies.localTextureFileRepository,
            onRegisterUndo: { [weak self] payload in
                Task {
                    await self?.undoCanvasCoordinator.registerUndo(payload)
                }
            },
            showError: { [weak self] error in
                self?.viewModel.showError(error)
            }
        )
    }()

    private lazy var undoCanvasCoordinator: UndoCanvasCoordinator = {
        .init(
            undoCanvasTarget: canvasView,
            textureLayersState: viewModel.undoableTextureLayers,
            inMemoryTextureRepository: viewModel.dependencies.inMemoryTextureRepository
        )
    }()

    private lazy var colorPaletteEditViewModel = ColorPaletteEditViewModel(
        colorSource: viewModel.brushPalette,
        onChanged: { [weak self] color in
            guard let `self` else { return }
            self.viewModel.brushPalette.update(color: color)
            (self.drawingRenderers[.brush] as? BrushDrawingRenderer)?.setColor(color)
        }
    )

    private lazy var alphaPaletteEditViewModel = AlphaPaletteEditViewModel(
        alphaSource: viewModel.eraserPalette,
        onChanged: { [weak self] alpha in
            guard let `self` else { return }
            self.viewModel.eraserPalette.update(alpha: alpha)
            (self.drawingRenderers[.eraser] as? EraserDrawingRenderer)?.setAlpha(alpha)
        }
    )

    private(set) lazy var viewModel = HandDrawingViewModel(
        dependencies: .init(),
        fileSuffix: configuration.fileSuffix,
        thumbnailFileName: configuration.thumbnailFileName
    )

    public override func viewDidLoad() {
        guard let defaultDevice = MTLCreateSystemDefaultDevice() else {
            fatalError("Metal is not supported on this device.")
        }
        super.viewDidLoad()
        view.backgroundColor = .white

        sharedDevice = defaultDevice
        bindData()
        wireToolbarInteraction()
        bindPopupOverlayUserInteraction()
        viewModel.onViewDidLoad(
            device: sharedDevice,
            commandQueue: canvasView.sharedCommandQueue,
            undoRegister: textureLayerUndoRegister,
            canvasView: canvasView
        )
        layoutViews()

        drawingRenderers.forEach {
            $0.value.setup(
                renderer: canvasView.renderer
            )
        }

        updateDrawingComponents()

        if let renderer = drawingRenderers[viewModel.drawingTool.type] {
            canvasView.setDrawingRenderer(renderer)
        }

        showActivityIndicator(true)
        showContentView(false)

        Task {
            do {
                let textureSize = try await viewModel.setupTextureLayers(
                    fallbackTextureSize: configuration.canvasConfiguration.textureSize,
                    device: sharedDevice,
                    commandQueue: canvasView.sharedCommandQueue
                )

                try await canvasView.initializeCanvas(textureSize)
                undoCanvasCoordinator.attachUndoManagerIfNeeded(
                    undoCount: configuration.undoCount,
                    canvasUndoManager: canvasView.undoManager
                )
                await undoCanvasCoordinator.resetAll(with: textureSize)

                // Initialize the textures in DrawingRenderer
                for renderer in drawingRenderers.values {
                    renderer.initializeTextures(textureSize)
                }

                await viewModel.updateThumbnails(device: sharedDevice)

                await viewModel.setupFileListFromDocumentsDirectory()
                viewModel.setFileListReady()

                showActivityIndicator(false)
                showContentView(true)

                contentView.showCanvasAfterCompletion()

            } catch {
                showActivityIndicator(false)
                showAlert(error)
            }
        }
    }

    public override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        undoCanvasCoordinator.attachUndoManagerIfNeeded(
            undoCount: configuration.undoCount,
            canvasUndoManager: canvasView.undoManager
        )
    }

    public override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        installToolbarChromeIfNeeded()
    }
}

extension HandDrawingViewController {

    func bindData() {
        viewModel.setOnCanvasUpdate { [weak self] in
            guard let self else { return }
            let textureSize = self.viewModel.undoableTextureLayers.textureSize
            try await self.canvasView.initializeCanvas(textureSize)
            await self.undoCanvasCoordinator.resetAll(with: textureSize)
            await self.viewModel.updateThumbnails(device: self.sharedDevice)
            self.updateDrawingComponents()
        }

        canvasView.canvasTransform
            .receive(on: DispatchQueue.main)
            .sink { [weak self] matrix in
                self?.viewModel.updateCanvasTransform(matrix)
            }
            .store(in: &cancellables)

        Publishers.CombineLatest(
            canvasView.strokeLifecyclePhase.map(\.isActive),
            canvasView.transformLifecyclePhase.map(\.isActive)
        )
        .map { isStrokeActive, isTransformActive in
            isStrokeActive || isTransformActive
        }
        .removeDuplicates()
        .receive(on: DispatchQueue.main)
        .sink { [weak self] shouldLockUI in
            self?.enableComponentsInteraction(!shouldLockUI)
        }
        .store(in: &cancellables)

        canvasView.strokeLifecyclePhase
            .scan((StrokeLifecycle.idle, StrokeLifecycle.idle)) { previous, current in
                (previous.1, current)
            }
            .sink { [weak self] previous, current in
                if previous == .idle, current == .drawing {
                    Task {
                        await self?.undoCanvasCoordinator.prepareRegisteringDrawingUndo()
                    }
                }
            }
            .store(in: &cancellables)

        canvasView.strokeSessionDidCommit
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in
                Task {
                    do {
                        try await self?.undoCanvasCoordinator.registerDrawingUndoAfterCommit()
                    } catch {
                        // Log only. a failed drawing undo must not interrupt stroking with an alert.
                        Core.Logger.error(error)
                    }
                }
            }
            .store(in: &cancellables)

        viewModel.requestingShowActivityIndicator
            .map { !$0 }
            .receive(on: DispatchQueue.main)
            .assign(to: \.isHidden, on: activityIndicatorView)
            .store(in: &cancellables)

        viewModel.requestingShowAlert
            .receive(on: DispatchQueue.main)
            .sink { [weak self] message in
                self?.showAlert(message: message)
            }
            .store(in: &cancellables)

        viewModel.requestingShowToast
            .receive(on: DispatchQueue.main)
            .sink { [weak self] model in
                self?.showToast(model)
            }
            .store(in: &cancellables)

        viewModel.requestingClearCanvas
            .sink { [weak self] in
                self?.viewModel.showActivityIndicator(true)
                Task { @MainActor [weak self] in
                    defer { self?.viewModel.showActivityIndicator(false) }

                    guard let self else { return }
                    do {
                        try self.canvasView.throwIfUnsavedDrawing()
                        try await self.viewModel.clearCanvas(
                            device: self.sharedDevice,
                            commandQueue: self.canvasView.sharedCommandQueue
                        )
                    } catch {
                        self.viewModel.showError(error)
                    }
                }
            }
            .store(in: &cancellables)

        viewModel.requestingCreateFile
            .sink { [weak self] in
                self?.viewModel.showActivityIndicator(true)
                Task { @MainActor [weak self] in
                    defer { self?.viewModel.showActivityIndicator(false) }

                    guard let self else { return }
                    do {
                        try self.canvasView.throwIfUnsavedDrawing()
                        try await self.viewModel.createFile(
                            fileName: Calendar.currentDate,
                            device: self.sharedDevice,
                            commandQueue: self.canvasView.sharedCommandQueue
                        )
                        self.presentedViewController?.dismiss(animated: true)
                        self.viewModel.showToast(.success)
                    } catch {
                        self.viewModel.showError(error)
                    }
                }
            }
            .store(in: &cancellables)

        viewModel.requestingSaveFile
            .sink { [weak self] in
                self?.viewModel.showActivityIndicator(true)
                Task { @MainActor [weak self] in
                    defer { self?.viewModel.showActivityIndicator(false) }

                    guard let self else { return }
                    do {
                        try self.canvasView.throwIfUnsavedDrawing()
                        try await self.viewModel.saveFile(
                            thumbnail: self.canvasView.thumbnail,
                            zipFileURL: self.viewModel.fileURL(
                                projectName: self.viewModel.project.currentProjectName
                            )
                        )
                        self.viewModel.showToast(.success)
                    } catch {
                        self.viewModel.showError(error)
                    }
                }
            }
            .store(in: &cancellables)

        viewModel.requestingRenameFile
            .sink { @MainActor [weak self] index, newName in
                guard let self else { return }
                do {
                    try self.viewModel.renameFile(index: index, newName: newName)
                } catch {
                    self.viewModel.showError(error)
                }
            }
            .store(in: &cancellables)

        viewModel.requestingDeleteFile
            .sink { @MainActor [weak self] index in
                guard let self else { return }
                do {
                    try self.viewModel.deleteFile(index: index)
                } catch {
                    self.viewModel.showError(error)
                }
            }
            .store(in: &cancellables)

        viewModel.requestingLoadFile
            .sink { [weak self] zipFileURL in
                self?.viewModel.showActivityIndicator(true)
                Task { @MainActor [weak self] in
                    defer { self?.viewModel.showActivityIndicator(false) }

                    guard let self else { return }
                    do {
                        try self.canvasView.throwIfUnsavedDrawing()
                        try await self.viewModel.loadFile(zipFileURL: zipFileURL)
                        self.presentedViewController?.dismiss(animated: true)
                        self.viewModel.showToast(.success)
                    } catch {
                        self.viewModel.showError(error)
                    }
                }
            }
            .store(in: &cancellables)

        viewModel.brushPalette.$selectedIndex
            .sink { [weak self] index in
                guard let `self`, let newColor = viewModel.brushPalette.color(at: index) else { return }
                (self.drawingRenderers[.brush] as? BrushDrawingRenderer)?.setColor(newColor)
            }
            .store(in: &cancellables)

        viewModel.eraserPalette.$selectedIndex
            .sink { [weak self] index in
                guard let `self`, let newAlpha = viewModel.eraserPalette.alpha(at: index) else { return }
                (self.drawingRenderers[.eraser] as? EraserDrawingRenderer)?.setAlpha(newAlpha)
            }
            .store(in: &cancellables)

        viewModel.drawingTool.$brushDiameter
            .sink { [weak self] diameter in
                (self?.drawingRenderers[.brush] as? BrushDrawingRenderer)?.setDiameter(diameter)
            }
            .store(in: &cancellables)

        viewModel.drawingTool.$eraserDiameter
            .sink { [weak self] diameter in
                (self?.drawingRenderers[.eraser] as? EraserDrawingRenderer)?.setDiameter(diameter)
            }
            .store(in: &cancellables)

        undoCanvasCoordinator.didChangeUndoState
            .sink { [weak self] in
                guard let self else { return }
                self.undoRedoThrottle.run { [weak self] in
                    guard let self, let undoManager = self.undoCanvasCoordinator.undoManager else { return }
                    self.viewModel.updateUndoRedoButtonState(
                        .init(undoManager)
                    )
                }
            }
            .store(in: &cancellables)
    }

    func layoutViews() {
        guard let baseView = contentView.baseView else { return }
        guard !didEmbedCanvasControls else { return }
        didEmbedCanvasControls = true

        baseView.addSubview(canvasView)
        canvasView.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            canvasView.leadingAnchor.constraint(equalTo: baseView.leadingAnchor),
            canvasView.trailingAnchor.constraint(equalTo: baseView.trailingAnchor),
            canvasView.topAnchor.constraint(equalTo: baseView.topAnchor),
            canvasView.bottomAnchor.constraint(equalTo: baseView.bottomAnchor)
        ])

        addBrushDiameterControl()
        addEraserDiameterControl()

        contentView.layoutIfNeeded()
    }

    func addBrushDiameterControl() {
        let hostingController = UIHostingController(
            rootView: BrushDiameterSliderHost(drawingTool: viewModel.drawingTool)
        )
        embedHostingController(hostingController, in: contentView.brushDiameterView)
    }

    func addEraserDiameterControl() {
        let hostingController = UIHostingController(
            rootView: EraserDiameterSliderHost(drawingTool: viewModel.drawingTool)
        )
        embedHostingController(hostingController, in: contentView.eraserDiameterView)
    }

    func installToolbarChromeIfNeeded() {
        guard !didInstallToolbarChrome else { return }
        guard let hostView = contentView.toolbarChromeHostView else { return }
        guard hostView.bounds.width > 0 else { return }
        guard topToolbarHostingController == nil else { return }

        let toolbarActions = makeToolbarActions()

        let popupView = HandDrawingToolbarPopupOverlayView(
            anchorFrames: toolbarPopupAnchorFrames,
            textureLayerPopupViewModel: textureLayerViewModel,
            colorPaletteEditPopupViewModel: colorPaletteEditPopupViewModel,
            alphaPaletteEditPopupViewModel: alphaPaletteEditPopupViewModel,
            colorPaletteEditViewModel: colorPaletteEditViewModel,
            alphaPaletteEditViewModel: alphaPaletteEditViewModel,
            textureLayerView: textureLayerView,
            actions: toolbarActions
        )
        let popupHostingController = UIHostingController(rootView: popupView)
        popupHostingController.view.backgroundColor = .clear
        toolbarPopupHostingController = popupHostingController

        let popupPassthrough = ToolbarPopupPassthroughHostingView()
        popupPassthrough.translatesAutoresizingMaskIntoConstraints = false
        popupPassthrough.isUserInteractionEnabled = false
        popupPassthrough.shouldReceiveTouch = { [weak self] point in
            self?.shouldToolbarPopupOverlayReceiveTouch(at: point) ?? false
        }
        contentView.addSubview(popupPassthrough)
        let safeArea = contentView.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            popupPassthrough.leadingAnchor.constraint(equalTo: safeArea.leadingAnchor),
            popupPassthrough.trailingAnchor.constraint(equalTo: safeArea.trailingAnchor),
            popupPassthrough.topAnchor.constraint(equalTo: safeArea.topAnchor),
            popupPassthrough.bottomAnchor.constraint(equalTo: safeArea.bottomAnchor)
        ])
        embedHostingController(popupHostingController, in: popupPassthrough)
        popupHostingController.view.isUserInteractionEnabled = false
        toolbarPopupPassthroughView = popupPassthrough

        let topHostingController = UIHostingController(
            rootView: HandDrawingTopToolbarHost(
                viewModel: viewModel,
                actions: toolbarActions,
                onLayerAnchorViewLaidOut: { [weak self] anchorView in
                    self?.updateLayerPopupAnchorFrame(from: anchorView)
                }
            )
        )
        topHostingController.view.backgroundColor = .clear
        topToolbarHostingController = topHostingController
        embedToolbarSection(topHostingController, in: hostView, pinToTop: true)

        let bottomHostingController = UIHostingController(
            rootView: HandDrawingBottomToolbarHost(
                viewModel: viewModel,
                actions: toolbarActions,
                onPaletteAnchorViewLaidOut: { [weak self] anchorView in
                    self?.updatePalettePopupAnchorFrame(from: anchorView)
                }
            )
        )
        bottomHostingController.view.backgroundColor = .clear
        bottomToolbarHostingController = bottomHostingController
        embedToolbarSection(bottomHostingController, in: hostView, pinToTop: false)

        topHostingController.view.setNeedsLayout()
        bottomHostingController.view.setNeedsLayout()
        contentView.layoutIfNeeded()

        contentView.bringSubviewToFront(popupPassthrough)
        contentView.bringSubviewToFront(contentView.brushDiameterView)
        contentView.bringSubviewToFront(contentView.eraserDiameterView)
        contentView.bringSubviewToFront(hostView)

        didInstallToolbarChrome = true
    }

    func embedToolbarSection(
        _ hostingController: UIViewController,
        in hostView: UIView,
        pinToTop: Bool
    ) {
        hostingController.view.backgroundColor = .clear
        addChild(hostingController)

        hostingController.view.translatesAutoresizingMaskIntoConstraints = false
        hostView.addSubview(hostingController.view)

        let toolbarHeight: CGFloat = 60
        var constraints = [
            hostingController.view.leadingAnchor.constraint(equalTo: hostView.leadingAnchor),
            hostingController.view.trailingAnchor.constraint(equalTo: hostView.trailingAnchor),
            hostingController.view.heightAnchor.constraint(equalToConstant: toolbarHeight),
        ]
        if pinToTop {
            constraints.append(
                hostingController.view.topAnchor.constraint(equalTo: hostView.topAnchor)
            )
        } else {
            constraints.append(
                hostingController.view.bottomAnchor.constraint(equalTo: hostView.bottomAnchor)
            )
        }
        NSLayoutConstraint.activate(constraints)

        hostingController.didMove(toParent: self)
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

    func updateDrawingComponents() {
        contentView.updateDiameterVisibility(for: viewModel.drawingTool.type)
    }
}

private struct BrushDiameterSliderHost: View {

    @ObservedObject var drawingTool: DrawingTool

    var body: some View {
        BrushVerticalDiameterSlider(brushDiameter: $drawingTool.brushDiameter)
    }
}

private struct EraserDiameterSliderHost: View {

    @ObservedObject var drawingTool: DrawingTool

    var body: some View {
        EraserVerticalDiameterSlider(eraserDiameter: $drawingTool.eraserDiameter)
    }
}

/// Upper toolbar host for `UIHostingController` (Rollcanvas builds the same content in `RollcanvasView`).
@MainActor
private struct HandDrawingTopToolbarHost: View {

    @ObservedObject var viewModel: HandDrawingViewModel

    let actions: HandDrawingToolbarActions

    let onLayerAnchorViewLaidOut: (UIView) -> Void

    var body: some View {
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
                    .background {
                        ToolbarPopupAnchorReporter(onLayout: onLayerAnchorViewLaidOut)
                    }
                ),
            ]
        )
        .allowsHitTesting(viewModel.allowsToolbarInteraction)
    }
}

/// Lower toolbar host for `UIHostingController` (Rollcanvas builds the same content in `RollcanvasView`).
@MainActor
private struct HandDrawingBottomToolbarHost: View {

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

extension HandDrawingViewController {

    func showAlert(_ error: CanvasError) {
        dialogPresenter.configuration = .init(
            title: error.title,
            message: error.message
        )
        dialogPresenter.presentAlert(on: self)
    }

    func showAlert(_ error: Error) {
        let nsError = error as NSError
        showAlert(
            message: nsError.localizedFailureReason ?? nsError.localizedDescription
        )
    }

    func showAlert(message: String) {
        dialogPresenter.configuration = .init(
            title: "Error",
            message: message
        )
        dialogPresenter.presentAlert(on: self)
    }

    func showToast(_ model: ToastMessage) {
        let toast = Toast()
        toast.showMessage(model)
        view.addSubview(toast)
    }

    func showActivityIndicator(_ isShown: Bool) {
        viewModel.showActivityIndicator(isShown)
    }

    func showContentView(_ isShown: Bool) {
        contentView.isHidden = !isShown
    }

    func enableComponentsInteraction(_ isUserInteractionEnabled: Bool) {
        contentView.enableComponentsInteraction(isUserInteractionEnabled)
    }
}

extension HandDrawingViewController {
    func onTapClearCanvasButton() {
        let strings = FileViewStrings()
        dialogPresenter.configuration = .init(
            title: strings.resetCanvasTitle,
            message: strings.resetCanvasMessage,
            buttonTitles: [strings.cancel, strings.clear],
            buttonActions: [
                0: {},
                1: { [weak self] in self?.viewModel.onTapClearCanvas() }
            ]
        )
        dialogPresenter.presentAlert(on: self)
    }
}

extension HandDrawingViewController {

    func saveImage() {
        if let image = canvasView.canvasTexture?.uiImage {
            UIImageWriteToSavedPhotosAlbum(image, self, #selector(didFinishSavingImage), nil)
        }
    }
    @objc func didFinishSavingImage(_ image: UIImage, didFinishSavingWithError error: Error?, contextInfo: UnsafeRawPointer) {
        if let error {
            Core.Logger.error(error)
            showAlert(error)
        } else {
            viewModel.showToast(.success)
        }
    }
}

extension HandDrawingViewController {

    public static func create(
        configuration: ProjectConfiguration
    ) -> HandDrawingViewController {
        let viewController = HandDrawingViewController(nibName: "HandDrawingViewController", bundle: .module)
        viewController.configuration = configuration
        return viewController
    }
}

private extension HandDrawingViewController {

    func makeToolbarActions() -> HandDrawingToolbarActions {
        HandDrawingToolbarActions(
            onResetTransform: { [weak self] in
                self?.canvasView.resetTransforming()
            },
            onTapLayer: { [weak self] in
                self?.toggleTextureLayerPopup()
            },
            onTapClearCanvas: { [weak self] in
                self?.onTapClearCanvasButton()
            },
            onTapSave: { [weak self] in
                self?.viewModel.onTapSave()
            },
            onTapOpenFiles: { [weak self] in
                self?.showFileView()
            },
            onToggleDrawingTool: { [weak self] in
                guard let self else { return }
                let wasPaletteEditPopupVisible =
                    !self.colorPaletteEditPopupViewModel.isHidden ||
                    !self.alphaPaletteEditPopupViewModel.isHidden

                self.viewModel.toggleDrawingTool()
                self.contentView.updateDiameterVisibility(for: self.viewModel.drawingTool.type)

                guard let renderer = self.drawingRenderers[self.viewModel.drawingTool.type] else { return }
                self.canvasView.setDrawingRenderer(renderer)
                self.updatePalettePopupOnToolSwitch(wasVisible: wasPaletteEditPopupVisible)
            },
            onUndo: { [weak self] in
                self?.undoCanvasCoordinator.undo()
            },
            onRedo: { [weak self] in
                self?.undoCanvasCoordinator.redo()
            },
            onPaletteItemSelect: { [weak self] index, didReselect in
                self?.onBottomToolbarPaletteItemSelect(index: index, didReselect: didReselect)
            },
            onBrushPaletteRemove: { [weak self] in
                guard let self else { return }
                self.viewModel.brushPalette.removeSelected()
                if let color = self.viewModel.brushPalette.color {
                    (self.drawingRenderers[.brush] as? BrushDrawingRenderer)?.setColor(color)
                }
            },
            onBrushPaletteDuplicate: { [weak self] in
                self?.viewModel.brushPalette.duplicateSelected()
            },
            onEraserPaletteRemove: { [weak self] in
                guard let self else { return }
                self.viewModel.eraserPalette.removeSelected()
                if let alpha = self.viewModel.eraserPalette.alpha {
                    (self.drawingRenderers[.eraser] as? EraserDrawingRenderer)?.setAlpha(alpha)
                }
            },
            onEraserPaletteDuplicate: { [weak self] in
                self?.viewModel.eraserPalette.duplicateSelected()
            }
        )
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
            } else if let color = viewModel.brushPalette.color(at: index) {
                (drawingRenderers[.brush] as? BrushDrawingRenderer)?.setColor(color)
            }
        case .eraser:
            if didReselect {
                if alphaPaletteEditPopupViewModel.isHidden {
                    showAlphaPalettePopup(selectedIndex: index)
                } else {
                    alphaPaletteEditPopupViewModel.hide()
                }
            } else if let alpha = viewModel.eraserPalette.alpha(at: index) {
                (drawingRenderers[.eraser] as? EraserDrawingRenderer)?.setAlpha(alpha)
            }
        }
    }

    func wireToolbarInteraction() {
        contentView.onToolbarInteractionEnabledChanged = { [weak self] isEnabled in
            guard let self else { return }
            self.viewModel.setAllowsToolbarInteraction(isEnabled)
            self.textureLayerViewModel.enableComponentInteraction(isEnabled)
            self.colorPaletteEditPopupViewModel.enableComponentInteraction(isEnabled)
            self.alphaPaletteEditPopupViewModel.enableComponentInteraction(isEnabled)
        }
    }

    func bindPopupOverlayUserInteraction() {
        Publishers.CombineLatest3(
            textureLayerViewModel.$isHidden,
            colorPaletteEditPopupViewModel.$isHidden,
            alphaPaletteEditPopupViewModel.$isHidden
        )
        .map { layerHidden, colorHidden, alphaHidden in
            !(layerHidden && colorHidden && alphaHidden)
        }
        .removeDuplicates()
        .receive(on: DispatchQueue.main)
        .sink { [weak self] anyPopupVisible in
            self?.toolbarPopupPassthroughView?.isUserInteractionEnabled = anyPopupVisible
            self?.toolbarPopupHostingController?.view.isUserInteractionEnabled = anyPopupVisible
        }
        .store(in: &cancellables)
    }

    func updateLayerPopupAnchorFrame(from anchorView: UIView) {
        guard let popupContainer = toolbarPopupPassthroughView else { return }
        let frame = anchorView.convert(anchorView.bounds, to: popupContainer)
        toolbarPopupAnchorFrames.setLayerButtonFrameInOverlay(frame)
        if !textureLayerViewModel.isHidden {
            textureLayerViewModel.setTargetFrame(frame)
        }
    }

    func updatePalettePopupAnchorFrame(from anchorView: UIView) {
        guard let popupContainer = toolbarPopupPassthroughView else { return }
        let frame = anchorView.convert(anchorView.bounds, to: popupContainer)
        toolbarPopupAnchorFrames.setPaletteAnchorFrameInOverlay(frame)
        if !colorPaletteEditPopupViewModel.isHidden || !alphaPaletteEditPopupViewModel.isHidden {
            colorPaletteEditPopupViewModel.setTargetFrame(frame)
            alphaPaletteEditPopupViewModel.setTargetFrame(frame)
        }
    }

    func shouldToolbarPopupOverlayReceiveTouch(at point: CGPoint) -> Bool {
        guard let container = toolbarPopupPassthroughView else { return false }

        let containerSize = container.bounds.size
        guard containerSize.width > 0, containerSize.height > 0 else { return false }

        return visibleToolbarPopupCardRects(containerSize: containerSize)
            .contains { $0.contains(point) }
    }

    func visibleToolbarPopupCardRects(containerSize: CGSize) -> [CGRect] {
        var rects: [CGRect] = []

        if !textureLayerViewModel.isHidden {
            rects.append(
                textureLayerViewModel.popupRect(
                    containerWidth: containerSize.width,
                    containerHeight: containerSize.height,
                    placement: .belowAnchor
                )
            )
        }
        if !colorPaletteEditPopupViewModel.isHidden {
            rects.append(
                colorPaletteEditPopupViewModel.popupRect(
                    containerWidth: containerSize.width,
                    containerHeight: containerSize.height,
                    placement: .aboveAnchor
                )
            )
        }
        if !alphaPaletteEditPopupViewModel.isHidden {
            rects.append(
                alphaPaletteEditPopupViewModel.popupRect(
                    containerWidth: containerSize.width,
                    containerHeight: containerSize.height,
                    placement: .aboveAnchor
                )
            )
        }
        return rects
    }

    func toggleTextureLayerPopup() {
        if textureLayerViewModel.isHidden {
            let frame = toolbarPopupAnchorFrames.layerButtonFrameInOverlay
            if frame != .zero {
                textureLayerViewModel.setTargetFrame(frame)
            }
            textureLayerViewModel.bringToFront()
            textureLayerViewModel.show()
        } else {
            textureLayerViewModel.hide()
        }
    }
}