//
//  Created by Eisuke Kusachi
//

import SwiftUI

struct HandDrawingTopToolbar: View {

    private static let itemSpacing: CGFloat = 6

    private let buttons: [AnyView]

    init(buttons: [AnyView] = []) {
        self.buttons = buttons
    }

    var body: some View {
        HStack(spacing: Self.itemSpacing) {
            ForEach(
                buttons.indices,
                id: \.self
            ) { index in
                buttons[index]
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 2)
        .frame(maxWidth: .infinity, alignment: .trailing)
        .clipped()
        .background {
            Color.white.opacity(0.8)
                .ignoresSafeArea(edges: .top)
        }
        .contentShape(Rectangle())
    }
}

#Preview {
    HandDrawingTopToolbar(
        buttons: [
            AnyView(
                HandDrawingTopToolbarResetZoomButton(
                    resetZoom: ResetZoomToolbarPresentation()
                )
            ),
            AnyView(
                IconButton(
                    systemImage: "square.and.arrow.down",
                    iconPadding: 6
                )
            ),
            AnyView(
                IconButton(systemImage: "photo")
            ),
            AnyView(
                IconButton(systemImage: "folder")
            ),
            AnyView(
                IconButton(
                    systemImage: "trash",
                    enabledColor: Color(.destructiveControlLabel)
                )
            ),
            AnyView(
                IconButton(systemImage: "square.3.layers.3d")
            ),
        ]
    )
}