//
//  MissedReminderHandler.swift
//  ChiCha
//
//  Handles detection and notification of missed reminders.
//  Updates status to "missed", delivers brutal notifications, and provides summaries.
//

import Foundation
import UserNotifications
import Combine

/// Service for handling missed reminders
final class MissedReminderHandler: ObservableObject {

    // MARK: - Singleton

    static let shared = MissedReminderHandler()

    // MARK: - Published Properties

    @Published private(set) var missedCount: Int = 0
    @Published private(set) var lastCheckDate: Date?

    // MARK: - Private Properties

    private let memoryService = MemoryService.shared
    private let escalationEngine = EscalationEngine.shared
    private let scheduler = ReminderScheduler.shared
    private var cancellables = Set<AnyCancellable>()
    private var checkTimer: Timer?

    // Grace period before marking as missed (in seconds)
    private let gracePeriod: TimeInterval = 3600 // 1 hour after due

    // MARK: - Initialization

    private init() {
        setupPeriodicCheck()
    }

    // MARK: - Setup

    private func setupPeriodicCheck() {
        // Check for missed reminders every 15 minutes
        checkTimer = Timer.scheduledTimer(withTimeInterval: 900, repeats: true) { [weak self] _ in
            self?.checkForMissedReminders()
        }

        // Also check on app launch
        checkForMissedReminders()
    }

    // MARK: - Missed Detection

    /// Check for and process any missed reminders
    func checkForMissedReminders() {
        let overdueMemories = memoryService.fetchOverdueMemories()
        var newlyMissed: [MemoryEntity] = []

        for memory in overdueMemories {
            guard let dueDate = memory.effectiveDueDate else { continue }

            // Check if past grace period and not already marked as missed
            let timeSinceDue = Date().timeIntervalSince(dueDate)
            if timeSinceDue > gracePeriod && memory.reminderStatus != .missed {
                // Mark as missed
                markAsMissed(memory)
                newlyMissed.append(memory)
            }
        }

        // Update count
        missedCount = memoryService.fetchMissedMemories().count
        lastCheckDate = Date()

        // Send brutal notification for newly missed
        if !newlyMissed.isEmpty {
            sendMissedNotifications(for: newlyMissed)
        }
    }

    /// Mark a memory as missed
    private func markAsMissed(_ memory: MemoryEntity) {
        memory.reminderStatus = .missed
        PersistenceController.shared.save()

        // Record escalation to brutal
        if let memoryId = memory.id {
            escalationEngine.recordEscalation(for: memoryId, toLevel: .brutal)
        }

        print("[MissedReminderHandler] Marked memory as missed: \(memory.content ?? "unknown")")
    }

    // MARK: - Notifications

    /// Send brutal notifications for missed reminders
    private func sendMissedNotifications(for memories: [MemoryEntity]) {
        for memory in memories {
            sendBrutalNotification(for: memory)
        }

        // Also show alert if multiple missed
        if memories.count > 1 {
            sendSummaryNotification(count: memories.count)
        }
    }

    /// Send a brutal notification for a missed reminder
    private func sendBrutalNotification(for memory: MemoryEntity) {
        let content = UNMutableNotificationContent()

        content.title = escalationEngine.generateTitle(for: .brutal, category: memory.category)
        content.body = escalationEngine.generateBody(
            for: memory.content ?? "Something important",
            roastLevel: .brutal,
            category: memory.category
        )

        content.userInfo = [
            "memoryId": memory.id?.uuidString ?? "",
            "roastLevel": RoastLevel.brutal.rawValue,
            "category": memory.category.rawValue,
            "isMissed": true
        ]

        content.sound = .default
        content.categoryIdentifier = "CHICHA_ESCALATED"

        if #available(macOS 12.0, *) {
            content.interruptionLevel = .timeSensitive
        }

        let identifier = "missed_\(memory.id?.uuidString ?? UUID().uuidString)"
        let request = UNNotificationRequest(
            identifier: identifier,
            content: content,
            trigger: nil
        )

