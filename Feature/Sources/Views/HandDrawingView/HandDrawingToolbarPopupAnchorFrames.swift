//
//  Created by Eisuke Kusachi
//

import CoreGraphics
import SwiftUI

/// Popup anchor rectangles in the toolbar layout coordinate space (shared with the popup overlay host).
@MainActor
final class HandDrawingToolbarPopupAnchorFrames: ObservableObject {

    @Published var layerButtonFrame: CGRect = .zero

    @Published var paletteAnchorFrame: CGRect = .zero
}