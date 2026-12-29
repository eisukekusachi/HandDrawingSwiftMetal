//
//  Created by Eisuke Kusachi
//

import CanvasView
import Combine
import Core
import Metal
import UIKit
import SwiftUI

/// Bridges SwiftUI and UIKit by hosting `TextureLayerCanvasView` in the SwiftUI hierarchy.
@MainActor
struct HandDrawingViewRepresentable: UIViewRepresentable {

    @ObservedObject var viewModel: HandDrawingViewModel

    let projectConfiguration: ProjectConfiguration

    private var canvasConfiguration: CanvasConfiguration {
        projectConfiguration.canvasConfiguration
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(viewModel: viewModel)
    }

    func makeUIView(context: Context) -> TextureLayerCanvasView {
        guard let device = MTLCreateSystemDefaultDevice() else {
            fatalError(String(localized: "Metal is not supported on this device", bundle: .module))
        }
        guard let commandQueue = device.makeCommandQueue() else {
            fatalError(String(localized: "Failed to initialize CanvasView", bundle: .module))
        }

        let renderer = MTLRenderer(device: device, commandQueue: commandQueue)
        let dependencies = TextureLayerCanvasViewDependencies(
            textureLayers: viewModel.undoableTextureLayers,
            localTextureFileRepository: viewModel.dependencies.localTextureFileRepository,
            renderer: renderer
        )
        let canvasView = TextureLayerCanvasView(
            dependencies: dependencies,
            device: device,
            configuration: canvasConfiguration,
            onUpdateLayerThumbnail: { [weak viewModel] id, thumbnail in
                DispatchQueue.main.async {
                    viewModel?.undoableTextureLayers.updateLayerThumbnail(id, thumbnail: thumbnail)
                }
            }
        )

        context.coordinator.attach(
            canvasView: canvasView,
            viewModel: viewModel,
            device: device,
            commandQueue: commandQueue
        )

        Task { @MainActor in
            defer { viewModel.showActivityIndicator(false) }
            viewModel.showActivityIndicator(true)

            context.coordinator.finishCanvasViewDidLoad(
                viewModel: viewModel,
                device: device,
                commandQueue: commandQueue
            )

            do {
                let textureSize = try await viewModel.setupTextureLayers(
                    fallbackTextureSize: canvasConfiguration.textureSize,
                    device: device,
                    commandQueue: commandQueue
                )
                try await canvasView.initializeCanvas(
                    textureSize
                )
                context.coordinator.undoCoordinator?.attachUndoManagerIfNeeded(
                    undoCount: projectConfiguration.undoCount,
                    canvasUndoManager: canvasView.undoManager
                )
                await context.coordinator.undoCoordinator?.resetAll(with: textureSize)
                viewModel.setupDrawingRenderers(
                    renderer: canvasView.renderer,
                    textureSize: textureSize
                )
                viewModel.applyDrawingToolState()
                await viewModel.updateThumbnails(device: device)
            } catch {
                fatalError(String(localized: "Failed to initialize CanvasView", bundle: .module))
            }
        }

        return canvasView
    }

    func updateUIView(_ uiView: TextureLayerCanvasView, context: Context) {
        DispatchQueue.main.async {
            context.coordinator.undoCoordinator?.attachUndoManagerIfNeeded(
                undoCount: projectConfiguration.undoCount,
                canvasUndoManager: uiView.undoManager
            )
        }
    }

    /// Subscribes to ViewModel request subjects and performs canvas I/O on `canvasView`.
    @MainActor
    class Coordinator {
        weak var canvasView: TextureLayerCanvasView?
        private weak var viewModel: HandDrawingViewModel?
        private var cancellables = Set<AnyCancellable>()

        fileprivate var undoCoordinator: UndoCanvasCoordinator?

        private var textureLayerUndoRegister: TextureLayerUndoRegister?

        init(viewModel: HandDrawingViewModel) {
            self.viewModel = viewModel
            bindViewModelEvents(viewModel: viewModel)
        }

        func attach(
            canvasView: TextureLayerCanvasView,
            viewModel: HandDrawingViewModel,
            device: MTLDevice,
            commandQueue: MTLCommandQueue
        ) {
            self.canvasView = canvasView

            let undoCoordinator = UndoCanvasCoordinator(
                undoCanvasTarget: canvasView,
                textureLayersState: viewModel.undoableTextureLayers,
                inMemoryTextureRepository: viewModel.dependencies.inMemoryTextureRepository
            )
            self.undoCoordinator = undoCoordinator

            textureLayerUndoRegister = TextureLayerUndoRegister(
                device: device,
                textureRepository: viewModel.dependencies.localTextureFileRepository,
                onRegisterUndo: { [weak undoCoordinator] payload in
                    Task {
                        await undoCoordinator?.registerUndo(payload)
                    }
                },
                showError: { [weak viewModel] error in
                    viewModel?.showError(error)
                }
            )

            bindCanvasUpdate(to: viewModel, canvasView: canvasView)
            bindDrawingUndo(canvasView: canvasView, undoCoordinator: undoCoordinator)
            bindUndoControls(
                viewModel: viewModel,
                undoCoordinator: undoCoordinator
            )
            bindCanvasInteractionLock(canvasView: canvasView, viewModel: viewModel)
        }

