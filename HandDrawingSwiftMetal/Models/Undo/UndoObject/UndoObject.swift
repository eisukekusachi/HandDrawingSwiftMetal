//
//  Created by Eisuke Kusachi
//

import Combine
import Foundation
import TextureLayerView

protocol UndoObject: AnyObject {
    /// The texture ID used for the undo operation
    var undoTextureId: UndoTextureId? { get }

    /// The texture layer targeted by the undo operation
    var textureLayer: TextureLayerModel { get }

    /// A subject that emits an UndoObjectProtocol instance when the undo object is deallocated
    var deinitSubject: PassthroughSubject<UndoObject, Never> { get }
}
