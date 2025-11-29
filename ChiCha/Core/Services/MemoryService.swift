//
//  MemoryService.swift
//  ChiCha
//
//  Handles all CRUD operations for memories.
//  This is the main interface for creating, reading, updating, and deleting memories.
//

import Foundation
import CoreData
import Combine

final class MemoryService: ObservableObject {

    // MARK: - Singleton

    static let shared = MemoryService()

    // MARK: - Properties

    private let persistenceController: PersistenceController

    private var context: NSManagedObjectContext {
        persistenceController.viewContext
    }

    // MARK: - Published Properties

    @Published private(set) var memoriesCount: Int = 0
    @Published private(set) var pendingCount: Int = 0
    @Published private(set) var overdueCount: Int = 0

    // MARK: - Initialization

    init(persistenceController: PersistenceController = .shared) {
        self.persistenceController = persistenceController
        refreshCounts()
    }

    // MARK: - Create

    /// Create a new memory
    /// - Parameters:
    ///   - content: The main content/description of the memory
    ///   - category: Category for organization
    ///   - source: How the memory was created
    ///   - dueDate: Optional due date
    ///   - dueTime: Optional specific time
    ///   - isRecurring: Whether this repeats
    ///   - recurrencePattern: How often it repeats
    ///   - isPermanent: Whether it's exempt from cleanup
    ///   - additionalContext: Extra context from screen capture
    /// - Returns: The created memory entity
    @discardableResult
    func createMemory(
        content: String,
        category: MemoryCategory = .randomMisc,
        source: MemorySource = .manual,
        dueDate: Date? = nil,
        dueTime: Date? = nil,
        isRecurring: Bool = false,
        recurrencePattern: RecurrencePattern? = nil,
        isPermanent: Bool = false,
        additionalContext: String? = nil
    ) -> MemoryEntity {
        let memory = MemoryEntity.create(
            in: context,
            content: content,
            category: category,
            source: source,
            dueDate: dueDate,
            dueTime: dueTime,
            isRecurring: isRecurring,
            recurrencePattern: recurrencePattern,
            isPermanent: isPermanent,
            additionalContext: additionalContext
        )

        save()
        refreshCounts()

        // Schedule reminder notification if has due date
        if dueDate != nil {
            ReminderScheduler.shared.scheduleReminder(for: memory)

            // Create calendar event if auto-create is enabled
            if CalendarIntegration.shared.autoCreateEvents && CalendarIntegration.shared.isAuthorized {
                CalendarIntegration.shared.createEvent(for: memory)
            }
        }

        return memory
    }

    // MARK: - Read

    /// Fetch all memories
    func fetchAllMemories() -> [MemoryEntity] {
        let request = NSFetchRequest<MemoryEntity>(entityName: "MemoryEntity")
        request.sortDescriptors = [
            NSSortDescriptor(keyPath: \MemoryEntity.dueDate, ascending: true),
            NSSortDescriptor(keyPath: \MemoryEntity.createdAt, ascending: false)
        ]

        do {
            return try context.fetch(request)
        } catch {
            print("Error fetching memories: \(error)")
            return []
        }
    }

    /// Fetch active (pending/snoozed/reminded) memories
    func fetchActiveMemories() -> [MemoryEntity] {
        do {
            return try context.fetch(MemoryEntity.activeMemoriesFetchRequest())
        } catch {
            print("Error fetching active memories: \(error)")
            return []
        }
    }

    /// Fetch memories due today
    func fetchMemoriesDueToday() -> [MemoryEntity] {
        do {
            return try context.fetch(MemoryEntity.dueTodayFetchRequest())
        } catch {
            print("Error fetching today's memories: \(error)")
            return []
        }
    }

    /// Fetch overdue memories
    func fetchOverdueMemories() -> [MemoryEntity] {
        do {
            return try context.fetch(MemoryEntity.overdueFetchRequest())
        } catch {
            print("Error fetching overdue memories: \(error)")
            return []
        }
    }

    /// Fetch memories by category
    func fetchMemories(for category: MemoryCategory) -> [MemoryEntity] {
        do {
            return try context.fetch(MemoryEntity.fetchRequest(for: category))
        } catch {
            print("Error fetching memories for category: \(error)")
            return []
        }
    }

