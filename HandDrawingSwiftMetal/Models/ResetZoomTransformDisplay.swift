//
//  Created by Eisuke Kusachi
//

import CoreGraphics

/// Reset-zoom toolbar presentation derived from a canvas affine transform.
struct ResetZoomTransformDisplay: Equatable {

    /// Fixed width for the angle label (`Angle: 0.0` … `Angle: 360.0`).
    static let angleLabelLayoutWidth: CGFloat = 120

    let rotationDegrees: CGFloat
    let angleLabel: String
    let isControlEnabled: Bool

    init(matrix: CGAffineTransform) {
        var degrees = atan2(matrix.b, matrix.a) * 180 / .pi
        if degrees < 0 { degrees += 360 }
        rotationDegrees = degrees
        angleLabel = String(format: "Angle: %.1f", degrees)
        isControlEnabled = (degrees * 10).rounded() != 0
    }
}