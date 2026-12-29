//
//  Created by Eisuke Kusachi
//

import SwiftUI

@MainActor
struct HandDrawingTopToolbarResetZoomButton: View {

    private let angleLabel: String
    private let labelForegroundColor: Color
    private let isEnabled: Bool
    private let action: () -> Void

    init(
        resetZoom: ResetZoomToolbarPresentation,
        action: @escaping () -> Void = {}
    ) {
        angleLabel = resetZoom.angleLabel
        labelForegroundColor = resetZoom.labelForegroundColor
        isEnabled = resetZoom.allowsInteraction
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 0) {
                Text(angleLabel)
                    .font(.body)
                    .lineLimit(1)
                    .foregroundStyle(labelForegroundColor)
                Spacer(minLength: 0)
            }
            .frame(
                width: ResetZoomTransformDisplay.angleLabelLayoutWidth,
                alignment: .leading
            )
        }
        .buttonStyle(.plain)
        .fixedSize(horizontal: true, vertical: false)
        .frame(height: 44)
        .contentShape(Rectangle())
        .allowsHitTesting(isEnabled)
    }
}