//
//  Created by Eisuke Kusachi
//

import Foundation
import Testing
@testable import HandDrawingSwiftMetal

struct ProjectSnapshotTests {

    private typealias Subject = ProjectSnapshot

    @Test
    func `Confirms the project file name is project`() {
        #expect(Subject.fileName == "project")
    }

    @Test
    func `Confirms Codable round-trips timestamps`() throws {
        let subject = Subject(
            createdAt: Date(timeIntervalSince1970: 1_000),
            updatedAt: Date(timeIntervalSince1970: 2_000)
        )

        let data = try JSONEncoder().encode(subject)
        let decoded = try JSONDecoder().decode(Subject.self, from: data)

        #expect(decoded.createdAt == subject.createdAt)
        #expect(decoded.updatedAt == subject.updatedAt)
    }

    @MainActor
    @Test
    func `Confirms initializing from ProjectData copies timestamps`() {
        let project = ProjectData()
        project.update(
            createdAt: Date(timeIntervalSince1970: 1_000),
            updatedAt: Date(timeIntervalSince1970: 2_000)
        )

        let subject = Subject(project)

        #expect(subject.createdAt == project.createdAt)
        #expect(subject.updatedAt == project.updatedAt)
    }
}