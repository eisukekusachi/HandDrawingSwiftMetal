//
//  Created by Eisuke Kusachi
//

import CanvasView
import Combine
import Core
import UIKit
import TextureLayerView

/// A class that manages texture layers with undo functionality
@MainActor
final class UndoDrawing: ObservableObject {

    /// A repository that stores textures for undo operations.
    /// The textures are stored and managed in memory to avoid blocking the main thread.
    private var inMemoryRepository: MTLTextureRepositoryProtocol? = nil

    private var renderer: MTLRendering

    /// Holds the previous texture to support undoing drawings
    private var previousDrawingTextureForUndo: MTLTexture?

    /// Holds the previous alpha value to support undoing transparency changes
    private var previousAlphaForUndo: Int?

    private var cancellables = Set<AnyCancellable>()

    init(
        renderer: MTLRendering,
        inMemoryRepository: MTLTextureRepositoryProtocol?
    ) {
        self.renderer = renderer
        self.inMemoryRepository = inMemoryRepository
    }

    func initializeUndoTextures(
        textureSize: CGSize
    ) {
        // Create a texture for use in drawing undo operations
        previousDrawingTextureForUndo = renderer.makeTexture(textureSize)
    }

    func setUndoDrawing(
        texture: MTLTexture?
    ) async {
        await setDrawingUndoObject(texture: texture)
    }

    func pushUndoDrawingObject(
        selectedLayer: TextureLayerModel,
        texture: MTLTexture?
    ) async throws -> UndoRedoObjectPair? {
        guard let inMemoryRepository else { return nil }

        guard
            let undoTexture = try await MTLTextureCreator.duplicateTexture(
                texture: previousDrawingTextureForUndo,
                renderer: renderer
            )
        else {
            Core.Logger.error(String(format: String(localized: "Unable to find %@"), "undoTexture"))
            return nil
        }

        guard
            let redoTexture = try await MTLTextureCreator.duplicateTexture(
                texture: texture,
                renderer: renderer
            )
        else {
            Core.Logger.error(String(format: String(localized: "Unable to find %@"), "redoTexture"))
            return nil
        }

        let undoObject = UndoDrawingObject(
            layer: selectedLayer
        )
        let redoObject = UndoDrawingObject(
            layer: selectedLayer
        )

        guard
            let undoTextureId = undoObject.undoTextureId,
            let redoTextureId = redoObject.undoTextureId
        else { return nil }

        do {
            try await inMemoryRepository
                .addTexture(
                    newTexture: undoTexture,
                    id: undoTextureId
                )
            try await inMemoryRepository
                .addTexture(
                    newTexture: redoTexture,
                    id: redoTextureId
                )

            return .init(
                undoObject: undoObject,
                redoObject: redoObject
            )
        } catch {
            // No action on error
            Core.Logger.error(error)
        }

        return nil
    }
}

private extension UndoDrawing {

    func setDrawingUndoObject(
        texture: MTLTexture?
    ) async {
        guard
            let texture,
            let previousDrawingTextureForUndo
        else {
            Core.Logger.error(String(format: String(localized: "Unable to find %@"), "previousDrawingTextureForUndo"))
            return
        }

        do {
            try await renderer.copyTexture(
                srcTexture: texture,
                dstTexture: previousDrawingTextureForUndo,
            )
        } catch {
            // No action on error
            Core.Logger.error(error)
        }
    }
}
