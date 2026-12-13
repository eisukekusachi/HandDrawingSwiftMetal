//
//  Created by Eisuke Kusachi
//

import Testing
import TextureLayerView

@testable import HandDrawingSwiftMetal

@MainActor
struct UndoRedoObjectPairTests {

    typealias Subject = UndoRedoObjectPair

    @Test
    func `reversed swaps undo and redo objects`() {
        let layer: TextureLayerModel = .generate(title: "layer0")
        let undo: UndoTitleObject = .init(layer: layer)
        let redo: UndoTitleObject = .init(
            layer: .init(
                id: layer.id,
                title: "layer1",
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
