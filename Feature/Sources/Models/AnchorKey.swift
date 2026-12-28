//
//  Created by Eisuke Kusachi
//

import SwiftUI

struct PaletteAnchorKey: PreferenceKey {
    static var defaultValue: Anchor<CGRect>? = nil

    static func reduce(
        value: inout Anchor<CGRect>?,
        nextValue: () -> Anchor<CGRect>?
    ) {
        value = nextValue() ?? value
    }
}

struct TextureLayerAnchorKey: PreferenceKey {
    static var defaultValue: Anchor<CGRect>? = nil

    static func reduce(
        value: inout Anchor<CGRect>?,
        nextValue: () -> Anchor<CGRect>?
    ) {
        value = nextValue() ?? value
    }
}

extension View {

    /// Anchor for positioning the texture layer popup below the layers toolbar button.
    func textureLayerPopupAnchor() -> some View {
        anchorPreference(
            key: TextureLayerAnchorKey.self,
            value: .bounds,
            transform: { $0 }
        )
    }
}
