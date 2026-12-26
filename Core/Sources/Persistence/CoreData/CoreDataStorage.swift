//
//  Created by Eisuke Kusachi
//

@preconcurrency import CoreData
import Foundation

/// Core Data storage for one model (`.xcdatamodeld`).
public final class CoreDataStorage {

    public var viewContext: NSManagedObjectContext { container.viewContext }

    private let container: NSPersistentContainer

    /// Core Data stack backed by **SQLite on disk** (default for the app).
    public init(
        xcdatamodeldName: String,
        bundle: Bundle? = nil,
        excludeFromBackup: Bool = true
    ) {
        let model = Self.managedObjectModel(named: xcdatamodeldName, bundle: bundle)
        container = NSPersistentContainer(name: xcdatamodeldName, managedObjectModel: model)

        container.loadPersistentStores { _, error in
            precondition(error == nil, "Store load failed: \(error!)")
            if excludeFromBackup {
                Self.excludeStoreFilesFromBackup(container: self.container)
            }
        }

        container.viewContext.mergePolicy = NSMergePolicy(merge: .mergeByPropertyObjectTrumpMergePolicyType)
        container.viewContext.automaticallyMergesChangesFromParent = true
    }

    /// Core Data stack backed by **in-memory store** (discarded on `deinit`).
    public init(inMemory xcdatamodeldName: String, bundle: Bundle? = nil) {
        let model = Self.managedObjectModel(named: xcdatamodeldName, bundle: bundle)
        container = NSPersistentContainer(name: xcdatamodeldName, managedObjectModel: model)

        // In-memory store. nothing is written to disk.
        // The store is discarded when this `CoreDataStorage` is deallocated.
        // When a test method’s locals go out of scope.
        let description = NSPersistentStoreDescription()
        description.type = NSInMemoryStoreType
        container.persistentStoreDescriptions = [description]

        container.loadPersistentStores { _, error in
            precondition(error == nil, "Store load failed: \(error!)")
        }

        container.viewContext.mergePolicy = NSMergePolicy(merge: .mergeByPropertyObjectTrumpMergePolicyType)
        container.viewContext.automaticallyMergesChangesFromParent = true
    }

    private static func managedObjectModel(named xcdatamodeldName: String, bundle: Bundle?) -> NSManagedObjectModel {
        let bundle = bundle ?? Bundle.module
        guard
            let modelURL = bundle.url(forResource: xcdatamodeldName, withExtension: "momd"),
            let model = NSManagedObjectModel(contentsOf: modelURL)
        else {
            fatalError("Failed to load Core Data model '\(xcdatamodeldName)' from bundle: \(bundle)")
        }
        return model
    }

    private static func excludeStoreFilesFromBackup(container: NSPersistentContainer) {
        let coordinator = container.persistentStoreCoordinator
        for store in coordinator.persistentStores {
            guard store.type == NSSQLiteStoreType, let baseURL = store.url else { continue }

            let walURL = baseURL.deletingPathExtension().appendingPathExtension("sqlite-wal")
            let shmURL = baseURL.deletingPathExtension().appendingPathExtension("sqlite-shm")

            [baseURL, walURL, shmURL].forEach { setExcludedFromBackup(true, for: $0) }
        }
    }

    private static func setExcludedFromBackup(_ exclude: Bool, for url: URL) {
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        do {
            var values = URLResourceValues()
            values.isExcludedFromBackup = exclude
            var mutableURL = url
            try mutableURL.setResourceValues(values)
        } catch {
            print("⚠️ Failed to set isExcludedFromBackup for \(url.lastPathComponent): \(error)")
        }
    }
}

// MARK: - Root entity fetch / clear

@MainActor
public enum CoreDataRootEntityStore {
    /// Resolves the entity name from this context's model (not `Entity.entity()`, which breaks with multiple stacks).
    public static func entityName<Entity: NSManagedObject>(
        for entityType: Entity.Type,
        in context: NSManagedObjectContext
    ) -> String? {
        guard
            let model = context.persistentStoreCoordinator?.managedObjectModel
        else { return nil }

        let className = NSStringFromClass(entityType)
        let shortClassName = className.split(separator: ".").last.map(String.init) ?? className

        if let name = model.entitiesByName[shortClassName]?.name {
            return name
        }

        return model.entities.first { entity in
            entity.managedObjectClassName == className || entity.managedObjectClassName == shortClassName
        }?.name
    }

    public static func fetchRequest<Entity: NSManagedObject>(
        for entityType: Entity.Type,
        in context: NSManagedObjectContext
    ) -> NSFetchRequest<Entity>? {
        guard let entityName = entityName(for: entityType, in: context), !entityName.isEmpty else { return nil }

        let request = NSFetchRequest<Entity>(entityName: entityName)
        request.fetchLimit = 1
        request.returnsObjectsAsFaults = false
        return request
    }

    public static func fetch<Entity: NSManagedObject>(
        for entityType: Entity.Type,
        in context: NSManagedObjectContext
    ) throws -> Entity? {
        guard let request = fetchRequest(for: entityType, in: context) else { return nil }
        return try context.fetch(request).first
    }

    public static func clearAll<Entity: NSManagedObject>(
        for entityType: Entity.Type,
        in context: NSManagedObjectContext
    ) throws {
        guard let entityName = entityName(for: entityType, in: context) else { return }

        let request = NSFetchRequest<Entity>(entityName: entityName)
        let objects = try context.fetch(request)
        objects.forEach { context.delete($0) }

        if context.hasChanges {
            try context.save()
        }
    }
}