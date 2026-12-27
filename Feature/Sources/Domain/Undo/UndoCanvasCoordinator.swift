//
//  Created by Eisuke Kusachi
//

import CanvasView
import Combine
import Core
import Foundation
import MetalKit
import TextureLayerView

/// Orchestrates undo registration and undo/redo.
@MainActor
final class UndoCanvasCoordinator {

    private(set) var undoManager: UndoManager?

    var didChangeUndoState: AnyPublisher<Void, Never> {
        didChangeUndoStateSubject.eraseToAnyPublisher()
    }
    private let didChangeUndoStateSubject = PassthroughSubject<Void, Never>()

    private var undoDrawing: UndoDrawing?

    private let undoCanvasTarget: any UndoCanvasTarget

    private let textureLayersState: TextureLayersState

    /// Repository for undo textures. Kept in memory because undo needs fast access.
    private let inMemoryTextureRepository: MTLTextureRepositoryProtocol

    private var cancellables = Set<AnyCancellable>()

    private var subscribedUndoObjects = Set<ObjectIdentifier>()

    init(
        undoCanvasTarget: any UndoCanvasTarget,
        textureLayersState: TextureLayersState,
        inMemoryTextureRepository: MTLTextureRepositoryProtocol
    ) {
        self.undoCanvasTarget = undoCanvasTarget
        self.textureLayersState = textureLayersState
        self.inMemoryTextureRepository = inMemoryTextureRepository
        self.undoDrawing = .init(
            renderer: undoCanvasTarget.renderer,
            inMemoryRepository: inMemoryTextureRepository
        )
    }

    /// Connects later because `undoManager` may be unavailable at `init` when the view is not yet in the hierarchy.
    func attachUndoManagerIfNeeded(
        undoCount: Int,
        canvasUndoManager: UndoManager?
    ) {
        guard undoCount > 0 else {
            Core.Logger.info("Skipped attaching UndoManager because undoCount is zero.")
            return
        }
        guard undoManager == nil else {
            return
        }
        guard let canvasUndoManager else {
            Core.Logger.info("Skipped attaching UndoManager because canvasUndoManager is nil.")
            return
        }

        canvasUndoManager.levelsOfUndo = undoCount
        undoManager = canvasUndoManager

        didChangeUndoStateSubject.send()
    }
}

extension UndoCanvasCoordinator {
    func undo() {
        guard let undoManager else { return }
        undoManager.undo()
        didChangeUndoStateSubject.send()
    }
    func redo() {
        guard let undoManager else { return }
        undoManager.redo()
        didChangeUndoStateSubject.send()
    }

    func resetAll(with size: CGSize) async {
        await inMemoryTextureRepository.removeAll()
        undoDrawing?.initializeUndoTextures(textureSize: size)
        undoManager?.removeAllActions()
        cancellables.removeAll()
        subscribedUndoObjects.removeAll()

        didChangeUndoStateSubject.send()
    }
}

extension UndoCanvasCoordinator {
    /// Prepares undo by keeping the layer texture from before the stroke.
    func prepareRegisteringDrawingUndo() async {
        guard undoManager != nil else { return }
        await undoDrawing?.setUndoDrawing(
            texture: undoCanvasTarget.currentTexture
        )
    }

    /// Registers an undo object with `UndoManager` for drawing.
    func registerDrawingUndoAfterCommit() async throws {
        guard undoManager != nil else { return }
        guard
            let selectedLayer = textureLayersState.selectedLayerModel,
            let undoRedoObjectPair = try await undoDrawing?.pushUndoDrawingObject(
                selectedLayer: selectedLayer,
                texture: undoCanvasTarget.currentTexture
            )
        else {
            return
        }
        await registerUndo(.init(pair: undoRedoObjectPair))
    }

    /// Stores an optional in-memory texture from the payload, then registers with `UndoManager`.
    func registerUndo(_ payload: UndoRegisterPayload) async {
        guard undoManager != nil else { return }

        if let textureWithId = payload.textureWithId {
            do {
                try await inMemoryTextureRepository.addTexture(
                    newTexture: textureWithId.texture,
                    id: textureWithId.id
                )
            } catch {
                Core.Logger.error(error)
                return
            }
        }

        registerUndo(payload.pair)
    }
}

private extension UndoCanvasCoordinator {

    /// Registers an undo object with `UndoManager`. Redo re-registration calls this without storing textures again.
    func registerUndo(
        _ undoRedoObject: UndoRedoObjectPair
    ) {
        guard let undoManager else { return }

        subscribeDeinitIfNeeded(undoRedoObject.undoObject)
        subscribeDeinitIfNeeded(undoRedoObject.redoObject)

        undoManager.registerUndo(withTarget: self) { [weak self, undoRedoObject] _ in
            self?.performUndo(undoRedoObject.undoObject)

            // Redo Registration
            self?.registerUndo(undoRedoObject.reversed())
        }

        didChangeUndoStateSubject.send()
    }