        UNUserNotificationCenter.current().add(request) { [weak self] error in
            if error == nil {
                // Play brutal voice
                self?.scheduler.playVoiceReminder(for: .brutal, force: true)

                // Show urgent alert
                if let memory = memory as? MemoryEntity {
                    DispatchQueue.main.async {
                        UrgentAlertManager.shared.showAlert(for: memory, level: .brutal)
                    }
                }
            }
        }
    }

    /// Send a summary notification for multiple missed reminders
    private func sendSummaryNotification(count: Int) {
        let content = UNMutableNotificationContent()

        content.title = "You've Really Done It Now"
        content.body = "You missed \(count) things. \(count > 3 ? "I'm honestly impressed at this level of negligence." : "Care to explain yourself?")"
        content.sound = .default

        let request = UNNotificationRequest(
            identifier: "missed_summary_\(UUID().uuidString)",
            content: content,
            trigger: nil
        )

        UNUserNotificationCenter.current().add(request)
    }

    // MARK: - Summary Generation

    /// Generate a chat summary of missed reminders
    func generateMissedSummary() -> String? {
        let missedMemories = memoryService.fetchMissedMemories()

        guard !missedMemories.isEmpty else { return nil }

        var summary = "🔥 **Missed Reminders Report** 🔥\n\n"

        if missedMemories.count == 1 {
            summary += "You missed 1 thing. Just one. And yet here we are.\n\n"
        } else {
            summary += "You missed \(missedMemories.count) things. Congratulations on your commitment to chaos.\n\n"
        }

        // Group by category
        let grouped = Dictionary(grouping: missedMemories) { $0.category }

        for (category, memories) in grouped.sorted(by: { $0.key.rawValue < $1.key.rawValue }) {
            summary += "**\(category.displayName)** (\(memories.count)):\n"

            for memory in memories.prefix(3) {
                let content = memory.content ?? "Unknown"
                let truncated = content.count > 40 ? String(content.prefix(40)) + "..." : content
                summary += "• \(truncated)\n"
            }

            if memories.count > 3 {
                summary += "• ...and \(memories.count - 3) more\n"
            }

            summary += "\n"
        }

        // Add sarcastic closer based on categories
        if grouped.keys.contains(.girlfriendStuff) {
            summary += "💔 *The girlfriend stuff is particularly concerning. Good luck with that.*"
        } else if grouped.keys.contains(.workMeetings) {
            summary += "📉 *Your career trajectory is looking... interesting.*"
        } else {
            summary += "🤷 *But sure, keep telling yourself you've got it all under control.*"
        }

        return summary
    }

    /// Generate yesterday's missed summary (for morning greeting)
    func generateYesterdaysSummary() -> String? {
        let calendar = Calendar.current
        let yesterday = calendar.date(byAdding: .day, value: -1, to: Date())!
        let startOfYesterday = calendar.startOfDay(for: yesterday)
        let endOfYesterday = calendar.date(byAdding: .day, value: 1, to: startOfYesterday)!

        let missedMemories = memoryService.fetchMissedMemories().filter { memory in
            guard let dueDate = memory.effectiveDueDate else { return false }
            return dueDate >= startOfYesterday && dueDate < endOfYesterday
        }

        guard !missedMemories.isEmpty else { return nil }

        if missedMemories.count == 1 {
            let content = missedMemories[0].content ?? "something"
            return "By the way, you missed \"\(content)\" yesterday. Just thought you should know."
        } else {
            return "Oh, and you missed \(missedMemories.count) things yesterday. \(missedMemories.count > 2 ? "Impressive, really." : "Classic you.")"
        }
    }

    // MARK: - Recovery Actions

    /// Attempt to recover a missed reminder (reschedule or complete)
    func recoverMissedReminder(_ memory: MemoryEntity, action: MissedRecoveryAction) {
        switch action {
        case .reschedule(let newDate):
            memory.dueDate = newDate
            memory.reminderStatus = .pending
            PersistenceController.shared.save()
            scheduler.scheduleReminder(for: memory)

        case .complete:
            memoryService.markAsCompleted(memory)

        case .delete:
            memoryService.deleteMemory(memory)

        case .acknowledge:
            // Just acknowledge, keep as missed for records
            break
        }

        // Update count
        missedCount = memoryService.fetchMissedMemories().count
    }
}

// MARK: - Recovery Action

enum MissedRecoveryAction {
    case reschedule(Date)
    case complete
    case delete
    case acknowledge
}

// MARK: - MemoryService Extension

extension MemoryService {

    /// Fetch all memories marked as missed
    func fetchMissedMemories() -> [MemoryEntity] {
        let request = MemoryEntity.fetchRequest()
        request.predicate = NSPredicate(
            format: "reminderStatusRaw == %@",
            ReminderStatus.missed.rawValue
        )
        request.sortDescriptors = [
            NSSortDescriptor(keyPath: \MemoryEntity.dueDate, ascending: true)
        ]

        do {
            return try PersistenceController.shared.viewContext.fetch(request)
        } catch {
            print("[MemoryService] Failed to fetch missed memories: \(error)")
            return []
        }
    }
}
