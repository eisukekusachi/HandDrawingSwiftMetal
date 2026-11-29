//
//  Created by Eisuke Kusachi
//

import CoreGraphics
import Testing

@testable import HandDrawingSwiftMetal

struct ResetZoomTransformDisplayTests {

    typealias Subject = ResetZoomTransformDisplay

    @Test
    func `rotationDegrees is zero at identity`() {
        let display = Subject(matrix: .identity)
        #expect(display.rotationDegrees == 0)
        #expect(display.isControlEnabled == false)
    }

    @Test(arguments: [0.1, 90, 180, 270, 359.9] as [CGFloat])
    func `rotationDegrees is on zero to 360 range`(degrees: CGFloat) {
        let display = Subject(matrix: .init(rotationAngle: degrees * .pi / 180))
        #expect(display.rotationDegrees == degrees)
        #expect(display.isControlEnabled == true)
    }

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
}