    /// Fetch a specific memory by ID
    func fetchMemory(byId id: UUID) -> MemoryEntity? {
        let request = NSFetchRequest<MemoryEntity>(entityName: "MemoryEntity")
        request.predicate = NSPredicate(format: "id == %@", id as CVarArg)
        request.fetchLimit = 1

        do {
            return try context.fetch(request).first
        } catch {
            print("Error fetching memory by ID: \(error)")
            return nil
        }
    }

    /// Search memories by content
    func searchMemories(query: String) -> [MemoryEntity] {
        let request = NSFetchRequest<MemoryEntity>(entityName: "MemoryEntity")
        request.predicate = NSPredicate(
            format: "content CONTAINS[cd] %@ OR context CONTAINS[cd] %@",
            query, query
        )
        request.sortDescriptors = [
            NSSortDescriptor(keyPath: \MemoryEntity.createdAt, ascending: false)
        ]

        do {
            return try context.fetch(request)
        } catch {
            print("Error searching memories: \(error)")
            return []
        }
    }

    /// Fetch memories due within a specific time range
    func fetchMemoriesDue(within hours: Int) -> [MemoryEntity] {
        let request = NSFetchRequest<MemoryEntity>(entityName: "MemoryEntity")
        let now = Date()
        let futureDate = Calendar.current.date(byAdding: .hour, value: hours, to: now)!

        request.predicate = NSPredicate(
            format: "dueDate >= %@ AND dueDate <= %@ AND reminderStatusRaw == %@",
            now as NSDate,
            futureDate as NSDate,
            ReminderStatus.pending.rawValue
        )
        request.sortDescriptors = [
            NSSortDescriptor(keyPath: \MemoryEntity.dueDate, ascending: true)
        ]

        do {
            return try context.fetch(request)
        } catch {
            print("Error fetching memories due soon: \(error)")
            return []
        }
    }

    // MARK: - Update

    /// Update a memory's content
    func updateContent(_ memory: MemoryEntity, content: String) {
        memory.content = content
        save()
    }

    /// Update a memory's category
    func updateCategory(_ memory: MemoryEntity, category: MemoryCategory) {
        memory.category = category
        save()
    }

    /// Update a memory's due date
    func updateDueDate(_ memory: MemoryEntity, dueDate: Date?, dueTime: Date? = nil) {
        memory.dueDate = dueDate
        memory.dueTime = dueTime
        save()
        refreshCounts()

        // Update or create calendar event
        if dueDate != nil && CalendarIntegration.shared.isAuthorized {
            CalendarIntegration.shared.syncToCalendar(memory)
        } else if dueDate == nil {
            // Remove calendar event if due date is cleared
            CalendarIntegration.shared.deleteEvent(for: memory)
        }
    }

    /// Mark a memory as completed
    func markAsCompleted(_ memory: MemoryEntity) {
        memory.reminderStatus = .completed
        save()
        refreshCounts()

        // Cancel any pending reminder notifications
        ReminderScheduler.shared.cancelReminder(for: memory)

        // Delete calendar event
        CalendarIntegration.shared.deleteEvent(for: memory)

        // Clear escalation history
        if let memoryId = memory.id {
            EscalationEngine.shared.clearEscalationHistory(for: memoryId)
        }
    }

    /// Mark a memory as missed
    func markAsMissed(_ memory: MemoryEntity) {
        memory.reminderStatus = .missed
        save()
        refreshCounts()
    }

    /// Mark a memory as reminded
    func markAsReminded(_ memory: MemoryEntity) {
        memory.reminderStatus = .reminded
        save()
    }

    /// Snooze a memory for a specified duration
    func snooze(_ memory: MemoryEntity, for duration: TimeInterval) {
        memory.reminderStatus = .snoozed
        memory.snoozedUntil = Date().addingTimeInterval(duration)
        save()
        refreshCounts()
    }

    /// Snooze a memory until a specific time
    func snooze(_ memory: MemoryEntity, until date: Date) {
        memory.reminderStatus = .snoozed
        memory.snoozedUntil = date
        save()
        refreshCounts()
    }

    /// Reset a snoozed memory back to pending
    func resetSnooze(_ memory: MemoryEntity) {
        memory.reminderStatus = .pending
        memory.snoozedUntil = nil
        save()
        refreshCounts()
    }

    /// Set roast level override
    func setRoastLevelOverride(_ memory: MemoryEntity, level: RoastLevel?) {
        memory.roastLevelOverride = Int16(level?.rawValue ?? 0)
        save()
    }

    /// Toggle permanent status
    func togglePermanent(_ memory: MemoryEntity) {
        memory.isPermanent.toggle()
        save()
    }

