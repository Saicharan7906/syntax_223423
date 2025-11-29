//
//  Memory+Extensions.swift
//  ChiCha
//
//  Provides type-safe computed properties for MemoryEntity Core Data class.
//  This bridges the raw string values stored in Core Data to our Swift enums.
//

import Foundation
import CoreData

extension MemoryEntity {

    // MARK: - Category

    /// Type-safe category accessor
    var category: MemoryCategory {
        get {
            MemoryCategory(rawValue: categoryRaw ?? "random_misc") ?? .randomMisc
        }
        set {
            categoryRaw = newValue.rawValue
        }
    }

    // MARK: - Reminder Status

    /// Type-safe reminder status accessor
    var reminderStatus: ReminderStatus {
        get {
            ReminderStatus(rawValue: reminderStatusRaw ?? "pending") ?? .pending
        }
        set {
            reminderStatusRaw = newValue.rawValue
        }
    }

    // MARK: - Source

    /// Type-safe source accessor
    var source: MemorySource {
        get {
            MemorySource(rawValue: sourceRaw ?? "manual") ?? .manual
        }
        set {
            sourceRaw = newValue.rawValue
        }
    }

    // MARK: - Recurrence Pattern

    /// Type-safe recurrence pattern accessor (optional)
    var recurrencePattern: RecurrencePattern? {
        get {
            guard let raw = recurrencePatternRaw else { return nil }
            return RecurrencePattern(rawValue: raw)
        }
        set {
            recurrencePatternRaw = newValue?.rawValue
        }
    }

    // MARK: - Roast Level

    /// Get the current roast level based on time remaining
    var currentRoastLevel: RoastLevel {
        // Check for manual override first
        if roastLevelOverride > 0, let override = RoastLevel(rawValue: Int(roastLevelOverride)) {
            return override
        }

        // If no due date, return whisper (lowest level)
        guard let dueDate = effectiveDueDate else {
            return .whisper
        }

        let timeRemaining = dueDate.timeIntervalSinceNow
        return RoastLevel.level(forTimeRemaining: timeRemaining, escalatesFaster: category.escalatesFaster)
    }

    /// The effective due date/time combining dueDate and dueTime
    var effectiveDueDate: Date? {
        guard let date = dueDate else { return nil }

        // If we have a specific time, combine date and time
        if let time = dueTime {
            let calendar = Calendar.current
            let dateComponents = calendar.dateComponents([.year, .month, .day], from: date)
            let timeComponents = calendar.dateComponents([.hour, .minute], from: time)

            var combined = DateComponents()
            combined.year = dateComponents.year
            combined.month = dateComponents.month
            combined.day = dateComponents.day
            combined.hour = timeComponents.hour
            combined.minute = timeComponents.minute

            return calendar.date(from: combined)
        }

        return date
    }

    // MARK: - Status Checks

    /// Whether this memory is overdue
    var isOverdue: Bool {
        guard let dueDate = effectiveDueDate else { return false }
        return dueDate < Date()
    }

    /// Whether this memory is due today
    var isDueToday: Bool {
        guard let dueDate = effectiveDueDate else { return false }
        return Calendar.current.isDateInToday(dueDate)
    }

    /// Whether this memory is due this week
    var isDueThisWeek: Bool {
        guard let dueDate = effectiveDueDate else { return false }
        let calendar = Calendar.current
        let now = Date()
        guard let weekEnd = calendar.date(byAdding: .day, value: 7, to: now) else { return false }
        return dueDate >= now && dueDate <= weekEnd
    }

    /// Whether this memory should be cleaned up (past retention period)
    var shouldCleanup: Bool {
        // Permanent memories are never cleaned up
        if isPermanent { return false }

        // Check if created more than 3 months ago
        guard let createdAt = createdAt else { return false }
        let threeMonthsAgo = Calendar.current.date(byAdding: .month, value: -3, to: Date())!
        return createdAt < threeMonthsAgo
    }

    // MARK: - Snoozed Status

