//
//  Created by Eisuke Kusachi
//

import SwiftUI

struct BrushVerticalDiameterSlider: View {

    @Binding var brushDiameter: Int

    let currentTool: DrawingToolType

    private var isActive: Bool { currentTool == .brush }

    var body: some View {
        VerticalDiameterSlider(value: $brushDiameter)
            .opacity(isActive ? 1 : 0)
            .allowsHitTesting(isActive)
    }
}

#if DEBUG
private struct BrushVerticalDiameterSliderPreview: View {

    @State private var brushDiameter = 12

    var body: some View {
        BrushVerticalDiameterSlider(
            brushDiameter: $brushDiameter,
            currentTool: .brush
        )
            .frame(width: 44, height: 380)
            .padding()
    }
}

#Preview {
    BrushVerticalDiameterSliderPreview()
}
#endif