    // MARK: - Delete

    /// Delete a specific memory
    func deleteMemory(_ memory: MemoryEntity) {
        // Cancel any pending reminder notifications
        ReminderScheduler.shared.cancelReminder(for: memory)

        // Delete calendar event
        CalendarIntegration.shared.deleteEvent(for: memory)

        // Clear escalation history
        if let memoryId = memory.id {
            EscalationEngine.shared.clearEscalationHistory(for: memoryId)
        }

        context.delete(memory)
        save()
        refreshCounts()
    }

    /// Delete multiple memories
    func deleteMemories(_ memories: [MemoryEntity]) {
        memories.forEach { context.delete($0) }
        save()
        refreshCounts()
    }

    /// Delete all completed memories
    func deleteCompletedMemories() {
        let request = NSFetchRequest<MemoryEntity>(entityName: "MemoryEntity")
        request.predicate = NSPredicate(format: "reminderStatusRaw == %@", ReminderStatus.completed.rawValue)

        do {
            let completed = try context.fetch(request)
            completed.forEach { context.delete($0) }
            save()
            refreshCounts()
        } catch {
            print("Error deleting completed memories: \(error)")
        }
    }

    // MARK: - Cleanup

    /// Cleanup old memories (older than 3 months, non-permanent)
    /// Returns the count of deleted memories
    @discardableResult
    func performCleanup() -> Int {
        do {
            let oldMemories = try context.fetch(MemoryEntity.cleanupFetchRequest())
            let count = oldMemories.count
            oldMemories.forEach { context.delete($0) }
            save()
            refreshCounts()
            return count
        } catch {
            print("Error during cleanup: \(error)")
            return 0
        }
    }

    // MARK: - Recurring Memories

    /// Process recurring memories that need to be renewed
    func processRecurringMemories() {
        let request = NSFetchRequest<MemoryEntity>(entityName: "MemoryEntity")
        request.predicate = NSPredicate(
            format: "isRecurring == YES AND (reminderStatusRaw == %@ OR reminderStatusRaw == %@)",
            ReminderStatus.completed.rawValue,
            ReminderStatus.missed.rawValue
        )

        do {
            let recurringMemories = try context.fetch(request)

            for memory in recurringMemories {
                guard let pattern = memory.recurrencePattern,
                      let currentDueDate = memory.dueDate else { continue }

                // Calculate next occurrence
                let nextDueDate = pattern.nextOccurrence(from: currentDueDate)

                // Update memory for next occurrence
                memory.dueDate = nextDueDate
                memory.reminderStatus = .pending
                memory.snoozedUntil = nil
            }

            save()
            refreshCounts()
        } catch {
            print("Error processing recurring memories: \(error)")
        }
    }

    // MARK: - Private Helpers

    private func save() {
        persistenceController.save()
    }

    private func refreshCounts() {
        let newMemoriesCount = fetchAllMemories().count
        let newPendingCount = fetchActiveMemories().count
        let newOverdueCount = fetchOverdueMemories().count

        // Ensure @Published updates happen on main thread
        if Thread.isMainThread {
            memoriesCount = newMemoriesCount
            pendingCount = newPendingCount
            overdueCount = newOverdueCount
        } else {
            DispatchQueue.main.async { [weak self] in
                self?.memoriesCount = newMemoriesCount
                self?.pendingCount = newPendingCount
                self?.overdueCount = newOverdueCount
            }
        }
    }
}

// MARK: - Convenience Snooze Durations

extension MemoryService {

    /// Snooze for 1 hour
    func snoozeForOneHour(_ memory: MemoryEntity) {
        snooze(memory, for: 3600)
    }

    /// Snooze for 2 hours
    func snoozeForTwoHours(_ memory: MemoryEntity) {
        snooze(memory, for: 7200)
    }

    /// Snooze until tomorrow morning (9 AM)
    func snoozeUntilTomorrow(_ memory: MemoryEntity) {
        let calendar = Calendar.current
        var components = calendar.dateComponents([.year, .month, .day], from: Date())
        components.day! += 1
        components.hour = 9
        components.minute = 0

        if let tomorrowMorning = calendar.date(from: components) {
            snooze(memory, until: tomorrowMorning)
        }
    }

    /// Snooze until next week (same day, same time)
    func snoozeUntilNextWeek(_ memory: MemoryEntity) {
        snooze(memory, for: 604800)  // 7 days in seconds
    }
}
