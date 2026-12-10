//
//  Created by Eisuke Kusachi
//

import Core
import Foundation
import TextureLayerView

/// `TextureLayersState` that records layer edits for undo.
@MainActor
final class TextureLayersUndoableState: TextureLayersState {

    private var undoRegister: TextureLayerUndoRegister?

    func setUndo(undoRegister: TextureLayerUndoRegister) {
        self.undoRegister = undoRegister
    }

    override func addLayer() async throws {
        guard let undoRegister else {
            throw NSError(
                title: String(localized: "Error"),
                message: String(localized: "Undo is not set")
            )
        }
        let count = layerModels.count
        try await super.addLayer()
        guard layerModels.count > count else { return }
        await undoRegister.addLayer(in: self)
    }

    override func removeLayer(id: LayerId) async throws -> Bool {
        guard let undoRegister else {
            throw NSError(
                title: String(localized: "Error"),
                message: String(localized: "Undo is not set")
            )
        }
        return try await undoRegister.removeLayer(in: self, id: id) {
            try await super.removeLayer(id: id)
        }
    }

    override func renameLayer(id: LayerId, title: String) throws {
        guard let undoRegister else {
            throw NSError(
                title: String(localized: "Error"),
                message: String(localized: "Undo is not set")
            )
        }
        try undoRegister.renameLayer(in: self, id: id, title: title) {
            try super.renameLayer(id: id, title: title)
        }
    }

    override func moveLayers(from source: IndexSet, to destination: Int) async throws {
        guard let undoRegister else {
            throw NSError(
                title: String(localized: "Error"),
                message: String(localized: "Undo is not set")
            )
        }
        try await undoRegister.moveLayer(in: self, source: source, destination: destination) {
            try await super.moveLayers(from: source, to: destination)
        }
    }

    override func selectLayer(id: LayerId) async throws {
        guard let undoRegister else {
            throw NSError(
                title: String(localized: "Error"),
                message: String(localized: "Undo is not set")
            )
        }
        try await undoRegister.selectLayer(in: self, id: id) {
            try await super.selectLayer(id: id)
        }
    }

    override func setVisibility(id: LayerId, isVisible: Bool) async throws {
        guard let undoRegister else {
            throw NSError(
                title: String(localized: "Error"),
                message: String(localized: "Undo is not set")
            )
        }
        try await undoRegister.changeVisibility(in: self, id: id, isVisible: isVisible) {
            try await super.setVisibility(id: id, isVisible: isVisible)
        }
    }

    override func setAlphaSliderDragging(_ isDragging: Bool) {
        undoRegister?.alphaSliderDraggingChanged(in: self, isDragging)
    }
}