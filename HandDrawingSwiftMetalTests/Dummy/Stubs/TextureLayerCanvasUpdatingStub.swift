//
//  Created by Eisuke Kusachi
//

@testable import HandDrawingSwiftMetal

@MainActor
final class TextureLayerCanvasUpdatingStub: TextureLayerCanvasUpdating {

    /// Keeps instances alive when passed inline into `setup(canvasView:)`, which stores a weak reference.
    private static var retainedInstances: [TextureLayerCanvasUpdatingStub] = []

    var unsavedDrawingError: (any Error)?

    init() {
        Self.retainedInstances.append(self)
    }

    func throwIfUnsavedDrawing() throws {
        if let unsavedDrawingError { throw unsavedDrawingError }
    }

    func updateFullCanvas() async throws {}

    func updateCanvasDisplay() {}
}