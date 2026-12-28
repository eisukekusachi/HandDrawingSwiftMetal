//
//  Created by Eisuke Kusachi
//

import UIKit

@MainActor
extension UIViewController {

    /// Embeds a child view controller whose view is pinned to `containerView`.
    /// Uses `UIViewController` rather than `UIHostingController<Content>` so `addChild` stays valid under strict concurrency.
    func embedHostingController(
        _ hostingController: UIViewController,
        in containerView: UIView
    ) {
        hostingController.view.backgroundColor = .clear
        addChild(hostingController)

        hostingController.view.translatesAutoresizingMaskIntoConstraints = false
        containerView.addSubview(hostingController.view)
        NSLayoutConstraint.activate([
            hostingController.view.leadingAnchor.constraint(equalTo: containerView.leadingAnchor),
            hostingController.view.trailingAnchor.constraint(equalTo: containerView.trailingAnchor),
            hostingController.view.topAnchor.constraint(equalTo: containerView.topAnchor),
            hostingController.view.bottomAnchor.constraint(equalTo: containerView.bottomAnchor),
        ])

        hostingController.didMove(toParent: self)
    }
}