//
//  Created by Eisuke Kusachi
//

import CanvasView
import Combine
import Core
import FileView
import PaletteEditView
import PaletteView
import PopupView
import SwiftUI
import TextureLayerView
import UIKit

@preconcurrency import MetalKit

public class HandDrawingViewController: UIViewController {

    @IBOutlet private weak var contentView: HandDrawingContentView!

    @IBOutlet private weak var activityIndicatorView: UIView!

    private var configuration: ProjectConfiguration = .init(canvasConfiguration: .init())

    private let dialogPresenter = DialogPresenter()

    private var textureLayerViewModel = PopupViewModel()
    private var colorPaletteEditPopupViewModel = PopupViewModel()
    private var alphaPaletteEditPopupViewModel = PopupViewModel()

    private weak var popupPassthroughView: PassthroughHostingView?

    private var cancellables = Set<AnyCancellable>()

    private let paletteHeight: CGFloat = 44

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
        addEvents()
        bindData()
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
        popupPassthroughView?.syncPopupLayout()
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
                self?.contentView.updateResetTransformButton(matrix: matrix)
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
                DispatchQueue.main.async {
                    guard let undoManager = self.undoCanvasCoordinator.undoManager else { return }
                    self.contentView.setUndoRedoButtonState(
                        .init(undoManager)
                    )
                }
            }
            .store(in: &cancellables)
    }

    func addEvents() {
        contentView.tapResetTransforming = { [weak self] in
            self?.canvasView.resetTransforming()
        }
        contentView.tapLayerButton = { [weak self] in
            guard let `self` else { return }
            if self.textureLayerViewModel.isHidden {
                self.textureLayerViewModel.bringToFront()
                self.textureLayerViewModel.show()
            } else {
                self.textureLayerViewModel.hide()
            }
        }
        contentView.tapClearCanvasButton = { [weak self] in
            self?.onTapClearCanvasButton()
        }
        contentView.tapSaveButton = { [weak self] in
            self?.viewModel.onTapSave()
        }
        contentView.tapLoadButton = { [weak self] in
            self?.showFileView()
        }

        contentView.tapExportImageButton = { [weak self] in
            self?.contentView.exportImageButton.debounce()
            self?.saveImage()
        }
        contentView.tapDrawingToolButton = { [weak self] in
            guard let `self` else { return }
            let wasPaletteEditPopupVisible =
                !self.colorPaletteEditPopupViewModel.isHidden ||
                !self.alphaPaletteEditPopupViewModel.isHidden

            self.viewModel.toggleDrawingTool()
            self.contentView.updateDrawingComponents(self.viewModel.drawingTool.type)

            guard let renderer = self.drawingRenderers[self.viewModel.drawingTool.type] else { return }
            self.canvasView.setDrawingRenderer(renderer)
            self.updatePalettePopupOnToolSwitch(wasVisible: wasPaletteEditPopupVisible)
        }
        contentView.tapUndoButton = { [weak self] in
            self?.undoCanvasCoordinator.undo()
        }
        contentView.tapRedoButton = { [weak self] in
            self?.undoCanvasCoordinator.redo()
        }

    }

    func layoutViews() {
        guard let baseView = contentView.baseView else { return }

        baseView.addSubview(canvasView)
        canvasView.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            canvasView.leadingAnchor.constraint(equalTo: baseView.leadingAnchor),
            canvasView.trailingAnchor.constraint(equalTo: baseView.trailingAnchor),
            canvasView.topAnchor.constraint(equalTo: baseView.topAnchor),
            canvasView.bottomAnchor.constraint(equalTo: baseView.bottomAnchor)
        ])

        addBrushPalette()
        addEraserPalette()
        addBrushDiameterControl()
        addEraserDiameterControl()
        addOverlayHostingView()

        contentView.layoutIfNeeded()
    }

    func addBrushPalette() {
        let hostingController = UIHostingController(
            rootView: ColorPaletteView(
                palette: viewModel.brushPalette,
                paletteHeight: paletteHeight
            ) { [weak self] index, didReselect in
                guard let `self`, didReselect else { return }
                if self.colorPaletteEditPopupViewModel.isHidden {
                    self.showColorPalettePopup(selectedIndex: index)
                } else {
                    self.colorPaletteEditPopupViewModel.hide()
                }
            }
        )
        embedHostingController(hostingController, in: contentView.brushPaletteView)
    }

    func addEraserPalette() {
        let hostingController = UIHostingController(
            rootView: AlphaPaletteView(
                palette: viewModel.eraserPalette,
                paletteHeight: paletteHeight
            ) { [weak self] index, didReselect in
                guard let `self`, didReselect else { return }
                if self.alphaPaletteEditPopupViewModel.isHidden {
                    self.showAlphaPalettePopup(selectedIndex: index)
                } else {
                    self.alphaPaletteEditPopupViewModel.hide()
                }
            }
        )
        embedHostingController(hostingController, in: contentView.eraserPaletteView)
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

    func addOverlayHostingView() {
        let targetView: HandDrawingContentView = contentView

        let bindings: [PopupAnchorBinding] = [
            .init(
                target: targetView.layerButton,
                viewModel: textureLayerViewModel,
                placement: .belowAnchor,
                content: {
                    textureLayerView
                        .frame(height: 315)
                }
            ),
            .init(
                target: targetView.brushPaletteView,
                viewModel: colorPaletteEditPopupViewModel,
                placement: .aboveAnchor,
                onClose: { [weak self] in
                    self?.colorPaletteEditPopupViewModel.hide()
                },
                content: {
                    ColorPaletteEditView(
                        viewModel: colorPaletteEditViewModel,
                        onRemove: { [weak self] in
                            guard let `self` else { return }
                            self.viewModel.brushPalette.removeSelected()
                            if let color = self.viewModel.brushPalette.color {
                                (self.drawingRenderers[.brush] as? BrushDrawingRenderer)?.setColor(color)
                            }
                        },
                        onDuplicate: { [weak self] in
                            self?.viewModel.brushPalette.duplicateSelected()
                        }
                    )
                }
            ),
            .init(
                target: targetView.eraserPaletteView,
                viewModel: alphaPaletteEditPopupViewModel,
                placement: .aboveAnchor,
                onClose: { [weak self] in
                    self?.alphaPaletteEditPopupViewModel.hide()
                },
                content: {
                    AlphaPaletteEditView(
                        viewModel: alphaPaletteEditViewModel,
                        onRemove: { [weak self] in
                            guard let `self` else { return }
                            self.viewModel.eraserPalette.removeSelected()
                            if let alpha = self.viewModel.eraserPalette.alpha {
                                (self.drawingRenderers[.eraser] as? EraserDrawingRenderer)?.setAlpha(alpha)
                            }
                        },
                        onDuplicate: { [weak self] in
                            self?.viewModel.eraserPalette.duplicateSelected()
                        }
                    )
                }
            )
        ]

        let passthroughHostingView = PassthroughHostingView()
        passthroughHostingView.translatesAutoresizingMaskIntoConstraints = false
        targetView.addSubview(passthroughHostingView)
        targetView.bringSubviewToFront(passthroughHostingView)

        // HandDrawingContentView.xib lays out popup anchors (layer button, palettes, etc.)
        // against the safe area, so the overlay must use the same guide for correct popup placement.
        let safeAreaTargetView = targetView.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            passthroughHostingView.leadingAnchor.constraint(equalTo: safeAreaTargetView.leadingAnchor),
            passthroughHostingView.trailingAnchor.constraint(equalTo: safeAreaTargetView.trailingAnchor),
            passthroughHostingView.topAnchor.constraint(equalTo: safeAreaTargetView.topAnchor),
            passthroughHostingView.bottomAnchor.constraint(equalTo: safeAreaTargetView.bottomAnchor)
        ])

        let hostingController = UIHostingController(
            rootView: HandDrawingPopupOverlayContentView(bindings: bindings)
        )
        hostingController.view.isOpaque = false
        embedHostingController(hostingController, in: passthroughHostingView)

        passthroughHostingView.hostingView = hostingController.view
        passthroughHostingView.anchorBindings = bindings
        popupPassthroughView = passthroughHostingView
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
        (drawingRenderers[.brush] as? BrushDrawingRenderer)?.setDiameter(viewModel.drawingTool.brushDiameter)
        (drawingRenderers[.eraser] as? EraserDrawingRenderer)?.setDiameter(viewModel.drawingTool.eraserDiameter)

        contentView.updateDrawingComponents(viewModel.drawingTool.type)

        if let renderer = drawingRenderers[viewModel.drawingTool.type] {
            canvasView.setDrawingRenderer(renderer)
        }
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

extension HandDrawingViewController {

    func embedHostingController<Content: View>(
        _ hostingController: UIHostingController<Content>,
        in containerView: UIView
    ) {
        hostingController.view.backgroundColor = .clear
        addChild(hostingController)

        hostingController.view.translatesAutoresizingMaskIntoConstraints = false
        containerView.addSubview(hostingController.view)
        NSLayoutConstraint.activate([
            hostingController.view.leadingAnchor.constraint(equalTo: containerView.leadingAnchor),
            hostingController.view.trailingAnchor.constraint(equalTo: containerView.trailingAnchor),
            hostingController.view.topAnchor.constraint(equalTo: containerView.topAnchor),
            hostingController.view.bottomAnchor.constraint(equalTo: containerView.bottomAnchor)
        ])

        hostingController.didMove(toParent: self)
    }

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
        activityIndicatorView.isHidden = !isShown
    }

    func showContentView(_ isShown: Bool) {
        contentView.isHidden = !isShown
    }

    func enableComponentsInteraction(_ isUserInteractionEnabled: Bool) {
        contentView.enableComponentsInteraction(isUserInteractionEnabled)
        popupPassthroughView?.enablePopupInteraction(isUserInteractionEnabled)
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
