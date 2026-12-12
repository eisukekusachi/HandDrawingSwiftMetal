//
//  Created by Eisuke Kusachi
//

import CanvasView
import Core
import MetalKit
import Testing
import TextureLayerView

@testable import HandDrawingSwiftMetal

@MainActor
struct UndoCanvasCoordinatorTests {

    typealias Subject = UndoCanvasCoordinator

    @Test
    func `Does not attach when undoCount is zero`() throws {
        let device = try #require(MTLCreateSystemDefaultDevice())
        let commandQueue = try #require(device.makeCommandQueue())
        let undoCanvasTarget = UndoCanvasTargetStub(
            renderer: MTLRenderer(device: device, commandQueue: commandQueue)
        )

        let subject = Subject(
            undoCanvasTarget: undoCanvasTarget,
            textureLayersState: .init(),
            inMemoryTextureRepository: InMemoryTextureRepositoryStub()
        )

        let canvasUndoManager = UndoManager()

        subject.attachUndoManagerIfNeeded(undoCount: 0, canvasUndoManager: canvasUndoManager)

        #expect(subject.undoManager == nil)
    }

    @Test
    func `Does not attach when canvas undo manager is nil`() throws {
        let device = try #require(MTLCreateSystemDefaultDevice())
        let commandQueue = try #require(device.makeCommandQueue())
        let undoCanvasTarget = UndoCanvasTargetStub(
            renderer: MTLRenderer(device: device, commandQueue: commandQueue)
        )

        let subject = Subject(
            undoCanvasTarget: undoCanvasTarget,
            textureLayersState: .init(),
            inMemoryTextureRepository: InMemoryTextureRepositoryStub()
        )

        subject.attachUndoManagerIfNeeded(undoCount: 12, canvasUndoManager: nil)

        #expect(subject.undoManager == nil)
    }

    @Test
    func `Attaches canvas undo manager and sets levelsOfUndo`() throws {
        let device = try #require(MTLCreateSystemDefaultDevice())
        let commandQueue = try #require(device.makeCommandQueue())
        let undoCanvasTarget = UndoCanvasTargetStub(
            renderer: MTLRenderer(device: device, commandQueue: commandQueue)
        )

        let subject = Subject(
            undoCanvasTarget: undoCanvasTarget,
            textureLayersState: .init(),
            inMemoryTextureRepository: InMemoryTextureRepositoryStub()
        )

        let canvasUndoManager = UndoManager()

        subject.attachUndoManagerIfNeeded(undoCount: 12, canvasUndoManager: canvasUndoManager)

        #expect(subject.undoManager === canvasUndoManager)
        #expect(canvasUndoManager.levelsOfUndo == 12)
    }

    @Test
    func `Does not replace an existing undo manager`() throws {
        let device = try #require(MTLCreateSystemDefaultDevice())
        let commandQueue = try #require(device.makeCommandQueue())
        let undoCanvasTarget = UndoCanvasTargetStub(
            renderer: MTLRenderer(device: device, commandQueue: commandQueue)
        )

        let subject = Subject(
            undoCanvasTarget: undoCanvasTarget,
            textureLayersState: .init(),
            inMemoryTextureRepository: InMemoryTextureRepositoryStub()
        )

        let first = UndoManager()
        subject.attachUndoManagerIfNeeded(undoCount: 8, canvasUndoManager: first)

        let second = UndoManager()
        subject.attachUndoManagerIfNeeded(undoCount: 12, canvasUndoManager: second)

        #expect(subject.undoManager === first)
        #expect(second.levelsOfUndo == 0)
    }
}
