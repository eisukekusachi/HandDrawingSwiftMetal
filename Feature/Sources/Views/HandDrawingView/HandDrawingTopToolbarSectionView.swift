//
//  Created by Eisuke Kusachi
//

import SwiftUI

@MainActor
struct HandDrawingTopToolbarSectionView: View {

    @ObservedObject var viewModel: HandDrawingViewModel

    @ObservedObject var anchorFrames: HandDrawingToolbarPopupAnchorFrames

    let actions: HandDrawingToolbarActions

    var body: some View {
        HandDrawingTopToolbar(
            buttons: [
                AnyView(
                    HandDrawingTopToolbarResetZoomButton(
                        resetZoom: viewModel.resetZoomToolbarPresentation,
                        action: actions.onResetTransform
                    )
                ),
                AnyView(
                    IconButton(
                        systemImage: "square.and.arrow.down",
                        action: actions.onTapSave
                    )
                ),
                AnyView(
                    IconButton(
                        systemImage: "folder",
                        isGrayedOut: !(viewModel.isFileListReady && viewModel.hasSavedFiles),
                        action: actions.onTapOpenFiles
                    )
                ),
                AnyView(
                    IconButton(
                        systemImage: "trash",
                        isGrayedOut: viewModel.isShowingActivityIndicator,
                        enabledColor: Color(.destructiveControlLabel),
                        action: actions.onTapClearCanvas
                    )
                ),
                AnyView(
                    IconButton(
                        systemImage: "square.3.layers.3d",
                        action: actions.onTapLayer
                    )
                    .textureLayerPopupAnchor()
                ),
            ]
        )
        .allowsHitTesting(viewModel.allowsToolbarInteraction)
        .background {
            GeometryReader { geometry in
                Color.clear
                    .onPreferenceChange(TextureLayerAnchorKey.self) { anchor in
                        guard let anchor else { return }
                        let frame = geometry[anchor]
                        guard anchorFrames.layerButtonFrame != frame else { return }
                        anchorFrames.layerButtonFrame = frame
                    }
            }
        }
    }
}