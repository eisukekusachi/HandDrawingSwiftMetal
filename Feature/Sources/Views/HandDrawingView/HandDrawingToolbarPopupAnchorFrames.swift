//
//  Created by Eisuke Kusachi
//

import CoreGraphics
import SwiftUI

/// Toolbar anchor rectangles in the popup overlay container coordinate space.
@MainActor
final class HandDrawingToolbarPopupAnchorFrames: ObservableObject {

    @Published private(set) var layerButtonFrameInOverlay: CGRect = .zero

    @Published private(set) var paletteAnchorFrameInOverlay: CGRect = .zero

    func setLayerButtonFrameInOverlay(_ frame: CGRect) {
        guard layerButtonFrameInOverlay != frame else { return }
        layerButtonFrameInOverlay = frame
    }

    func setPaletteAnchorFrameInOverlay(_ frame: CGRect) {
        guard paletteAnchorFrameInOverlay != frame else { return }
        paletteAnchorFrameInOverlay = frame
    }
}