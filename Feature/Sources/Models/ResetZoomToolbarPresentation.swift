//
//  Created by Eisuke Kusachi
//

import CoreGraphics
import SwiftUI

/// Reset-zoom toolbar item derived from the live canvas transform.
struct ResetZoomToolbarPresentation {

    let angleLabel: String
    let allowsInteraction: Bool
    let labelForegroundColor: Color

    init(matrix: CGAffineTransform = .identity) {
        let display = ResetZoomTransformDisplay(matrix: matrix)
        angleLabel = display.angleLabel
        allowsInteraction = display.isControlEnabled
        labelForegroundColor = display.isControlEnabled
            ? .accentColor
            : Color(.disabledControlLabel)
    }
}
