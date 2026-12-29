//
//  Created by Eisuke Kusachi
//

import SwiftUI
import UIKit

/// Reports its UIKit bounds in another view's coordinate space whenever layout changes.
struct ToolbarPopupAnchorReporter: UIViewRepresentable {

    let onLayout: (UIView) -> Void

    func makeUIView(context: Context) -> ReportingView {
        let view = ReportingView()
        view.isUserInteractionEnabled = false
        view.backgroundColor = .clear
        return view
    }

    func updateUIView(_ uiView: ReportingView, context: Context) {
        uiView.onLayout = onLayout
    }

    final class ReportingView: UIView {

        var onLayout: ((UIView) -> Void)?

        override func layoutSubviews() {
            super.layoutSubviews()
            onLayout?(self)
        }
    }
}