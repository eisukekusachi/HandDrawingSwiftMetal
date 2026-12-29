//
//  Created by Eisuke Kusachi
//

import CanvasView
import Combine
import Core
import FileView
import Metal
import PaletteEditView
import PaletteView
import SwiftUI
import TextureLayerView
import UIKit

@MainActor
final class HandDrawingViewModel: ObservableObject {

    let drawingRenderer: PassthroughSubject<HighPrecisionDrawingRenderer, Never> = .init()

    let project: ProjectData = .init()
    let drawingTool: DrawingTool = .init()
    let brushPalette: BrushPalette = .init()
    let eraserPalette: EraserPalette = .init()

    /// A publisher that emits a request to show or hide the activity indicator
    let requestingShowActivityIndicator: PassthroughSubject<Bool, Never> = .init()

    /// A publisher that emits a request to show a toast
    let requestingShowToast: PassthroughSubject<ToastMessage, Never> = .init()

    /// A publisher that emits a request to show an error alert
    let requestingShowAlert: PassthroughSubject<String, Never> = .init()

    /// A publisher that emits a request to create a new project file
    let requestingCreateFile: PassthroughSubject<Void, Never> = .init()

    /// A publisher that emits a request to save the open project file
    let requestingSaveFile: PassthroughSubject<Void, Never> = .init()

    /// A publisher that emits a request to save the canvas image to the photo library
    let requestingExportImageToPhotos: PassthroughSubject<Void, Never> = .init()

    /// A publisher that emits a request to load a project from a zip file
    let requestingLoadFile: PassthroughSubject<URL, Never> = .init()

    /// A publisher that emits a request to delete a saved file at the given list index
    let requestingDeleteFile: PassthroughSubject<Int, Never> = .init()

    /// A publisher that emits a request to rename a saved file at the given list index
    let requestingRenameFile: PassthroughSubject<(Int, String), Never> = .init()

    /// A publisher that emits a request to clear the open canvas in place
    let requestingClearCanvas: PassthroughSubject<Void, Never> = .init()

    /// A publisher that emits a request to reset canvas zoom / pan
    let requestingResetCanvasTransform: PassthroughSubject<Void, Never> = .init()

    let requestingUndo: PassthroughSubject<Void, Never> = .init()
    let requestingRedo: PassthroughSubject<Void, Never> = .init()

    /// Live canvas transform for the reset-zoom control.
    @Published private(set) var canvasTransform: CGAffineTransform = .identity

    @Published private(set) var undoRedoButtonState: UndoRedoButtonState = .init()

    /// Disables toolbar tap handling while canvas pan/pinch is in progress.
    @Published private(set) var allowsToolbarInteraction: Bool = true

    let fileList: FileList
    let thumbnailFileName: String

    let undoableTextureLayers: TextureLayersUndoableState

    let dependencies: HandDrawingViewDependencies

    /// Updates the canvas and drawing components after project state changes.
    private(set) var onCanvasUpdate: (@MainActor () async throws -> Void)?

    /// Whether Documents has at least one saved canvas file that FileView can open.
    var hasSavedFiles: Bool {
        !fileList.items.isEmpty
    }

    var currentProjectName: String {
        get { project.currentProjectName }
        set { project.currentProjectName = newValue }
    }

    func fileURL(projectName: String) -> URL {
        dependencies.fileManager.documentsDirectory.appendingPathComponent(
            URL.fileName(name: projectName, fileSuffix: fileList.fileSuffix)
        )
    }

    /// Current file for displaying in the file list
    func currentFileItem(thumbnail: UIImage?) -> FileItem {
        .init(
            title: project.currentProjectName,
            createdAt: project.createdAt,
            updatedAt: project.updatedAt,
            thumbnail: thumbnail
        )
    }

    @Published var isShowingFileView = false

    private(set) var textureSize: CGSize = .zero

