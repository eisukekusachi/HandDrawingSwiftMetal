//
//  Created by Eisuke Kusachi
//

import CanvasView
import Core
import MetalKit
import TextureLayerView

@MainActor
final class TextureLayerUndoRegister {

    private let device: MTLDevice

    /// Holds the `MTLTexture` copied for undo. Kept in memory because undo needs fast access.
    private let inMemoryRepository: MTLTextureRepositoryProtocol

    /// Texture data for the current layer. Adding or removing a layer copies it into an `MTLTexture` for undo.
    private let textureRepository: MTLTextureDataRepositoryProtocol

    private let onRegisterUndo: ((UndoRedoObjectPair) -> Void)?

    private let showError: (Error) -> Void

    private var previousAlpha: Int?

    init(
        device: MTLDevice,
        inMemoryRepository: MTLTextureRepositoryProtocol,
        textureRepository: MTLTextureDataRepositoryProtocol,
        onRegisterUndo: ((UndoRedoObjectPair) -> Void)? = nil,
        showError: @escaping (Error) -> Void = { _ in }
    ) {
        self.device = device
        self.inMemoryRepository = inMemoryRepository
        self.textureRepository = textureRepository
        self.onRegisterUndo = onRegisterUndo
        self.showError = showError
    }

    func addLayer(in state: TextureLayersState) async {
        guard
            let layerId = state.selectedLayerId,
            let layerIndex = state.selectedLayerIndex,
            let layer = state.selectedLayerModel
        else { return }

        let newTexture: MTLTexture
        do {
            newTexture = try await textureRepository.duplicatedTexture(
                layerId,
                textureSize: state.textureSize,
                device: device
            )
        } catch {
            showError(error)
            return
        }

        await registerAdditionUndo(
            newTexture: newTexture,
            undoRedoObject: .init(
                undoObject: UndoDeletionObject(
                    layerToBeDeleted: layer
                ),
                redoObject: UndoAdditionObject(
                    layerToBeAdded: layer,
                    at: layerIndex
                )
            )
        )
    }

    func removeLayer(
        in state: TextureLayersState,
        id: LayerId,
        _ perform: () async throws -> Bool
    ) async throws -> Bool {
        guard
            let layer = state.layer(id),
            let layerIndex = state.layerModels.firstIndex(where: { $0.id == id })
        else { return false }

        let texture: MTLTexture
        do {
            texture = try await textureRepository.duplicatedTexture(
                layer.id,
                textureSize: state.textureSize,
                device: device
            )
        } catch {
            showError(error)
            return false
        }

        guard try await perform() else { return false }

        try await registerDeletionUndo(
            restorationTexture: texture,
            undoRedoObject: .init(
                undoObject: UndoAdditionObject(
                    layerToBeAdded: layer,
                    at: layerIndex
                ),
                redoObject: UndoDeletionObject(
                    layerToBeDeleted: layer
                )
            )
        )
        return true
    }

    func renameLayer(
        in state: TextureLayersState,
        id: LayerId,
        title: String,
        perform: () throws -> Void
    ) rethrows {
        guard let undoLayer = state.layer(id) else { return }

        try perform()

        guard let redoLayer = state.layer(id) else { return }

        onRegisterUndo?(
            .init(
                undoObject: UndoTitleObject(
                    layer: undoLayer
                ),
                redoObject: UndoTitleObject(
                    layer: redoLayer
                )
            )
        )
    }

    func changeVisibility(
        in state: TextureLayersState,
        id: LayerId,
        isVisible: Bool,
        perform: () async throws -> Void
    ) async rethrows {
        guard let undoLayer = state.layer(id) else { return }

        try await perform()

        guard let redoLayer = state.layer(id) else { return }

        onRegisterUndo?(
            .init(
                undoObject: UndoVisibilityObject(
                    layer: undoLayer
                ),
                redoObject: UndoVisibilityObject(
                    layer: redoLayer
                )
            )
        )
    }

    func selectLayer(
        in state: TextureLayersState,
        id: LayerId,
        perform: () async throws -> Void
    ) async rethrows {
        guard let undoLayer = state.selectedLayerModel else { return }

        try await perform()

        guard let redoLayer = state.selectedLayerModel else { return }

        onRegisterUndo?(
            .init(
                undoObject: UndoSelectionObject(
                    layer: undoLayer
                ),
                redoObject: UndoSelectionObject(
                    layer: redoLayer
                )
            )
        )
    }

    func moveLayer(
        in state: TextureLayersState,
        source: IndexSet,
        destination: Int,
        perform: () async throws -> Void
    ) async rethrows {
        guard let layer = state.selectedLayerModel else { return }

        try await perform()

        let redoObject = UndoMoveObject(
            indices: .init(sourceIndexSet: source, destinationIndex: destination),
            selectedLayerId: layer.id,
            layer: layer
        )

        onRegisterUndo?(
            .init(
                undoObject: redoObject.reversedObject,
                redoObject: redoObject
            )
        )
    }

    func alphaSliderDraggingChanged(
        in state: TextureLayersState,
        _ isDragging: Bool
    ) {
        if isDragging {
            previousAlpha = state.selectedLayerModel?.alpha
        } else {
            guard
                let item = state.selectedLayerModel,
                let previousAlpha
            else { return }
            onRegisterUndo?(
                .init(
                    undoObject: UndoAlphaObject(
                        layer: item,
                        alpha: previousAlpha
                    ),
                    redoObject: UndoAlphaObject(
                        layer: item,
                        alpha: item.alpha
                    )
                )
            )
        }
    }
}

private extension TextureLayerUndoRegister {

    func registerAdditionUndo(
        newTexture: MTLTexture?,
        undoRedoObject: UndoRedoObjectPair
    ) async {
        guard
            let newTexture,
            let undoTextureId = undoRedoObject.redoObject.undoTextureId
        else {
            return
        }

        do {
            try await inMemoryRepository
                .addTexture(
                    newTexture: newTexture,
                    id: undoTextureId
                )

            onRegisterUndo?(
                undoRedoObject
            )

        } catch {
            Core.Logger.error(error)
        }
    }

    func registerDeletionUndo(
        restorationTexture: MTLTexture,
        undoRedoObject: UndoRedoObjectPair
    ) async throws {
        guard let undoTextureId = undoRedoObject.undoObject.undoTextureId else {
            return
        }

        do {
            try await inMemoryRepository
                .addTexture(
                    newTexture: restorationTexture,
                    id: undoTextureId
                )

            onRegisterUndo?(
                undoRedoObject
            )
        } catch {
            Core.Logger.error(error)
        }
    }
}
