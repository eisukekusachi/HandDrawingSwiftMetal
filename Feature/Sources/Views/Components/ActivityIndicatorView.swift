//
//  Created by Eisuke Kusachi
//

import SwiftUI

struct ActivityIndicatorView: View {
    var body: some View {
        ZStack {
            Color.white.opacity(0.001)
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture { }

            VStack(spacing: 16) {
                ProgressView()
            }
            .padding(24)
            .background(Color.secondary.opacity(0.05))
            .cornerRadius(12)
        }
    }
}

#Preview("Light Mode") {
    ActivityIndicatorView()
        .preferredColorScheme(.light)

}
#Preview("Dark Mode") {
    ActivityIndicatorView()
        .preferredColorScheme(.dark)
}
