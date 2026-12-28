//
//  Created by Eisuke Kusachi
//

import UIKit

/// Popup overlay container: hits pass through unless `shouldReceiveTouch` returns true.
final class ToolbarPopupPassthroughHostingView: UIView {

    var shouldReceiveTouch: ((CGPoint) -> Bool)?

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard isUserInteractionEnabled, !isHidden, alpha > 0.01 else { return nil }
        guard bounds.contains(point) else { return nil }
        guard shouldReceiveTouch?(point) ?? false else { return nil }

        for subview in subviews.reversed() {
            let converted = subview.convert(point, from: self)
            guard let hit = subview.hitTest(converted, with: event) else { continue }
            return hit
        }
        return nil
    }
}