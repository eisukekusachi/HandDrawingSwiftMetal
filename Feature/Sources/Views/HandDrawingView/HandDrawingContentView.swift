//
//  HandDrawingContentView.swift
//  HandDrawingSwiftMetal
//
//  Created by Eisuke Kusachi on 2024/03/09.
//

import CanvasView
import Combine
import CoreGraphics
import UIKit

final class HandDrawingContentView: UIView {

    @IBOutlet private(set) weak var baseView: UIView!

    @IBOutlet private weak var resetTransformButton: UIButton!
    @IBOutlet private weak var saveButton: UIButton!
    @IBOutlet private weak var loadButton: UIButton!

    @IBOutlet private(set) weak var brushDiameterView: UIView!
    @IBOutlet private(set) weak var eraserDiameterView: UIView!

    @IBOutlet private(set) weak var exportImageButton: UIButton!
    @IBOutlet private(set) weak var layerButton: UIButton!
    @IBOutlet private(set) weak var clearCanvasButton: UIButton!

    @IBOutlet weak var drawingToolButton: UIButton!

    @IBOutlet weak var brushPaletteView: UIView!
    @IBOutlet weak var eraserPaletteView: UIView!
    
    @IBOutlet weak var undoButton: UIButton!
    @IBOutlet weak var redoButton: UIButton!

    var tapResetTransforming: (() -> Void)?
    var tapSaveButton: (() -> Void)?
    var tapLayerButton: (() -> Void)?
    var tapClearCanvasButton: (() -> Void)?
    var tapLoadButton: (() -> Void)?
    var tapExportImageButton: (() -> Void)?
    var tapNewButton: (() -> Void)?
    var tapDrawingToolButton: (() -> Void)?
    var tapUndoButton: (() -> Void)?
    var tapRedoButton: (() -> Void)?

    private let throttle = Throttle(delay: 0.05)

    private var cancellables = Set<AnyCancellable>()

    private var isResetTransformControlEnabled = true
    private var isComponentsInteractionEnabled = true
    private var resetTransformButtonWidthConstraint: NSLayoutConstraint?
    private var didLoadEmbeddedContent = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        loadEmbeddedContentIfNeeded()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
    }

    override func awakeFromNib() {
        super.awakeFromNib()
        loadEmbeddedContentIfNeeded()
    }

    private func loadEmbeddedContentIfNeeded() {
        guard !didLoadEmbeddedContent else { return }
        didLoadEmbeddedContent = true
        assert(instantiateNib(), "Failed to load HandDrawingContentView.xib from Feature module bundle.")
        commonInit()
    }

    private func commonInit() {
        backgroundColor = .white

        baseView.alpha = 0.0

        clearCanvasButton.tintColor = .systemRed

        applyResetTransformButtonLayout()
        addEvents()
    }

    func showCanvasAfterCompletion() {
        UIView.animate(withDuration: 0.1) { [weak self] in
            self?.baseView.alpha = 1.0
        }
    }

    func updateDrawingComponents(_ tool: DrawingToolType) {
        drawingToolButton.setImage(.init(systemName: tool == .brush ? "pencil" : "eraser"), for: .normal)

        brushDiameterView.isHidden = tool != .brush
        brushPaletteView.isHidden = tool != .brush

        eraserDiameterView.isHidden = tool != .eraser
        eraserPaletteView.isHidden = tool != .eraser
    }

    func setUndoRedoButtonState(_ state: UndoRedoButtonState) {
        undoButton.isEnabled = state.isUndoEnabled
        redoButton.isEnabled = state.isRedoEnabled
    }

    func updateResetTransformButton(matrix: CGAffineTransform) {
        let display = ResetZoomTransformDisplay(matrix: matrix)
        isResetTransformControlEnabled = display.isControlEnabled
        let accentColor = resetTransformButton.tintColor ?? .systemBlue
        var configuration = resetTransformButton.configuration ?? .plain()
        configuration.title = display.angleLabel
        configuration.subtitle = nil
        configuration.titleAlignment = .leading
        configuration.contentInsets = .zero
        configuration.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { container in
            var container = container
            container.font = UIFont.preferredFont(forTextStyle: .body)
            return container
        }
        configuration.baseForegroundColor =
            isResetTransformControlEnabled ? accentColor : .disabledControlLabel
        resetTransformButton.configuration = configuration
        resetTransformButton.isEnabled = true
        applyResetTransformButtonLayout()
        applyResetTransformButtonInteraction()
    }

    func enableComponentsInteraction(_ isUserInteractionEnabled: Bool) {
        isComponentsInteractionEnabled = isUserInteractionEnabled
        applyResetTransformButtonInteraction()
        saveButton.isUserInteractionEnabled = isUserInteractionEnabled
        loadButton.isUserInteractionEnabled = isUserInteractionEnabled

        brushDiameterView.isUserInteractionEnabled = isUserInteractionEnabled
        eraserDiameterView.isUserInteractionEnabled = isUserInteractionEnabled

        exportImageButton.isUserInteractionEnabled = isUserInteractionEnabled
        layerButton.isUserInteractionEnabled = isUserInteractionEnabled
        clearCanvasButton.isUserInteractionEnabled = isUserInteractionEnabled

        drawingToolButton.isUserInteractionEnabled = isUserInteractionEnabled

        brushPaletteView.isUserInteractionEnabled = isUserInteractionEnabled
        eraserPaletteView.isUserInteractionEnabled = isUserInteractionEnabled

        undoButton.isUserInteractionEnabled = isUserInteractionEnabled
        redoButton.isUserInteractionEnabled = isUserInteractionEnabled
    }
}

