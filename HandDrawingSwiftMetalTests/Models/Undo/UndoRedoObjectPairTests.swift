//
//  Created by Eisuke Kusachi
//

import Testing
import TextureLayerView

@testable import HandDrawingSwiftMetal

@MainActor
struct UndoRedoObjectPairTests {

    typealias Subject = UndoRedoObjectPair

    private let layer = TextureLayerModel.generate(title: "layer")

    @Test
    func `reversed swaps undo and redo objects`() {
        let undo = UndoTitleObject(layer: layer)
        let redo = UndoTitleObject(
            layer: .init(
                id: layer.id,
                title: "renamed",
                alpha: layer.alpha,
                isVisible: layer.isVisible
            )
        )
        let subject = Subject(
            undoObject: undo,
            redoObject: redo
        )
        let reversed = subject.reversed()

        #expect(reversed.undoObject === redo)
        #expect(reversed.redoObject === undo)
    }
}
