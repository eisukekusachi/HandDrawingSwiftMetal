//
//  Created by Eisuke Kusachi
//

import CoreGraphics
import Testing

@testable import HandDrawingSwiftMetal

struct ResetZoomTransformDisplayTests {

    typealias Subject = ResetZoomTransformDisplay

    @Test
    func `identity shows Angle 0_0 and disables reset zoom`() {
        let display = Subject(matrix: .identity)
        #expect(display.angleLabel == "Angle: 0.0")
        #expect(display.isControlEnabled == false)
    }

    @Test
    func `uniform scale without rotation disables reset zoom`() {
        let display = Subject(matrix: .init(scaleX: 2.0, y: 2.0))
        #expect(display.angleLabel == "Angle: 0.0")
        #expect(display.isControlEnabled == false)
    }

    @Test
    func `rotation enables reset zoom`() {
        let display = Subject(matrix: .init(rotationAngle: .pi / 4))
        #expect(display.angleLabel == "Angle: 45.0")
        #expect(display.isControlEnabled == true)
    }

    @Test
    func `tiny rotation below half tenth disables reset zoom`() {
        let degrees: CGFloat = 0.04
        let display = Subject(
            matrix: .init(rotationAngle: degrees * .pi / 180)
        )
        #expect(display.angleLabel == "Angle: 0.0")
        #expect(display.isControlEnabled == false)
    }

    @Test
    func `rotation rounding up to one tenth enables reset zoom`() {
        let degrees: CGFloat = 0.06
        let display = Subject(
            matrix: .init(rotationAngle: degrees * .pi / 180)
        )
        #expect(display.angleLabel == "Angle: 0.1")
        #expect(display.isControlEnabled == true)
    }

    @Test
    func `rotationDegrees is zero at identity`() {
        let display = Subject(matrix: .identity)
        #expect(display.rotationDegrees == 0)
        #expect(display.isControlEnabled == false)
    }

    @Test(arguments: [90, 180, 270, 359] as [CGFloat])
    func `rotationDegrees is on zero to 360 range`(degrees: CGFloat) {
        let display = Subject(matrix: .init(rotationAngle: degrees * .pi / 180))
        // Same one-decimal rounding as `angleLabel` (avoids float drift e.g. 359° → 358.999…).
        let tenths = (display.rotationDegrees * 10).rounded() / 10
        #expect(tenths == degrees)
        #expect(display.angleLabel == String(format: "Angle: %.1f", degrees))
        #expect(display.isControlEnabled == true)
    }
}