private extension HandDrawingContentView {
    func applyResetTransformButtonLayout() {
        resetTransformButton.titleLabel?.numberOfLines = 1
        resetTransformButton.contentHorizontalAlignment = .leading
        let width = ResetZoomTransformDisplay.angleLabelLayoutWidth
        if let constraint = resetTransformButtonWidthConstraint {
            constraint.constant = width
        } else {
            let constraint = resetTransformButton.widthAnchor.constraint(equalToConstant: width)
            constraint.priority = .required
            constraint.isActive = true
            resetTransformButtonWidthConstraint = constraint
        }
    }

    func applyResetTransformButtonInteraction() {
        resetTransformButton.isUserInteractionEnabled =
            isComponentsInteractionEnabled && isResetTransformControlEnabled
    }

    func addEvents() {
        resetTransformButton.addAction(.init { [weak self] _ in
            self?.tapResetTransforming?()
        }, for: .touchUpInside)

        saveButton.addAction(.init { [weak self] _ in
            self?.tapSaveButton?()
        }, for: .touchUpInside)

        layerButton.addAction(.init { [weak self] _ in
            self?.tapLayerButton?()
        }, for: .touchUpInside)

        clearCanvasButton.addAction(.init { [weak self] _ in
            self?.tapClearCanvasButton?()
        }, for: .touchUpInside)

        loadButton.addAction(.init { [weak self] _ in
            self?.tapLoadButton?()
        }, for: .touchUpInside)

        exportImageButton.addAction(.init { [weak self] _ in
            self?.tapExportImageButton?()
        }, for: .touchUpInside)

        drawingToolButton.addAction(.init { [weak self] _ in
            self?.tapDrawingToolButton?()
        }, for: .touchUpInside)

        undoButton.addAction(.init { [weak self] _ in
            guard let `self` else { return }
            self.throttle.run([self.undoButton, self.redoButton]) {
                self.tapUndoButton?()
            }
        }, for: .touchUpInside)

        redoButton.addAction(.init { [weak self] _ in
            guard let `self` else { return }
            self.throttle.run([self.undoButton, self.redoButton]) {
                self.tapRedoButton?()
            }
        }, for: .touchUpInside)
    }
}
