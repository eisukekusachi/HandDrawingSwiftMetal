//
//  Created by Eisuke Kusachi
//

import UIKit

/// Transparent UIKit container so touches on non-interactive SwiftUI regions reach views below.
final class PassthroughRootHostingView: UIView {

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        let hit = super.hitTest(point, with: event)
        return hit === self ? nil : hit
    }
}