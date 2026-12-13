//
//  Created by Eisuke Kusachi
//

import CoreGraphics
import MetalKit
import Testing
import TextureLayerView
@testable import HandDrawingSwiftMetal

@MainActor
struct TextureLayersUndoableStateTests {

    typealias Subject = TextureLayersUndoableState

    private enum Layer {
        static let layer0: TextureLayerModel = .generate(title: "layer0", isVisible: true)
        static let layer1: TextureLayerModel = .generate(title: "layer1", isVisible: true)
        static let layer2: TextureLayerModel = .generate(title: "layer2", isVisible: true)
    }

    @MainActor
    struct WhenUndoIsNotSet {

        @Test
        func `Confirms addLayer succeeds without registering undo when undo is not set`() async throws {
            let subject: Subject = .init(repository: TextureRepositoryStub())
            try subject.setLayers(
                [Layer.layer0],
                textureSize: TestUtils.randomSize()
            )

            let device = try #require(MTLCreateSystemDefaultDevice())
            subject.setup(
                device: device,
                commandQueue: try #require(device.makeCommandQueue()),
                canvasView: TextureLayerCanvasUpdatingStub()
            )

            try await subject.addLayer()

            #expect(subject.layers.count == 2)
        }

        @Test
        func `Confirms renameLayer succeeds without registering undo when undo is not set`() throws {
            let subject: Subject = .init()
            try subject.setLayers(
                [Layer.layer0, Layer.layer1],
                textureSize: TestUtils.randomSize()
            )

            try subject.renameLayer(id: Layer.layer0.id, title: "renamed")

            #expect(subject.layer(Layer.layer0.id)?.title == "renamed")
        }

        @Test
        func `Confirms moveLayers succeeds without registering undo when undo is not set`() async throws {
            let subject: Subject = .init()
            try subject.setLayers(
                [Layer.layer0, Layer.layer1],
                textureSize: TestUtils.randomSize()
            )

            let device = try #require(MTLCreateSystemDefaultDevice())
            subject.setup(
                device: device,
                commandQueue: try #require(device.makeCommandQueue()),
                canvasView: TextureLayerCanvasUpdatingStub()
            )

            try await subject.moveLayers(from: IndexSet(integer: 0), to: 2)

            #expect(subject.layers.map(\.id) == [Layer.layer1.id, Layer.layer0.id])
        }

        @Test
        func `Confirms selectLayer succeeds without registering undo when undo is not set`() async throws {
            let subject: Subject = .init()
            try subject.setLayers(
                [Layer.layer0, Layer.layer1],
                textureSize: TestUtils.randomSize()
            )

            let device = try #require(MTLCreateSystemDefaultDevice())
            subject.setup(
                device: device,
                commandQueue: try #require(device.makeCommandQueue()),
                canvasView: TextureLayerCanvasUpdatingStub()
            )

            try await subject.selectLayer(id: Layer.layer1.id)

            #expect(subject.selectedLayerModel?.id == Layer.layer1.id)
        }

        @Test
        func `Confirms setVisibility succeeds without registering undo when undo is not set`() async throws {
            let subject: Subject = .init()
            try subject.setLayers(
                [Layer.layer0, Layer.layer1],
                textureSize: TestUtils.randomSize()
            )

            let device = try #require(MTLCreateSystemDefaultDevice())
            subject.setup(
                device: device,
                commandQueue: try #require(device.makeCommandQueue()),
                canvasView: TextureLayerCanvasUpdatingStub()
            )

            try await subject.setVisibility(id: Layer.layer0.id, isVisible: false)

            #expect(subject.layer(Layer.layer0.id)?.isVisible == false)
        }

        @Test
        func `Confirms removeLayer succeeds without registering undo when undo is not set`() async throws {
            let repository = TextureRepositoryStub()

            let subject: Subject = .init(repository: repository)
            try subject.setLayers(
                [Layer.layer0, Layer.layer1],
                textureSize: TestUtils.randomSize()
            )

            let device = try #require(MTLCreateSystemDefaultDevice())
            subject.setup(
                device: device,
                commandQueue: try #require(device.makeCommandQueue()),
                canvasView: TextureLayerCanvasUpdatingStub()
            )

            let removed = try await subject.removeLayer(id: Layer.layer0.id)

            #expect(removed)
            #expect(subject.layers.map(\.id) == [Layer.layer1.id])
            #expect(repository.removedIds == [Layer.layer0.id])
        }
    }

    @MainActor
    struct WhenUndoIsSet {

        @Test
        func `Confirms renameLayer updates the title and registers undo`() async throws {
            var undoPairs: [UndoRedoObjectPair] = []
            let repository = TextureRepositoryStub()

            let subject: Subject = .init(repository: repository)
            try subject.setLayers(
                [Layer.layer0, Layer.layer1],
                textureSize: TestUtils.randomSize()
            )

            let device = try #require(MTLCreateSystemDefaultDevice())
            subject.setUndo(
                undoRegister: .init(
                    device: device,
                    textureRepository: repository,
                    onRegisterUndo: { undoPairs.append($0.pair) }
                )
            )

            try subject.renameLayer(id: Layer.layer0.id, title: "renamed")

            #expect(subject.layer(Layer.layer0.id)?.title == "renamed")
            #expect(undoPairs.count == 1)
        }

