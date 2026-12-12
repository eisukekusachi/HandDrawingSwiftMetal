//
//  CanvasView.swift
//  CanvasView
//
//  Created by Eisuke Kusachi on 2025/07/16.
//

import Combine
import UIKit

@preconcurrency import MetalKit

open class CanvasView: UIView, CanvasUpdating, CurrentTextureEditing {

    public var thumbnail: UIImage? {
        canvasTexture?.uiImage?.resizeWithAspectRatio(
            height: 500,
            scale: 1.0
        )
    }

    /// Emits after the GPU finishes merging the ended stroke from the realtime texture into `currentTexture`.
    /// Not emitted for cancelled strokes or when nothing was drawn.
    public var strokeSessionDidCommit: AnyPublisher<Void, Never> {
        viewModel.strokeSessionDidCommitSubject.eraseToAnyPublisher()
    }

    /// Emits transform lifecycle
    public var transformLifecyclePhase: AnyPublisher<TransformLifecycle, Never> {
        viewModel.transformLifecycle.phasePublisher.eraseToAnyPublisher()
    }

    /// Emits the canvas transform matrix when the canvas is presented.
    public var canvasTransform: AnyPublisher<CGAffineTransform, Never> {
        viewModel.canvasTransformSubject.eraseToAnyPublisher()
    }

    /// Emits finger and pencil stroke lifecycle
    public var strokeLifecyclePhase: AnyPublisher<StrokeLifecycle, Never> {
        viewModel.strokeLifecycle.phasePublisher.eraseToAnyPublisher()
    }

    public var canvasTexture: MTLTexture? {
        viewModel.canvasTexture
    }

    public var currentTexture: MTLTexture? {
        viewModel.currentTexture
    }

    public var realtimeDrawingTexture: MTLTexture? {
        viewModel.realtimeDrawingTexture
    }

    /// Command buffer for a single frame
    public var currentFrameCommandBuffer: MTLCommandBuffer? {
        displayView.currentFrameCommandBuffer
    }

    /// The single Metal device instance used throughout the app
    public let sharedDevice: MTLDevice

    /// The single Metal command queue instance used throughout the app
    public let sharedCommandQueue: MTLCommandQueue

    /// Executes texture operations
    public let renderer: MTLRendering

    /// View that displays the canvas texture
    private let displayView: CanvasDisplayView

    /// Manages drawing onto the canvas texture and displays the result on the screen
    private let canvasRenderer: CanvasRenderer

    /// Display link for realtime stroke rendering
    private var canvasDisplayLink = CanvasDisplayLink()

    private var cancellables = Set<AnyCancellable>()

    private let viewModel: CanvasViewModel

    private let fingerInputGestureRecognizer = FingerInputGestureRecognizer()

    private let pencilInputGestureRecognizer = PencilInputGestureRecognizer()

