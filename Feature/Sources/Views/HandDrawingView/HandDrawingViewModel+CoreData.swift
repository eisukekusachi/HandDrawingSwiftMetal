//
//  Created by Eisuke Kusachi
//

import CanvasView
import Core
import Foundation
import Metal

extension HandDrawingViewModel {

    /// Best-effort restore of palettes and project dates from Core Data.
    /// Missing entities are skipped; read failures are logged and do not propagate.
    func fetchDataFromCoreDataIfAvailable() {
        do {
            if let projectEntity = try dependencies.projectStorage.fetch() {
                project.apply(projectEntity)
            }
            try dependencies.drawingToolStorage.load(into: drawingTool)
            try dependencies.brushPaletteStorage.load(into: brushPalette)
            try dependencies.eraserPaletteStorage.load(into: eraserPalette)
        } catch {
            Core.Logger.error(error)
        }
    }

    /// Restores last-session layers, or makes a blank layer when there is no previous session or files are invalid.
    func setupTextureLayers(
        fallbackTextureSize: CGSize,
        device: MTLDevice,
        commandQueue: MTLCommandQueue
    ) async throws -> CGSize {
        if let textureSize = try? setupTextureLayersFromCoreData() {
            return textureSize
        }
        try await makeBlankLayer(
            textureSize: fallbackTextureSize,
            device: device,
            commandQueue: commandQueue
        )
        return fallbackTextureSize
    }
}

private extension HandDrawingViewModel {

    /// Layer pixels from the last session are already in the local texture directory; labels (id, name, order, size) are in Core Data.
    /// Confirms the files exist and match the texture size, then puts that metadata on the layer list.
    /// Returns `nil` when there is no previous session metadata.
    func setupTextureLayersFromCoreData() throws -> CGSize? {
        guard let entity = try dependencies.textureLayerStorage.fetch() else {
            return nil
        }
        let snapshot = TextureLayersSnapshot(entity: entity)
        try dependencies.localTextureFileRepository.validateTextureFilesInLocalDirectory(
            ids: snapshot.layers.map(\.id),
            textureSize: snapshot.textureSize
        )
        try undoableTextureLayers.setLayers(snapshot)
        return snapshot.textureSize
    }
}