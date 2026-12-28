//
//  Created by Eisuke Kusachi
//

import SwiftUI

@MainActor
struct HandDrawingTopToolbarSectionView: View {

    @ObservedObject var viewModel: HandDrawingViewModel

    let actions: HandDrawingToolbarActions

    let onLayerAnchorViewLaidOut: (UIView) -> Void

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
                    .background {
                        ToolbarPopupAnchorReporter(onLayout: onLayerAnchorViewLaidOut)
                    }
                ),
            ]
        )
        .allowsHitTesting(viewModel.allowsToolbarInteraction)
    }
}