        @Test
        func `Confirms selectLayer changes the selection and registers undo`() async throws {
            var undoPairs: [UndoRedoObjectPair] = []
            let repository = TextureRepositoryStub()

            let subject: Subject = .init(repository: repository)
            try subject.setLayers(
                [Layer.layer0, Layer.layer1],
                textureSize: TestUtils.randomSize()
            )

            let device = try #require(MTLCreateSystemDefaultDevice())
            subject.setup(
                device: device,
                commandQueue: try #require(device.makeCommandQueue()),
                canvasView: TextureLayerCanvasUpdatingStub()
            )
            subject.setUndo(
                undoRegister: .init(
                    device: device,
                    textureRepository: repository,
                    onRegisterUndo: { undoPairs.append($0.pair) }
                )
            )

            try await subject.selectLayer(id: Layer.layer1.id)

            #expect(subject.selectedLayerModel?.id == Layer.layer1.id)
            #expect(undoPairs.count == 1)
        }

        @Test
        func `Confirms setVisibility updates the layer and registers undo`() async throws {
            var undoPairs: [UndoRedoObjectPair] = []
            let repository = TextureRepositoryStub()

            let subject: Subject = .init(repository: repository)
            try subject.setLayers(
                [Layer.layer0, Layer.layer1],
                textureSize: TestUtils.randomSize()
            )

            let device = try #require(MTLCreateSystemDefaultDevice())
            subject.setup(
                device: device,
                commandQueue: try #require(device.makeCommandQueue()),
                canvasView: TextureLayerCanvasUpdatingStub()
            )
            subject.setUndo(
                undoRegister: .init(
                    device: device,
                    textureRepository: repository,
                    onRegisterUndo: { undoPairs.append($0.pair) }
                )
            )

            try await subject.setVisibility(id: Layer.layer0.id, isVisible: false)

            #expect(subject.layer(Layer.layer0.id)?.isVisible == false)
            #expect(undoPairs.count == 1)
        }

        @Test
        func `Confirms moveLayers reorders the layers and registers undo`() async throws {
            var undoPairs: [UndoRedoObjectPair] = []
            let repository = TextureRepositoryStub()

            let subject: Subject = .init(repository: repository)
            try subject.setLayers(
                [Layer.layer0, Layer.layer1, Layer.layer2],
                textureSize: TestUtils.randomSize()
            )

            let device = try #require(MTLCreateSystemDefaultDevice())
            subject.setup(
                device: device,
                commandQueue: try #require(device.makeCommandQueue()),
                canvasView: TextureLayerCanvasUpdatingStub()
            )
            subject.setUndo(
                undoRegister: .init(
                    device: device,
                    textureRepository: repository,
                    onRegisterUndo: { undoPairs.append($0.pair) }
                )
            )

            try await subject.moveLayers(from: IndexSet(integer: 0), to: 3)

            #expect(subject.layers.map(\.id) == [Layer.layer2.id, Layer.layer0.id, Layer.layer1.id])
            #expect(undoPairs.count == 1)
        }

        @Test
        func `Confirms removeLayer does nothing when the canvas is missing`() async throws {
            var undoPairs: [UndoRedoObjectPair] = []
            let repository = TextureRepositoryStub()

            let subject: Subject = .init(repository: repository)
            try subject.setLayers(
                [Layer.layer0, Layer.layer1],
                textureSize: TestUtils.randomSize()
            )

            let device = try #require(MTLCreateSystemDefaultDevice())
            subject.setUndo(
                undoRegister: .init(
                    device: device,
                    textureRepository: repository,
                    onRegisterUndo: { undoPairs.append($0.pair) }
                )
            )

            let removed = try await subject.removeLayer(id: Layer.layer0.id)

            #expect(removed == false)
            #expect(subject.layers.map(\.id) == [Layer.layer0.id, Layer.layer1.id])
            #expect(undoPairs.isEmpty)
        }

        @Test
        func `Confirms removeLayer registers the requested layer for undo`() async throws {
            var undoPairs: [UndoRedoObjectPair] = []
            let repository = TextureRepositoryStub()

            let subject: Subject = .init(repository: repository)
            try subject.setLayers(
                [Layer.layer0, Layer.layer1],
                textureSize: TestUtils.randomSize()
            )

            let device = try #require(MTLCreateSystemDefaultDevice())
            subject.setup(
                device: device,
                commandQueue: try #require(device.makeCommandQueue()),
                canvasView: TextureLayerCanvasUpdatingStub()
            )
            subject.setUndo(
                undoRegister: .init(
                    device: device,
                    textureRepository: repository,
                    onRegisterUndo: { undoPairs.append($0.pair) }
                )
            )

            let removed = try await subject.removeLayer(id: Layer.layer1.id)

            let undoObject = try #require(undoPairs.first?.undoObject as? UndoAdditionObject)
            #expect(removed)
            #expect(subject.layers.map(\.id) == [Layer.layer0.id])
            #expect(undoObject.textureLayer.id == Layer.layer1.id)
            #expect(undoObject.insertIndex == 1)
            #expect(undoPairs.first?.redoObject.textureLayer.id == Layer.layer1.id)
            #expect(repository.removedIds == [Layer.layer1.id])
        }
    }
}