    func performUndo(_ undoObject: UndoObject) {
        Task { [weak self] in
            if let undoObject = undoObject as? UndoDrawingObject {
                await self?.performDrawingUndo(undoObject)
            } else if let undoObject = undoObject as? UndoAdditionObject {
                await self?.performAdditionUndo(undoObject)
            } else if let undoObject = undoObject as? UndoDeletionObject {
                self?.performDeletionUndo(undoObject)
            } else if let undoObject = undoObject as? UndoSelectionObject {
                await self?.performSelectUndo(undoObject)
            } else if let undoObject = undoObject as? UndoMoveObject {
                self?.performMoveUndo(undoObject)
            } else if let undoObject = undoObject as? UndoAlphaObject {
                await self?.performAlphaUndo(undoObject)
            } else if let undoObject = undoObject as? UndoVisibilityObject {
                await self?.performVisibilityUndo(undoObject)
            } else if let undoObject = undoObject as? UndoTitleObject {
                await self?.performTitleUndo(undoObject)
            }
        }
    }

    func performDrawingUndo(
        _ undoObject: UndoDrawingObject
    ) async {
        guard
            let undoTextureId = undoObject.undoTextureId,
            let newTexture = try? await MTLTextureCreator.duplicateTexture(
                texture: inMemoryTextureRepository.texture(undoTextureId),
                renderer: undoCanvasTarget.renderer
            )
        else { return }

        do {
            let textureLayerId = undoObject.textureLayer.id
            textureLayersState.selectLayer(textureLayerId)

            let textureData = try await newTexture.data(
                device: undoCanvasTarget.renderer.device,
                commandQueue: undoCanvasTarget.renderer.commandQueue
            )

            try await undoCanvasTarget.saveTextureToLocal(
                layerId: textureLayerId,
                textureData: textureData
            )
            textureLayersState.updateLayerThumbnail(textureLayerId, thumbnail: newTexture.makeThumbnail())

            try? undoCanvasTarget.setCurrentTexture(newTexture)
            undoCanvasTarget.updateCanvasDisplay()

        } catch {
            Core.Logger.error(error)
        }
    }

    func performAdditionUndo(
        _ undoObject: UndoAdditionObject
    ) async {
        guard
            let undoTextureId = undoObject.undoTextureId,
            let newTexture = try? await MTLTextureCreator.duplicateTexture(
                texture: inMemoryTextureRepository.texture(undoTextureId),
                renderer: undoCanvasTarget.renderer
            )
        else { return }

        do {
            let textureData = try await newTexture.data(
                device: undoCanvasTarget.renderer.device,
                commandQueue: undoCanvasTarget.renderer.commandQueue
            )
            try await undoCanvasTarget.saveTextureToLocal(
                layerId: undoObject.textureLayer.id,
                textureData: textureData
            )

            textureLayersState.insertLayer(
                layer: undoObject.textureLayer,
                thumbnail: newTexture.makeThumbnail(),
                at: undoObject.insertIndex
            )

            try? await undoCanvasTarget.updateFullCanvas()

        } catch {
            Core.Logger.error(error)
        }
    }

    func performDeletionUndo(
        _ undoObject: UndoDeletionObject
    ) {
        guard
            let index = textureLayersState.layers.firstIndex(
                where: { $0.id == undoObject.textureLayer.id }
            )
        else {
           return
        }

        textureLayersState.removeLayer(layerIndexToDelete: index)

        Task {
            try? await undoCanvasTarget.updateFullCanvas()
        }
    }

    func performMoveUndo(
        _ undoObject: UndoMoveObject
    ) {
        textureLayersState.moveLayer(indices: undoObject.indices)

        Task {
            try? await undoCanvasTarget.updateFullCanvas()
        }
    }

    func performSelectUndo(
        _ undoObject: UndoSelectionObject
    ) async {
        textureLayersState.selectLayer(undoObject.textureLayer.id)

        try? await undoCanvasTarget.updateFullCanvas()
    }

    func performAlphaUndo(
        _ undoObject: UndoAlphaObject
    ) async {
        textureLayersState.update(
            undoObject.textureLayer.id,
            alpha: undoObject.textureLayer.alpha
        )

        undoCanvasTarget.updateCanvasDisplay()
    }

    func performVisibilityUndo(
        _ undoObject: UndoVisibilityObject
    ) async {
        textureLayersState.update(
            undoObject.textureLayer.id,
            isVisible: undoObject.textureLayer.isVisible
        )

        try? await undoCanvasTarget.updateFullCanvas()
    }

    func performTitleUndo(
        _ undoObject: UndoTitleObject
    ) async {
        textureLayersState.update(
            undoObject.textureLayer.id,
            title: undoObject.textureLayer.title
        )
    }

    func subscribeDeinitIfNeeded(_ undoObject: UndoObject) {
        let id = ObjectIdentifier(undoObject)
        guard subscribedUndoObjects.insert(id).inserted else { return }

        undoObject.deinitSubject
            .sink { [weak self] result in
                guard let self, let undoTextureId = result.undoTextureId else { return }
                Task { @MainActor in
                    try? await self.inMemoryTextureRepository.removeTexture(undoTextureId)
                }
            }
            .store(in: &cancellables)
    }
}