    private(set) lazy var colorPaletteEditViewModel = ColorPaletteEditViewModel(
        colorSource: brushPalette,
        onChanged: { [weak self] color in
            guard let self else { return }
            self.brushPalette.update(color: color)
            self.brushRenderer.setColor(color)
        }
    )

    private(set) lazy var alphaPaletteEditViewModel = AlphaPaletteEditViewModel(
        alphaSource: eraserPalette,
        onChanged: { [weak self] alpha in
            guard let self else { return }
            self.eraserPalette.update(alpha: alpha)
            self.eraserRenderer.setAlpha(alpha)
        }
    )

    private let brushRenderer = BrushDrawingRenderer()
    private let eraserRenderer = EraserDrawingRenderer()

    private var cancellables = Set<AnyCancellable>()

    init(
        dependencies: HandDrawingViewDependencies,
        fileSuffix: String = "zip",
        thumbnailFileName: String = "thumbnail.png"
    ) {
        self.dependencies = dependencies
        self.thumbnailFileName = thumbnailFileName
        self.fileList = FileList(fileSuffix: fileSuffix)
        self.undoableTextureLayers = .init(
            repository: dependencies.localTextureFileRepository
        )
        fileList.objectWillChange
            .sink { [weak self] _ in
                self?.objectWillChange.send()
            }
            .store(in: &cancellables)

        project.objectWillChange
            .sink { [weak self] _ in
                self?.objectWillChange.send()
            }
            .store(in: &cancellables)

        drawingTool.objectWillChange
            .sink { [weak self] _ in
                self?.objectWillChange.send()
            }
            .store(in: &cancellables)

        brushPalette.objectWillChange
            .sink { [weak self] _ in
                self?.objectWillChange.send()
            }
            .store(in: &cancellables)

        eraserPalette.objectWillChange
            .sink { [weak self] _ in
                self?.objectWillChange.send()
            }
            .store(in: &cancellables)

        undoableTextureLayers.objectWillChange
            .sink { [weak self] _ in
                self?.objectWillChange.send()
            }
            .store(in: &cancellables)

        drawingTool.$brushDiameter
            .sink { [weak self] diameter in
                self?.brushRenderer.setDiameter(diameter)
            }
            .store(in: &cancellables)

        drawingTool.$eraserDiameter
            .sink { [weak self] diameter in
                self?.eraserRenderer.setDiameter(diameter)
            }
            .store(in: &cancellables)

        prepareStagingDirectoryIfNeeded()
        bindCoreDataPersistence()
    }

    func onViewDidLoad(
        device: MTLDevice,
        commandQueue: MTLCommandQueue,
        undoRegister: TextureLayerUndoRegister,
        canvasView: TextureLayerCanvasView
    ) {
        undoableTextureLayers.setup(
            device: device,
            commandQueue: commandQueue,
            canvasView: canvasView
        )
        undoableTextureLayers.setUndo(undoRegister: undoRegister)

        fetchDataFromCoreDataIfAvailable()
    }

    /// Creates one default layer with an empty texture file and applies it as the current layer stack.
    func makeBlankLayer(
        textureSize: CGSize,
        device: MTLDevice,
        commandQueue: MTLCommandQueue
    ) async throws {
        let layer = TextureLayerModel(
            id: LayerId(),
            title: TimeStampFormatter.currentDate,
            alpha: 255,
            isVisible: true
        )
        try await dependencies.localTextureFileRepository.initializeTexture(
            id: layer.id,
            textureSize: textureSize,
            device: device,
            commandQueue: commandQueue
        )
        try undoableTextureLayers.setLayers(
            [layer],
            textureSize: textureSize
        )
    }

