//
//  Created by Eisuke Kusachi
//

import CanvasView
import Core
import MetalKit
import TextureLayerView

/// Registers undo for texture-layer operations on `TextureLayersState`.
///
/// Builds `UndoRegisterPayload` (an `UndoRedoObjectPair`, and optionally `TextureWithId` for `addLayer` / `removeLayer`
/// using on-disk layer files as the source) and delivers it via `onRegisterUndo`. `UndoCanvasCoordinator` performs
/// in-memory storage and `UndoManager` registration.
@MainActor
final class TextureLayerUndoRegister {

    private let device: MTLDevice

    /// On-disk layer files. Source for texture copies in `addLayer` / `removeLayer` undo payloads.
    private let textureRepository: MTLTextureDataRepositoryProtocol

    private let onRegisterUndo: ((UndoRegisterPayload) -> Void)?

    private let showError: (Error) -> Void

    private var previousAlpha: Int?

    init(
        device: MTLDevice,
        textureRepository: MTLTextureDataRepositoryProtocol,
        onRegisterUndo: ((UndoRegisterPayload) -> Void)? = nil,
        showError: @escaping (Error) -> Void = { _ in }
    ) {
        self.device = device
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

        let pair = UndoRedoObjectPair(
            undoObject: UndoDeletionObject(
                layerToBeDeleted: layer
            ),
            redoObject: UndoAdditionObject(
                layerToBeAdded: layer,
                at: layerIndex
            )
        )
        guard let textureId = pair.redoObject.undoTextureId else { return }

        onRegisterUndo?(
            .init(
                pair: pair,
                textureWithId: .init(texture: newTexture, id: textureId)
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

        let pair = UndoRedoObjectPair(
            undoObject: UndoAdditionObject(
                layerToBeAdded: layer,
                at: layerIndex
            ),
            redoObject: UndoDeletionObject(
                layerToBeDeleted: layer
            )
        )
        guard let textureId = pair.undoObject.undoTextureId else { return true }

        onRegisterUndo?(
            .init(
                pair: pair,
                textureWithId: .init(texture: texture, id: textureId)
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
                pair: .init(
                    undoObject: UndoTitleObject(
                        layer: undoLayer
                    ),
                    redoObject: UndoTitleObject(
                        layer: redoLayer
                    )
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
                pair: .init(
                    undoObject: UndoVisibilityObject(
                        layer: undoLayer
                    ),
                    redoObject: UndoVisibilityObject(
                        layer: redoLayer
                    )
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
                pair: .init(
                    undoObject: UndoSelectionObject(
                        layer: undoLayer
                    ),
                    redoObject: UndoSelectionObject(
                        layer: redoLayer
                    )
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
                pair: .init(
                    undoObject: redoObject.reversedObject,
                    redoObject: redoObject
                )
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
                    pair: .init(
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
            )
        }
    }
}
