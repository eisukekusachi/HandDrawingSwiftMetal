//
//  Created by Eisuke Kusachi
//

import UIKit

/// Transparent UIKit container so touches on non-interactive regions reach views below.
final class PassthroughRootHostingView: UIView {

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard isUserInteractionEnabled, !isHidden, alpha > 0.01 else { return nil }
        guard bounds.contains(point) else { return nil }

        for subview in subviews.reversed() {
            let converted = subview.convert(point, from: self)
            guard let hit = subview.hitTest(converted, with: event) else { continue }
            return hit
        }
        return nil
    }
}