    /// Creates blank canvas textures and resets drawing tool / palettes.
    func makeBlankCanvas(
        device: MTLDevice,
        commandQueue: MTLCommandQueue
    ) async throws {
        try await makeBlankLayer(
            textureSize: undoableTextureLayers.textureSize,
            device: device,
            commandQueue: commandQueue
        )

        drawingTool.type = .brush
        drawingTool.brushDiameter = 8
        drawingTool.eraserDiameter = 8
        brushPalette.initializeData()
        eraserPalette.initializeData()
    }

    /// Configures renderers and drawing textures for the given canvas size.
    func setupDrawingRenderers(renderer: MTLRendering, textureSize: CGSize) {
        self.textureSize = textureSize

        brushRenderer.setup(renderer: renderer)
        eraserRenderer.setup(renderer: renderer)

        brushRenderer.initializeTextures(textureSize)
        eraserRenderer.initializeTextures(textureSize)
    }

    /// Applies the current palette values to the renderers and selects the drawing tool.
    func applyDrawingToolState(_ tool: DrawingToolType? = nil) {
        brushRenderer.setDiameter(drawingTool.brushDiameter)
        eraserRenderer.setDiameter(drawingTool.eraserDiameter)
        updateBrushColor()
        updateEraserAlpha()
        updateDrawingRenderer(tool ?? drawingTool.type)
    }

    func setOnCanvasUpdate(_ handler: @escaping @MainActor () async throws -> Void) {
        onCanvasUpdate = handler
    }

    func showActivityIndicator(_ isShown: Bool) {
        requestingShowActivityIndicator.send(isShown)
    }

    func showToast(_ message: ToastMessage) {
        requestingShowToast.send(message)
    }

    func showError(_ error: Error) {
        // A debounced stroke save is still running. The failure is transient—wait briefly and retry
        // so show a toast instead of a blocking alert.
        if TextureLayerCanvasDrawingPersistence.isSaveInProgressError(error) {
            showToast(.init(error: error))
            return
        }

        let nsError = error as NSError
        requestingShowAlert.send(
            nsError.localizedFailureReason ?? nsError.localizedDescription
        )
    }

    func updateDrawingRenderer(_ tool: DrawingToolType) {
        drawingTool.type = tool
        switch tool {
        case .brush:
            drawingRenderer.send(brushRenderer)
        case .eraser:
            drawingRenderer.send(eraserRenderer)
        }
    }

    func updateBrushColor() {
        brushRenderer.setColor(
            brushPalette.selectedColor
        )
    }

    func updateEraserAlpha() {
        eraserRenderer.setAlpha(
            eraserPalette.selectedAlpha
        )
    }

    // MARK: - File view actions

    func onTapCreate() {
        requestingCreateFile.send()
    }

    func onTapSave() {
        requestingSaveFile.send()
    }

    func onTapExportImageToPhotos() {
        requestingExportImageToPhotos.send()
    }

    func onTapRename(_ index: Int, _ newName: String) {
        requestingRenameFile.send((index, newName))
    }

    func onTapDeleteFile(_ index: Int) {
        requestingDeleteFile.send(index)
    }

    func onSelectFile(at index: Int) {
        guard let item = fileList.item(index) else { return }
        requestingLoadFile.send(fileURL(projectName: item.title))
    }

    func onTapClearCanvas() {
        requestingClearCanvas.send()
    }

    var resetZoomToolbarPresentation: ResetZoomToolbarPresentation {
        ResetZoomToolbarPresentation(matrix: canvasTransform)
    }

    func onTapResetCanvasTransform() {
        requestingResetCanvasTransform.send()
    }

    func onTapUndo() {
        requestingUndo.send()
    }

    func onTapRedo() {
        requestingRedo.send()
    }

    func updateUndoRedoButtonState(_ state: UndoRedoButtonState) {
        undoRedoButtonState = state
    }

    func setAllowsToolbarInteraction(_ allows: Bool) {
        allowsToolbarInteraction = allows
    }

    func updateCanvasTransform(_ matrix: CGAffineTransform) {
        canvasTransform = matrix
    }
}

