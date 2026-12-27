//
//  FileView
//
//  Created by Eisuke Kusachi on 2026/09/01.
//

import UIKit

public class FileItem: Identifiable {
    /// Titles are unique in the host file list, so `title` is the identity.
    public var id: String { title }

    public private(set) var title: String
    public private(set) var createdAt: Date
    public private(set) var updatedAt: Date
    public private(set) var thumbnail: UIImage?

    /// How `update(thumbnail:)` should treat the thumbnail.
    enum ThumbnailUpdate {
        /// Leave the current thumbnail as-is.
        case unchanged
        /// Replace the thumbnail (`nil` clears it).
        case set(UIImage?)
    }

    public init(
        title: String,
        createdAt: Date = .init(),
        updatedAt: Date = .init(),
        thumbnail: UIImage? = nil
    ) {
        self.title = title
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.thumbnail = thumbnail
    }

    func update(
        title: String? = nil,
        updatedAt: Date? = nil,
        thumbnail: ThumbnailUpdate = .unchanged
    ) {
        if let title { self.title = title }
        if let updatedAt { self.updatedAt = updatedAt }

        switch thumbnail {
        case .unchanged:
            break
        case .set(let image):
            self.thumbnail = image
        }
    }
}