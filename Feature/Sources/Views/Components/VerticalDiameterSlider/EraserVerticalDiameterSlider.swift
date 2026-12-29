//
//  Created by Eisuke Kusachi
//

import SwiftUI

struct EraserVerticalDiameterSlider: View {

    @Binding var eraserDiameter: Int

    let currentTool: DrawingToolType

    private var isActive: Bool { currentTool == .eraser }

    var body: some View {
        VerticalDiameterSlider(value: $eraserDiameter)
            .opacity(isActive ? 1 : 0)
            .allowsHitTesting(isActive)
    }
}

#if DEBUG
private struct EraserVerticalDiameterSliderPreview: View {

    @State private var eraserDiameter = 24

    var body: some View {
        EraserVerticalDiameterSlider(
            eraserDiameter: $eraserDiameter,
            currentTool: .eraser
        )
            .frame(width: 44, height: 380)
            .padding()
    }
}

#Preview {
    EraserVerticalDiameterSliderPreview()
}
#endif
