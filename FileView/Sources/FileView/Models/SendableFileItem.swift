//
//  FileView
//
//  Created by Eisuke Kusachi on 2026/09/12.
//

import Foundation
import UIKit

/// Sendable snapshot used to build a `FileItem` after background I/O.
public struct SendableFileItem: Sendable {
    public let title: String
    public let createdAt: Date
    public let updatedAt: Date
    public let thumbnailData: Data?

    public init(
        title: String,
        createdAt: Date = .init(),
        updatedAt: Date = .init(),
        thumbnailData: Data? = nil
    ) {
        self.title = title
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.thumbnailData = thumbnailData
    }

    public func makeFileItem() -> FileItem {
        FileItem(
            title: title,
            createdAt: createdAt,
            updatedAt: updatedAt,
            thumbnail: thumbnailData.flatMap(UIImage.init(data:))
        )
    }
}