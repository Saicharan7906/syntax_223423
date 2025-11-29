//
//  PersistenceController.swift
//  ChiCha
//
//  Manages the Core Data stack for persistent storage.
//  Handles initialization, saving, and provides contexts for different use cases.
//

import CoreData

final class PersistenceController {

    // MARK: - Singleton

    static let shared = PersistenceController()

    // MARK: - Preview Support

    @MainActor
    static let preview: PersistenceController = {
        let controller = PersistenceController(inMemory: true)
        let context = controller.container.viewContext

        // Create sample memories for preview
        let sampleMemories: [(String, MemoryCategory, Int)] = [
            ("Remember to call her at 8pm", .girlfriendStuff, -1),
            ("Team standup meeting", .workMeetings, 1),
            ("Pick up groceries for dinner", .promises, 0),
            ("Mom's birthday next week", .importantDates, 7),
            ("Check the new SwiftUI updates", .randomMisc, 3),
        ]

        for (content, category, daysOffset) in sampleMemories {
            let memory = MemoryEntity.create(
                in: context,
                content: content,
                category: category,
                source: .manual,
                dueDate: Calendar.current.date(byAdding: .day, value: daysOffset, to: Date())
            )
            _ = memory  // Silence unused variable warning
        }

        do {
            try context.save()
        } catch {
            let nsError = error as NSError
            fatalError("Preview save error: \(nsError), \(nsError.userInfo)")
        }

        return controller
    }()

    // MARK: - Properties

    let container: NSPersistentContainer

    /// The main view context for UI operations
    var viewContext: NSManagedObjectContext {
        container.viewContext
    }

    // MARK: - Initialization

    init(inMemory: Bool = false) {
        container = NSPersistentContainer(name: "ChiCha")

        if inMemory {
            container.persistentStoreDescriptions.first?.url = URL(fileURLWithPath: "/dev/null")
        }

        container.loadPersistentStores { storeDescription, error in
            if let error = error as NSError? {
                // In production, handle this more gracefully
                fatalError("Core Data store failed to load: \(error), \(error.userInfo)")
            }
        }

        // Configure view context
        container.viewContext.automaticallyMergesChangesFromParent = true
        container.viewContext.mergePolicy = NSMergeByPropertyObjectTrumpMergePolicy
    }

    // MARK: - Save Operations

    /// Save the view context if there are changes
    func save() {
        let context = viewContext

        guard context.hasChanges else { return }

        do {
            try context.save()
        } catch {
            let nsError = error as NSError
            print("Error saving context: \(nsError), \(nsError.userInfo)")
        }
    }

    /// Save with completion handler for async operations
    func save(completion: @escaping (Error?) -> Void) {
        let context = viewContext

        guard context.hasChanges else {
            completion(nil)
            return
        }

        do {
            try context.save()
            completion(nil)
        } catch {
            completion(error)
        }
    }

    // MARK: - Background Context

    /// Create a new background context for heavy operations
    func newBackgroundContext() -> NSManagedObjectContext {
        let context = container.newBackgroundContext()
        context.mergePolicy = NSMergeByPropertyObjectTrumpMergePolicy
        return context
    }

    /// Perform a background task
    func performBackgroundTask(_ block: @escaping (NSManagedObjectContext) -> Void) {
        container.performBackgroundTask(block)
    }
}