    public init(
        device: MTLDevice? = nil,
        configuration: CanvasConfiguration = .init(),
        renderer: MTLRendering? = nil
    ) {
        guard let defaultDevice = MTLCreateSystemDefaultDevice() else {
            fatalError("Metal is not supported on this device.")
        }
        if let renderer {
            self.sharedDevice = renderer.device
            self.renderer = renderer
            self.sharedCommandQueue = renderer.commandQueue
        } else {
            self.sharedDevice = device ?? defaultDevice
            guard let commandQueue = sharedDevice.makeCommandQueue() else {
                fatalError("Failed to create command queue.")
            }
            self.renderer = MTLRenderer(
                device: sharedDevice,
                commandQueue: commandQueue
            )
            self.sharedCommandQueue = commandQueue
        }
        self.displayView = .init(
            device: sharedDevice,
            commandQueue: sharedCommandQueue
        )
        self.canvasRenderer = .init(
            renderer: self.renderer,
            displayView: displayView,
            backgroundColor: configuration.backgroundColor,
            baseBackgroundColor: configuration.baseBackgroundColor
        )
        self.viewModel = .init(
            canvasRenderer: canvasRenderer,
            configuration: configuration
        )
        super.init(frame: .zero)
        layoutViews()
        addEvents()
        bindData()
    }
    public required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func layoutViews() {
        addSubview(displayView)
        displayView.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            displayView.topAnchor.constraint(equalTo: topAnchor),
            displayView.bottomAnchor.constraint(equalTo: bottomAnchor),
            displayView.leadingAnchor.constraint(equalTo: leadingAnchor),
            displayView.trailingAnchor.constraint(equalTo: trailingAnchor)
        ])
    }

    private func addEvents() {
        fingerInputGestureRecognizer.setDelegate(sender: self, delegate: self)
        pencilInputGestureRecognizer.setDelegate(sender: self, delegate: self)
        addGestureRecognizer(fingerInputGestureRecognizer)
        addGestureRecognizer(pencilInputGestureRecognizer)
    }

    private func bindData() {
        // Subscribes to display texture size changes.
        // Mainly used when the device rotates.
        displayView.displayTextureSizeChanged
            .sink { [weak self] _ in
                self?.updateCanvasDisplay()
            }
            .store(in: &cancellables)

        // Subscribes to canvas events
        viewModel.canvasEventSubject
            .sink { [weak self] event in
                switch event {
                case .displayCurrentTexture:
                    self?.updateCanvasDisplay()
                case .displayRealtimeDrawingTexture:
                    self?.updateCanvasInRealtime()
                }
            }
            .store(in: &cancellables)

        // Turns the realtime stroke display link on or off
        strokeLifecyclePhase
            .map(\.isDrawing)
            .removeDuplicates()
            .sink { [weak self] shouldRun in
                self?.canvasDisplayLink.run(shouldRun)
            }
            .store(in: &cancellables)

        // Renders the active stroke into the realtime drawing texture on each frame
        canvasDisplayLink.update
            .sink { [weak self] in
                self?.viewModel.onRenderRealtimeDrawingTexture()
            }
            .store(in: &cancellables)
    }

    public override func layoutSubviews() {
        viewModel.frameSize = frame.size
    }

    /// Creates the canvas using the specified texture size
    open func initializeCanvas(_ textureSize: CGSize) async throws {
        try await viewModel.initializeCanvas(textureSize)

        // Set an initial value, as nothing is rendered when the drawing renderer is empty
        if viewModel.drawingRenderer == nil {
            let drawingRenderer = BrushDrawingRenderer()
            drawingRenderer.setup(renderer: renderer)
            drawingRenderer.initializeTextures(textureSize)
            setDrawingRenderer(drawingRenderer)
        }

        // Display the initialized canvas immediately so the view does not remain
        // stale or blank until a later draw or display event occurs
        updateCanvasDisplay()
    }

    open func updateCanvasInRealtime() {
        viewModel.updateCanvasTexture(realtimeDrawingTexture)
        present()
    }

    open func updateCanvasDisplay() {
        viewModel.updateCanvasTexture(currentTexture)
        present()
    }
}

public extension CanvasView {
    func setCurrentTexture(_ texture: MTLTexture?) throws {
        guard texture?.size == viewModel.currentTextureSize else {
            throw CanvasError.textureSizeMismatch
        }
        viewModel.currentTexture = texture
    }

    func setDrawingRenderer(_ drawingRenderer: HighPrecisionDrawingRenderer) {
        viewModel.updateDrawingRenderer(drawingRenderer)
    }

    func resetTransforming() {
        viewModel.onResetTransforming()
    }

    func present() {
        viewModel.present()
    }
}

extension CanvasView: UIGestureRecognizerDelegate {
    public func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool {
        let isCanvasInputGesture =
        gestureRecognizer === fingerInputGestureRecognizer ||
        gestureRecognizer === pencilInputGestureRecognizer
        let isOtherCanvasInputGesture =
        otherGestureRecognizer === fingerInputGestureRecognizer ||
        otherGestureRecognizer === pencilInputGestureRecognizer

        return isCanvasInputGesture && isOtherCanvasInputGesture
    }
}

extension CanvasView: FingerInputGestureRecognizerSender {

    func sendFingerTouches(_ touches: Set<UITouch>, with event: UIEvent?, on view: UIView) {
        guard viewModel.canvasTexture != nil else {
            Logger.error("Failed to access canvas texture because it has not been initialized. Call initializeCanvas(_:) first.")
            return
        }
        viewModel.onFingerGestureDetected(
            touches: touches,
            with: event,
            view: view
        )
    }
}

extension CanvasView: PencilInputGestureRecognizerSender {

    func sendPencilEstimatedTouches(_ touches: Set<UITouch>, with event: UIEvent?, on view: UIView) {
        guard viewModel.canvasTexture != nil else {
            Logger.error("Failed to access canvas texture because it has not been initialized. Call initializeCanvas(_:) first.")
            return
        }
        viewModel.onPencilGestureDetected(
            estimatedTouches: touches,
            with: event,
            view: view
        )
    }

    func sendPencilActualTouches(_ touches: Set<UITouch>, on view: UIView) {
        guard viewModel.canvasTexture != nil else {
            Logger.error("Failed to access canvas texture because it has not been initialized. Call initializeCanvas(_:) first.")
            return
        }
        viewModel.onPencilGestureDetected(
            actualTouches: touches,
            view: view
        )
    }
}