extension HandDrawingViewModel {
    func toggleDrawingTool() {
        drawingTool.swapTool(drawingTool.type)
        updateDrawingRenderer(drawingTool.type)
    }

    var brushDiameterBinding: Binding<Int> {
        Binding(
            get: { self.drawingTool.brushDiameter },
            set: { self.drawingTool.brushDiameter = $0 }
        )
    }

    var eraserDiameterBinding: Binding<Int> {
        Binding(
            get: { self.drawingTool.eraserDiameter },
            set: { self.drawingTool.eraserDiameter = $0 }
        )
    }
}

private extension HandDrawingViewModel {

    func prepareStagingDirectoryIfNeeded() {
        let stagingRootURL = dependencies.documentsProjectFileStorage.stagingRootURL
        guard !FileManager.default.fileExists(atPath: stagingRootURL.path) else {
            return
        }
        do {
            try FileManager.createDirectory(stagingRootURL)
        } catch {
            fatalError("Failed to create TmpFolder staging directory: \(error)")
        }
    }

    /// Subscribes to domain model changes and debounces writes to `CoreData*Storage`.
    func bindCoreDataPersistence() {
        let debounce = coreDataSaveDebounceMilliseconds

        Publishers.Merge3(
            undoableTextureLayers.$layerModels.map { _ in () }.eraseToAnyPublisher(),
            undoableTextureLayers.$selectedLayerId.map { _ in () }.eraseToAnyPublisher(),
            undoableTextureLayers.$textureSize.map { _ in () }.eraseToAnyPublisher()
        )
        .debounce(for: .milliseconds(debounce), scheduler: RunLoop.main)
        .sink { [weak self] in
            guard let self else { return }
            Task { await self.dependencies.textureLayerStorage.save(from: self.undoableTextureLayers) }
        }
        .store(in: &cancellables)

        Publishers.Merge3(
            project.$currentProjectName.map { _ in () }.eraseToAnyPublisher(),
            project.$updatedAt.map { _ in () }.eraseToAnyPublisher(),
            project.$createdAt.map { _ in () }.eraseToAnyPublisher()
        )
        .debounce(for: .milliseconds(debounce), scheduler: RunLoop.main)
        .sink { [weak self] in
            guard let self else { return }
            Task { await self.dependencies.projectStorage.save(from: self.project) }
        }
        .store(in: &cancellables)

        Publishers.Merge3(
            drawingTool.$brushDiameter.map { _ in () }.eraseToAnyPublisher(),
            drawingTool.$eraserDiameter.map { _ in () }.eraseToAnyPublisher(),
            drawingTool.$type.map { _ in () }.eraseToAnyPublisher()
        )
        .debounce(for: .milliseconds(debounce), scheduler: RunLoop.main)
        .sink { [weak self] in
            guard let self else { return }
            Task { await self.dependencies.drawingToolStorage.save(from: self.drawingTool) }
        }
        .store(in: &cancellables)

        Publishers.Merge(
            brushPalette.$selectedIndex.map { _ in () }.eraseToAnyPublisher(),
            brushPalette.$items.map { _ in () }.eraseToAnyPublisher()
        )
        .debounce(for: .milliseconds(debounce), scheduler: RunLoop.main)
        .sink { [weak self] in
            guard let self else { return }
            Task { await self.dependencies.brushPaletteStorage.save(from: self.brushPalette) }
        }
        .store(in: &cancellables)

        Publishers.Merge(
            eraserPalette.$selectedIndex.map { _ in () }.eraseToAnyPublisher(),
            eraserPalette.$items.map { _ in () }.eraseToAnyPublisher()
        )
        .debounce(for: .milliseconds(debounce), scheduler: RunLoop.main)
        .sink { [weak self] in
            guard let self else { return }
            Task { await self.dependencies.eraserPaletteStorage.save(from: self.eraserPalette) }
        }
        .store(in: &cancellables)
    }
}