        func finishCanvasViewDidLoad(
            viewModel: HandDrawingViewModel,
            device: MTLDevice,
            commandQueue: MTLCommandQueue
        ) {
            guard
                let canvasView,
                let textureLayerUndoRegister
            else {
                return
            }
            viewModel.onViewDidLoad(
                device: device,
                commandQueue: commandQueue,
                undoRegister: textureLayerUndoRegister,
                canvasView: canvasView
            )
        }

        func bindDrawingUndo(
            canvasView: TextureLayerCanvasView,
            undoCoordinator: UndoCanvasCoordinator
        ) {
            canvasView.strokeLifecyclePhase
                .scan((StrokeLifecycle.idle, StrokeLifecycle.idle)) { previous, current in
                    (previous.1, current)
                }
                .sink { [weak undoCoordinator] previous, current in
                    if previous == .idle, current == .drawing {
                        Task {
                            await undoCoordinator?.prepareRegisteringDrawingUndo()
                        }
                    }
                }
                .store(in: &cancellables)

            canvasView.strokeSessionDidCommit
                .receive(on: DispatchQueue.main)
                .sink { [weak undoCoordinator] in
                    Task {
                        do {
                            try await undoCoordinator?.registerDrawingUndoAfterCommit()
                        } catch {
                            // Log only: a failed drawing undo must not interrupt drawing with an alert.
                            Core.Logger.error(error)
                        }
                    }
                }
                .store(in: &cancellables)
        }

        func bindUndoControls(
            viewModel: HandDrawingViewModel,
            undoCoordinator: UndoCanvasCoordinator
        ) {
            undoCoordinator.didChangeUndoState
                .sink { [weak self, weak undoCoordinator, weak viewModel] in
                    guard let self, let undoCoordinator, let viewModel else { return }
                    DispatchQueue.main.async {
                        self.publishUndoRedoButtonState(
                            undoCoordinator: undoCoordinator,
                            viewModel: viewModel
                        )
                    }
                }
                .store(in: &cancellables)

            viewModel.requestingUndo
                .sink { [weak undoCoordinator] in
                    undoCoordinator?.undo()
                }
                .store(in: &cancellables)

            viewModel.requestingRedo
                .sink { [weak undoCoordinator] in
                    undoCoordinator?.redo()
                }
                .store(in: &cancellables)
        }

        /// Locks toolbar controls during canvas pan/pinch only (HD also locks while stroking;
        /// skipping stroke avoids visible gray flicker during drawing in SwiftUI).
        func bindCanvasInteractionLock(
            canvasView: TextureLayerCanvasView,
            viewModel: HandDrawingViewModel
        ) {
            canvasView.transformLifecyclePhase
                .map(\.isActive)
                .map { !$0 }
                .removeDuplicates()
                .sink { [weak viewModel] allows in
                    guard let viewModel else { return }
                    DispatchQueue.main.async {
                        viewModel.setAllowsToolbarInteraction(allows)
                    }
                }
                .store(in: &cancellables)
        }

        func publishUndoRedoButtonState(
            undoCoordinator: UndoCanvasCoordinator,
            viewModel: HandDrawingViewModel
        ) {
            guard let undoManager = undoCoordinator.undoManager else { return }
            viewModel.updateUndoRedoButtonState(
                .init(undoManager)
            )
        }

        func bindCanvasUpdate(to viewModel: HandDrawingViewModel, canvasView: TextureLayerCanvasView) {
            self.viewModel = viewModel

            canvasView.canvasTransform
                .sink { [weak viewModel] matrix in
                    guard let viewModel else { return }
                    DispatchQueue.main.async {
                        viewModel.updateCanvasTransform(matrix)
                    }
                }
                .store(in: &cancellables)

            viewModel.requestingResetCanvasTransform
                .sink { [weak canvasView] in
                    canvasView?.resetTransforming()
                }
                .store(in: &cancellables)

            viewModel.setOnCanvasUpdate { [weak self, weak viewModel, weak canvasView] in
                guard let self, let viewModel, let canvasView else { return }

                let textureSize = viewModel.undoableTextureLayers.textureSize

                try await canvasView.initializeCanvas(textureSize)
                await self.undoCoordinator?.resetAll(with: textureSize)
                await viewModel.updateThumbnails(device: canvasView.sharedDevice)
                viewModel.setupDrawingRenderers(
                    renderer: canvasView.renderer,
                    textureSize: textureSize
                )
                viewModel.applyDrawingToolState()
            }
        }