    /// Whether the memory is currently snoozed
    var isCurrentlySnoozed: Bool {
        guard reminderStatus == .snoozed, let snoozedUntil = snoozedUntil else {
            return false
        }
        return snoozedUntil > Date()
    }

    // MARK: - Convenience Initializer

    /// Create a new memory with default values
    static func create(
        in context: NSManagedObjectContext,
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
        let memory = MemoryEntity(context: context)
        memory.id = UUID()
        memory.content = content
        memory.category = category
        memory.source = source
        memory.createdAt = Date()
        memory.dueDate = dueDate
        memory.dueTime = dueTime
        memory.isRecurring = isRecurring
        memory.recurrencePattern = recurrencePattern
        memory.isPermanent = isPermanent
        memory.context = additionalContext
        memory.reminderStatus = .pending
        return memory
    }
}

// MARK: - Fetch Request Helpers

extension MemoryEntity {

    /// Fetch request for all active (non-completed, non-missed) memories
    static func activeMemoriesFetchRequest() -> NSFetchRequest<MemoryEntity> {
        let request = NSFetchRequest<MemoryEntity>(entityName: "MemoryEntity")
        request.predicate = NSPredicate(
            format: "reminderStatusRaw != %@ AND reminderStatusRaw != %@",
            ReminderStatus.completed.rawValue,
            ReminderStatus.missed.rawValue
        )
        request.sortDescriptors = [
            NSSortDescriptor(keyPath: \MemoryEntity.dueDate, ascending: true)
        ]
        return request
    }

    /// Fetch request for memories due today
    static func dueTodayFetchRequest() -> NSFetchRequest<MemoryEntity> {
        let request = NSFetchRequest<MemoryEntity>(entityName: "MemoryEntity")
        let calendar = Calendar.current
        let startOfDay = calendar.startOfDay(for: Date())
        let endOfDay = calendar.date(byAdding: .day, value: 1, to: startOfDay)!

        request.predicate = NSPredicate(
            format: "dueDate >= %@ AND dueDate < %@ AND reminderStatusRaw != %@",
            startOfDay as NSDate,
            endOfDay as NSDate,
            ReminderStatus.completed.rawValue
        )
        request.sortDescriptors = [
            NSSortDescriptor(keyPath: \MemoryEntity.dueDate, ascending: true)
        ]
        return request
    }

    /// Fetch request for overdue memories
    static func overdueFetchRequest() -> NSFetchRequest<MemoryEntity> {
        let request = NSFetchRequest<MemoryEntity>(entityName: "MemoryEntity")
        request.predicate = NSPredicate(
            format: "dueDate < %@ AND reminderStatusRaw != %@ AND reminderStatusRaw != %@",
            Date() as NSDate,
            ReminderStatus.completed.rawValue,
            ReminderStatus.missed.rawValue
        )
        request.sortDescriptors = [
            NSSortDescriptor(keyPath: \MemoryEntity.dueDate, ascending: true)
        ]
        return request
    }

    /// Fetch request for memories by category
    static func fetchRequest(for category: MemoryCategory) -> NSFetchRequest<MemoryEntity> {
        let request = NSFetchRequest<MemoryEntity>(entityName: "MemoryEntity")
        request.predicate = NSPredicate(format: "categoryRaw == %@", category.rawValue)
        request.sortDescriptors = [
            NSSortDescriptor(keyPath: \MemoryEntity.dueDate, ascending: true)
        ]
        return request
    }

    /// Fetch request for memories that should be cleaned up (older than 3 months, non-permanent)
    static func cleanupFetchRequest() -> NSFetchRequest<MemoryEntity> {
        let request = NSFetchRequest<MemoryEntity>(entityName: "MemoryEntity")
        let threeMonthsAgo = Calendar.current.date(byAdding: .month, value: -3, to: Date())!

        request.predicate = NSPredicate(
            format: "createdAt < %@ AND isPermanent == NO",
            threeMonthsAgo as NSDate
        )
        return request
    }
}
