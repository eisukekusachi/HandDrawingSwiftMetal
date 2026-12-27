//
//  FileViewTests
//
//  Created by Eisuke Kusachi on 2026/09/01.
//

import Foundation
import Testing
import UIKit
@testable import FileView

struct FileListTests {

    private typealias Subject = FileList

    @Suite
    @MainActor
    struct Update {
        @Test
        func `Verify that update refreshes updatedAt for an existing title`() {
            let subject: Subject = .init(fileSuffix: "zip")

            let fileItemA = FileItem(title: "a")
            let newUpdatedAt = Date()
            let fileItemUpdated = FileItem(
                title: fileItemA.title,
                updatedAt: newUpdatedAt
            )

            subject.append(fileItemA)
            subject.update(fileItemUpdated)

            #expect(subject.items.count == 1)
            #expect(subject.items[0].title == fileItemA.title)
            #expect(subject.items[0].updatedAt == newUpdatedAt)
        }

        @Test
        func `Verify that update clears thumbnail when the update has no thumbnail`() {
            let subject: Subject = .init(fileSuffix: "zip")

            subject.append(
                FileItem(
                    title: "a",
                    thumbnail: UIImage()
                )
            )
            #expect(subject.items[0].thumbnail != nil)

            subject.update(
                FileItem(
                    title: "a",
                    thumbnail: nil
                )
            )
            #expect(subject.items[0].thumbnail == nil)
        }

        @Test
        func `Verify that update ignores unknown titles`() {
            let subject: Subject = .init(fileSuffix: "zip")

            subject.update(FileItem(title: "a"))

            #expect(subject.items.isEmpty)
        }
    }