        private func bindViewModelEvents(viewModel: HandDrawingViewModel) {
            viewModel.drawingRenderer
                .sink { [weak self] renderer in
                    self?.canvasView?.setDrawingRenderer(
                        renderer
                    )
                }
                .store(in: &cancellables)

            viewModel.requestingCreateFile
                .sink { [weak self, weak viewModel] in
                    viewModel?.showActivityIndicator(true)
                    Task { @MainActor [weak self, weak viewModel] in
                        defer { viewModel?.showActivityIndicator(false) }

                        guard let canvasView = self?.canvasView else { return }
                        do {
                            try canvasView.throwIfUnsavedDrawing()
                            try await viewModel?.createFile(
                                fileName: TimeStampFormatter.currentFileName,
                                device: canvasView.sharedDevice,
                                commandQueue: canvasView.sharedCommandQueue
                            )
                            viewModel?.isShowingFileView = false
                            viewModel?.showToast(.success)
                        } catch {
                            viewModel?.showError(error)
                        }
                    }
                }
                .store(in: &cancellables)

            viewModel.requestingSaveFile
                .sink { [weak self, weak viewModel] in
                    viewModel?.showActivityIndicator(true)
                    Task { @MainActor [weak self, weak viewModel] in
                        defer { viewModel?.showActivityIndicator(false) }

                        guard
                            let canvasView = self?.canvasView,
                            let viewModel
                        else { return }
                        do {
                            try canvasView.throwIfUnsavedDrawing()
                            try await viewModel.saveFile(
                                thumbnail: canvasView.thumbnail,
                                zipFileURL: viewModel.fileURL(
                                    projectName: viewModel.project.currentProjectName
                                )
                            )
                            viewModel.showToast(.success)
                        } catch {
                            viewModel.showError(error)
                        }
                    }
                }
                .store(in: &cancellables)

            viewModel.requestingExportImageToPhotos
                .sink { [weak self, weak viewModel] in
                    Task { @MainActor [weak self, weak viewModel] in
                        guard
                            let canvasView = self?.canvasView,
                            let viewModel,
                            let image = canvasView.canvasTexture?.uiImage
                        else { return }
                        do {
                            try await PhotosAlbumImage.save(image)
                            viewModel.showToast(.success)
                        } catch {
                            viewModel.showError(error)
                        }
                    }
                }
                .store(in: &cancellables)

            viewModel.requestingLoadFile
                .sink { [weak self, weak viewModel] zipFileURL in
                    viewModel?.showActivityIndicator(true)
                    Task { @MainActor [weak self, weak viewModel] in
                        defer { viewModel?.showActivityIndicator(false) }

                        guard let canvasView = self?.canvasView else { return }
                        do {
                            try canvasView.throwIfUnsavedDrawing()
                            try await viewModel?.loadFile(zipFileURL: zipFileURL)
                            viewModel?.isShowingFileView = false
                            viewModel?.showToast(.success)
                        } catch {
                            viewModel?.showError(error)
                        }
                    }
                }
                .store(in: &cancellables)

            viewModel.requestingRenameFile
                .sink { @MainActor [weak viewModel] index, newName in
                    guard let viewModel else { return }
                    do {
                        try viewModel.renameFile(index: index, newName: newName)
                    } catch {
                        viewModel.showError(error)
                    }
                }
                .store(in: &cancellables)

            viewModel.requestingDeleteFile
                .sink { @MainActor [weak viewModel] index in
                    guard let viewModel else { return }
                    do {
                        try viewModel.deleteFile(index: index)
                    } catch {
                        viewModel.showError(error)
                    }
                }
                .store(in: &cancellables)

            viewModel.requestingClearCanvas
                .sink { [weak self, weak viewModel] in
                    viewModel?.showActivityIndicator(true)
                    Task { @MainActor [weak self, weak viewModel] in
                        defer { viewModel?.showActivityIndicator(false) }

                        guard let canvasView = self?.canvasView else { return }
                        do {
                            try canvasView.throwIfUnsavedDrawing()
                            try await viewModel?.clearCanvas(
                                device: canvasView.sharedDevice,
                                commandQueue: canvasView.sharedCommandQueue
                            )
                            viewModel?.isShowingFileView = false
                        } catch {
                            viewModel?.showError(error)
                        }
                    }
                }
                .store(in: &cancellables)
        }
    }
}
