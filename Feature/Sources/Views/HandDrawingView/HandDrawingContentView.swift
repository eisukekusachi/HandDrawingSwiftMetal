//
//  HandDrawingContentView.swift
//  HandDrawingSwiftMetal
//
//  Created by Eisuke Kusachi on 2024/03/09.
//

import CanvasView
import UIKit

final class HandDrawingContentView: UIView {

    @IBOutlet private(set) weak var baseView: UIView!

    @IBOutlet private(set) weak var brushDiameterView: UIView!
    @IBOutlet private(set) weak var eraserDiameterView: UIView!

    @IBOutlet private(set) weak var toolbarChromeHostView: UIView!

    var onToolbarInteractionEnabledChanged: ((Bool) -> Void)?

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
        bringSubviewToFront(toolbarChromeHostView)
        bringSubviewToFront(brushDiameterView)
        bringSubviewToFront(eraserDiameterView)
    }

    func showCanvasAfterCompletion() {
        UIView.animate(withDuration: 0.1) { [weak self] in
            self?.baseView.alpha = 1.0
        }
    }

    func updateDiameterVisibility(for tool: DrawingToolType) {
        brushDiameterView.isHidden = tool != .brush
        eraserDiameterView.isHidden = tool != .eraser
    }

    func enableComponentsInteraction(_ isUserInteractionEnabled: Bool) {
        brushDiameterView.isUserInteractionEnabled = isUserInteractionEnabled
        eraserDiameterView.isUserInteractionEnabled = isUserInteractionEnabled
        onToolbarInteractionEnabledChanged?(isUserInteractionEnabled)
    }
}
