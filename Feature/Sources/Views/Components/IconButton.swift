//
//  Created by Eisuke Kusachi
//

import FileView
import SwiftUI

@MainActor
struct IconButton: View {

    private let systemImage: String
    private let isGrayedOut: Bool
    private let enabledColor: Color
    private let disabledColor: Color
    private let layoutSize: CGFloat
    private let iconPadding: CGFloat
    private let action: () -> Void

    /// Symbol point size; `iconPadding` is the inset from `layoutSize` on each edge.
    private var symbolSide: CGFloat {
        max(1, layoutSize - iconPadding * 2)
    }

    init(
        systemImage: String,
        isGrayedOut: Bool = false,
        enabledColor: Color = .accentColor,
        disabledColor: Color = .init(.disabledControlLabel),
        layoutSize: CGFloat = 44,
        iconPadding: CGFloat = 10,
        action: @escaping () -> Void = {}
    ) {
        self.systemImage = systemImage
        self.isGrayedOut = isGrayedOut
        self.enabledColor = enabledColor
        self.disabledColor = disabledColor
        self.layoutSize = layoutSize
        self.iconPadding = iconPadding
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(
                    .system(size: symbolSide)
                )
        }
        .buttonStyle(.plain)
        .frame(width: layoutSize, height: layoutSize)
        .contentShape(Rectangle())
        .grayedOutWhenDisabled(
            isGrayedOut,
            enabledColor: enabledColor,
            disabledColor: disabledColor
        )
    }
}

#Preview {
    HStack(spacing: 24) {
        IconButton(systemImage: "square.and.arrow.down", iconPadding: 6)
        IconButton(systemImage: "folder")
        IconButton(systemImage: "folder", isGrayedOut: true)
        IconButton(systemImage: "trash", enabledColor: Color(.destructiveControlLabel))
        IconButton(systemImage: "square.3.layers.3d")
    }
}