    @Suite
    @MainActor
    struct SortItems {
        @Test
        func `Verify that sortItems orders items by updatedAt with the newest first`() {
            let fileItemA = FileItem(
                title: "a",
                updatedAt: Date(timeIntervalSince1970: 1)
            )
            let fileItemB = FileItem(
                title: "b",
                updatedAt: Date(timeIntervalSince1970: 3)
            )
            let fileItemC = FileItem(
                title: "c",
                updatedAt: Date(timeIntervalSince1970: 2)
            )

            let subject: Subject = .init(
                fileSuffix: "zip",
                items: [fileItemA, fileItemB, fileItemC]
            )

            #expect(subject.items.map(\.title) == ["a", "b", "c"])

            subject.sortItems()

            #expect(subject.items.map(\.title) == ["b", "c", "a"])
            #expect(subject.items.map(\.updatedAt) == [
                fileItemB.updatedAt,
                fileItemC.updatedAt,
                fileItemA.updatedAt
            ])
        }
    }

    @Suite
    @MainActor
    struct UpdateItems {
        @Test
        func `Verify that updateItems builds sorted items from the given URLs`() async {
            let older = FileItem(
                title: "older",
                updatedAt: Date(timeIntervalSince1970: 1)
            )
            let newer = FileItem(
                title: "newer",
                updatedAt: Date(timeIntervalSince1970: 2)
            )
            let ignored = FileItem(
                title: "ignored",
                updatedAt: Date(timeIntervalSince1970: 3)
            )

            let subject: Subject = .init(fileSuffix: "zip")

            await subject.updateItems(
                from: [
                    URL(fileURLWithPath: "/tmp/older.zip"),
                    URL(fileURLWithPath: "/tmp/newer.zip"),
                    URL(fileURLWithPath: "/tmp/ignored.txt")
                ]
            ) { fileURL in
                let title = fileURL.deletingPathExtension().lastPathComponent
                return [newer, older, ignored].first { $0.title == title }
            }

            #expect(subject.items.map(\.title) == ["newer", "older"])
        }

        @Test
        func `Verify that updateItems reuses existing titles and only builds new ones`() async {
            let existing = FileItem(
                title: "existing",
                updatedAt: Date(timeIntervalSince1970: 1)
            )
            let newItem = FileItem(
                title: "new",
                updatedAt: Date(timeIntervalSince1970: 2)
            )
            let removed = FileItem(
                title: "removed",
                updatedAt: Date(timeIntervalSince1970: 3)
            )

            let subject: Subject = .init(
                fileSuffix: "zip",
                items: [existing, removed]
            )

            var madeURLs: [URL] = []

            await subject.updateItems(
                from: [
                    URL(fileURLWithPath: "/tmp/existing.zip"),
                    URL(fileURLWithPath: "/tmp/new.zip")
                ]
            ) { fileURL in
                madeURLs.append(fileURL)
                let title = fileURL.deletingPathExtension().lastPathComponent
                return [newItem].first { $0.title == title }
            }

            #expect(madeURLs == [URL(fileURLWithPath: "/tmp/new.zip")])
            #expect(subject.items.map(\.title) == ["new", "existing"])
            #expect(subject.items.contains { $0 === existing })
            #expect(subject.items.contains { $0.title == "removed" } == false)
        }

        @Test
        func `Verify that updateItems does not refresh metadata for existing titles`() async {
            let existing = FileItem(
                title: "existing",
                updatedAt: Date(timeIntervalSince1970: 1)
            )
            let newItem = FileItem(
                title: "existing",
                updatedAt: Date(timeIntervalSince1970: 2),
                thumbnail: UIImage()
            )
            let subject: Subject = .init(
                fileSuffix: "zip",
                items: [existing]
            )

            var madeURLs: [URL] = []

            await subject.updateItems(from: [URL(fileURLWithPath: "/tmp/existing.zip")]) { fileURL in
                madeURLs.append(fileURL)
                return [newItem].first { $0.title == existing.title }
            }

            #expect(madeURLs.isEmpty)
            #expect(subject.items.count == 1)
            #expect(subject.items[0] === existing)
            #expect(subject.items[0].updatedAt == existing.updatedAt)
            #expect(subject.items[0].thumbnail == nil)
        }
    }

    @Suite
    @MainActor
    struct IndexInItems {
        @Test
        func `Verify that index returns the position of the matching item`() {
            let subject: Subject = .init(
                fileSuffix: "zip",
                items: [
                    .init(title: "a"),
                    .init(title: "b")
                ]
            )

            #expect(subject.index(title: "a") == 0)
            #expect(subject.index(title: "b") == 1)
        }

        @Test
        func `Verify that index returns nil when no item matches`() {
            let subject: Subject = .init(
                fileSuffix: "zip",
                items: [
                    .init(title: "a"),
                    .init(title: "b")
                ]
            )

            #expect(subject.index(title: "c") == nil)
        }
    }

    @Suite
    @MainActor
    struct FileSuffix {
        @Test
        func `Verify that fileSuffix drops a leading dot`() {
            let subject: Subject = .init(fileSuffix: ".zip")
            #expect(subject.fileSuffix == "zip")

            let subject2: Subject = .init(fileSuffix: "..zip")
            #expect(subject2.fileSuffix == "zip")
        }
    }

    @Suite
    @MainActor
    struct RenameItem {
        @Test
        func `Verify that the name of the matching item is overwritten`() {
            let fileItemA = FileItem(title: "a")

            let subject: Subject = .init(
                fileSuffix: "zip",
                items: [fileItemA]
            )

            subject.renameItem(
                title: "a",
                newTitle: "b"
            )

            #expect(subject.items[0].title == "b")
        }

        @Test
        func `Verify that the items remain unchanged if the title does not match any item`() {
            let fileItemA = FileItem(title: "a")

            let subject: Subject = .init(
                fileSuffix: "zip",
                items: [fileItemA]
            )

            subject.renameItem(
                title: "c",
                newTitle: "b"
            )

            #expect(subject.items[0].title == fileItemA.title)
        }
    }

    @Suite
    @MainActor
    struct DeleteItem {
        @Test
        func `Verify that the item is removed if its title matches an existing item`() {
            let fileItemA = FileItem(title: "a")
            let fileItemB = FileItem(title: "b")

            let subject: Subject = .init(
                fileSuffix: "zip",
                items: [fileItemA, fileItemB]
            )

            subject.deleteItem(title: fileItemA.title)

            #expect(subject.items.count == 1)
            #expect(subject.items[0].title == fileItemB.title)
        }

        @Test
        func `Verify that the items remain unchanged if the title does not match any item`() {
            let fileItemA = FileItem(title: "a")
            let fileItemB = FileItem(title: "b")

            let subject: Subject = .init(
                fileSuffix: "zip",
                items: [fileItemA, fileItemB]
            )

            subject.deleteItem(title: "c")

            #expect(subject.items.count == 2)
            #expect(subject.items[0].title == fileItemA.title)
            #expect(subject.items[1].title == fileItemB.title)
        }
    }
}