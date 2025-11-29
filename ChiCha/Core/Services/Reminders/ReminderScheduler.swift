//
//  ReminderScheduler.swift
//  ChiCha
//
//  Background scheduler service for managing reminder notifications.
//  Calculates optimal reminder times and schedules local notifications.
//

import Foundation
import UserNotifications
import Combine
import CoreData
import AVFoundation

/// Service for scheduling and managing reminder notifications
final class ReminderScheduler: NSObject, ObservableObject {

    // MARK: - Singleton

    static let shared = ReminderScheduler()

    // MARK: - Published Properties

    @Published private(set) var isAuthorized: Bool = false
    @Published private(set) var pendingNotificationCount: Int = 0
    @Published private(set) var lastScheduleUpdate: Date?

    // MARK: - Configuration

    /// Enable reminder notifications
    @Published var remindersEnabled: Bool = true {
        didSet {
            UserDefaults.standard.set(remindersEnabled, forKey: "chicha.reminders.enabled")
            if remindersEnabled {
                rescheduleAllReminders()
            } else {
                cancelAllReminders()
            }
        }
    }

    /// Minutes before due time to send first reminder
    var advanceReminderMinutes: Int = 30 {
        didSet {
            UserDefaults.standard.set(advanceReminderMinutes, forKey: "chicha.reminders.advanceMinutes")
        }
    }

    /// Enable sound for notifications
    var soundEnabled: Bool = true {
        didSet {
            UserDefaults.standard.set(soundEnabled, forKey: "chicha.reminders.soundEnabled")
        }
    }

    /// Enable voice reminders (plays audio clips)
    @Published var voiceRemindersEnabled: Bool = true {
        didSet {
            UserDefaults.standard.set(voiceRemindersEnabled, forKey: "chicha.reminders.voiceEnabled")
        }
    }

    /// Minimum roast level to trigger voice (all levels by default)
    @Published var voiceMinimumLevel: RoastLevel = .whisper {
        didSet {
            UserDefaults.standard.set(voiceMinimumLevel.rawValue, forKey: "chicha.reminders.voiceMinLevel")
        }
    }

    // MARK: - Private Properties

    private let audioManager = AudioManager.shared

    private let notificationCenter = UNUserNotificationCenter.current()
    private let memoryService = MemoryService.shared
    private let escalationEngine = EscalationEngine.shared
    private var cancellables = Set<AnyCancellable>()
    private var backgroundTimer: Timer?

    // Notification category identifiers
    private let reminderCategoryIdentifier = "CHICHA_REMINDER"
    private let escalatedCategoryIdentifier = "CHICHA_ESCALATED"

    // MARK: - Initialization

    override private init() {
        super.init()
        loadSettings()
        setupNotificationCategories()
        checkAuthorizationStatus()
        setupObservers()
    }

    // MARK: - Setup

    private func loadSettings() {
        remindersEnabled = UserDefaults.standard.bool(forKey: "chicha.reminders.enabled")
        advanceReminderMinutes = UserDefaults.standard.integer(forKey: "chicha.reminders.advanceMinutes")
        soundEnabled = UserDefaults.standard.bool(forKey: "chicha.reminders.soundEnabled")
        voiceRemindersEnabled = UserDefaults.standard.bool(forKey: "chicha.reminders.voiceEnabled")

        // Load voice minimum level
        let voiceMinRaw = UserDefaults.standard.integer(forKey: "chicha.reminders.voiceMinLevel")
        if voiceMinRaw > 0, let level = RoastLevel(rawValue: voiceMinRaw) {
            voiceMinimumLevel = level
        }

        // Set defaults if not configured
        if advanceReminderMinutes == 0 {
            advanceReminderMinutes = 30
        }
        if !UserDefaults.standard.bool(forKey: "chicha.reminders.configured") {
            remindersEnabled = true
            soundEnabled = true
            voiceRemindersEnabled = true
            voiceMinimumLevel = .whisper  // Play audio for ALL levels by default
            UserDefaults.standard.set(true, forKey: "chicha.reminders.configured")
        }
    }

    private func setupNotificationCategories() {
        // Actions for reminder notifications
        let snoozeAction = UNNotificationAction(
            identifier: "SNOOZE_1H",
            title: "Snooze 1 Hour",
            options: []
        )

        let snoozeLongAction = UNNotificationAction(
            identifier: "SNOOZE_TOMORROW",
            title: "Snooze Until Tomorrow",
            options: []
        )

        let doneAction = UNNotificationAction(
            identifier: "MARK_DONE",
            title: "Mark Done",
            options: [.destructive]
        )

        let openAction = UNNotificationAction(
            identifier: "OPEN_APP",
            title: "Open ChiCha",
            options: [.foreground]
        )

        // Regular reminder category
        let reminderCategory = UNNotificationCategory(
            identifier: reminderCategoryIdentifier,
            actions: [doneAction, snoozeAction, snoozeLongAction, openAction],
            intentIdentifiers: [],
            options: [.customDismissAction]
        )

        // Escalated reminder category (more urgent actions)
        let escalatedCategory = UNNotificationCategory(
            identifier: escalatedCategoryIdentifier,
            actions: [doneAction, snoozeAction, openAction],
            intentIdentifiers: [],
            options: [.customDismissAction]
        )

        notificationCenter.setNotificationCategories([reminderCategory, escalatedCategory])
        notificationCenter.delegate = self
    }

    private func setupObservers() {
        // Observe memory changes to reschedule
        NotificationCenter.default.publisher(for: .NSManagedObjectContextDidSave)
            .debounce(for: .seconds(1), scheduler: RunLoop.main)
            .sink { [weak self] _ in
                self?.rescheduleAllReminders()
            }
            .store(in: &cancellables)

        // Start background timer for escalation checks
        startBackgroundTimer()
    }

    // MARK: - Authorization

    /// Check current notification authorization status
    func checkAuthorizationStatus() {
        notificationCenter.getNotificationSettings { [weak self] settings in
            DispatchQueue.main.async {
                self?.isAuthorized = settings.authorizationStatus == .authorized
            }
        }
    }

    /// Request notification authorization from user
    func requestAuthorization() async -> Bool {
        do {
            // Note: .criticalAlert requires special entitlement from Apple
            // Using standard options for now
            let granted = try await notificationCenter.requestAuthorization(
                options: [.alert, .sound, .badge]
            )

            await MainActor.run {
                isAuthorized = granted
            }

            if granted {
                rescheduleAllReminders()
            }

            return granted
        } catch {
            print("ReminderScheduler: Authorization request failed - \(error)")
            return false
        }
    }

    // MARK: - Scheduling

    /// Schedule a reminder for a specific memory
    func scheduleReminder(for memory: MemoryEntity) {
        guard remindersEnabled, isAuthorized else { return }
        guard let memoryId = memory.id else { return }

        // Calculate when to send the reminder
        let reminderTimes = calculateReminderTimes(for: memory)

        for (index, reminderTime) in reminderTimes.enumerated() {
            let identifier = "\(memoryId.uuidString)_\(index)"

            // Skip if reminder time is in the past
            guard reminderTime > Date() else { continue }

            // Get roast level for this reminder time
            let timeRemaining = (memory.effectiveDueDate ?? Date()).timeIntervalSince(reminderTime)
            let roastLevel = RoastLevel.level(
                forTimeRemaining: timeRemaining,
                escalatesFaster: memory.category.escalatesFaster
            )

            // Create notification content
            let content = createNotificationContent(for: memory, roastLevel: roastLevel)

            // Create trigger
            let triggerDate = Calendar.current.dateComponents(
                [.year, .month, .day, .hour, .minute, .second],
                from: reminderTime
            )
            let trigger = UNCalendarNotificationTrigger(dateMatching: triggerDate, repeats: false)

            // Create request
            let request = UNNotificationRequest(
                identifier: identifier,
                content: content,
                trigger: trigger
            )

            notificationCenter.add(request) { error in
                if let error = error {
                    print("ReminderScheduler: Failed to schedule reminder - \(error)")
                } else {
                    print("ReminderScheduler: Scheduled reminder for \(reminderTime)")
                }
            }
        }

        updatePendingCount()
    }

    /// Calculate optimal reminder times for a memory
    private func calculateReminderTimes(for memory: MemoryEntity) -> [Date] {
        guard let dueDate = memory.effectiveDueDate else { return [] }

        var times: [Date] = []
        let now = Date()

        // Advance reminder (before due)
        let advanceTime = dueDate.addingTimeInterval(-Double(advanceReminderMinutes * 60))
        if advanceTime > now {
            times.append(advanceTime)
        }

        // Due time reminder
        if dueDate > now {
            times.append(dueDate)
        }

        // Escalation reminders based on category
        let escalationIntervals = escalationEngine.calculateEscalationIntervals(
            for: memory.category,
            fromDueDate: dueDate
        )

        for interval in escalationIntervals {
            let escalationTime = dueDate.addingTimeInterval(interval)
            if escalationTime > now {
                times.append(escalationTime)
            }
        }

        return times.sorted()
    }

    /// Create notification content for a memory
    private func createNotificationContent(for memory: MemoryEntity, roastLevel: RoastLevel) -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()

        // Generate title based on roast level
        content.title = escalationEngine.generateTitle(for: roastLevel, category: memory.category)

        // Generate body with memory content
        content.body = escalationEngine.generateBody(
            for: memory.content ?? "Something important",
            roastLevel: roastLevel,
            category: memory.category
        )

        // Add memory ID for action handling
        content.userInfo = [
            "memoryId": memory.id?.uuidString ?? "",
            "roastLevel": roastLevel.rawValue,
            "category": memory.category.rawValue
        ]

        // Set category for actions
        content.categoryIdentifier = roastLevel >= .push ? escalatedCategoryIdentifier : reminderCategoryIdentifier

        // Sound (Note: .defaultCritical requires special entitlement)
        if soundEnabled && roastLevel.playsAudioByDefault {
            content.sound = .default
        }

        // Badge
        content.badge = NSNumber(value: memoryService.pendingCount)

        // Thread identifier for grouping
        content.threadIdentifier = memory.category.rawValue

        // Interruption level based on roast
        // Note: .critical requires special entitlement, using .timeSensitive as fallback
        if #available(macOS 12.0, *) {
            switch roastLevel {
            case .whisper:
                content.interruptionLevel = .passive
            case .nudge:
                content.interruptionLevel = .active
            case .push, .roast, .brutal:
                content.interruptionLevel = .timeSensitive
            }
        }

        return content
    }

    /// Cancel reminder for a specific memory
    func cancelReminder(for memory: MemoryEntity) {
        guard let memoryId = memory.id else { return }

        // Cancel all notifications for this memory (across all escalation levels)
        let identifierPrefix = memoryId.uuidString
        notificationCenter.getPendingNotificationRequests { [weak self] requests in
            let toRemove = requests
                .filter { $0.identifier.hasPrefix(identifierPrefix) }
                .map { $0.identifier }

            self?.notificationCenter.removePendingNotificationRequests(withIdentifiers: toRemove)
            self?.updatePendingCount()
        }
    }

    /// Reschedule all active reminders
    func rescheduleAllReminders() {
        guard remindersEnabled else { return }

        // Cancel existing
        notificationCenter.removeAllPendingNotificationRequests()

        // Schedule for all active memories with due dates
        let activeMemories = memoryService.fetchActiveMemories()

        for memory in activeMemories {
            if memory.effectiveDueDate != nil && !memory.isCurrentlySnoozed {
                scheduleReminder(for: memory)
            }
        }

        lastScheduleUpdate = Date()
        updatePendingCount()
    }

    /// Cancel all pending reminders
    func cancelAllReminders() {
        notificationCenter.removeAllPendingNotificationRequests()
        notificationCenter.removeAllDeliveredNotifications()
        updatePendingCount()
    }

    // MARK: - Background Timer

    private func startBackgroundTimer() {
        backgroundTimer?.invalidate()

        // Check every 5 minutes for escalations
        backgroundTimer = Timer.scheduledTimer(withTimeInterval: 300, repeats: true) { [weak self] _ in
            self?.checkForEscalations()
        }
    }

    private func checkForEscalations() {
        let overdueMemories = memoryService.fetchOverdueMemories()

        for memory in overdueMemories {
            // Check if we need to send an escalation notification
            let currentLevel = memory.currentRoastLevel
            let lastNotifiedLevel = getLastNotifiedLevel(for: memory)

            if currentLevel > lastNotifiedLevel {
                sendEscalationNotification(for: memory, level: currentLevel)
                setLastNotifiedLevel(currentLevel, for: memory)
            }
        }
    }

    private func sendEscalationNotification(for memory: MemoryEntity, level: RoastLevel) {
        guard let memoryId = memory.id else { return }

        let content = createNotificationContent(for: memory, roastLevel: level)
        let identifier = "\(memoryId.uuidString)_escalation_\(level.rawValue)"

        let request = UNNotificationRequest(
            identifier: identifier,
            content: content,
            trigger: nil // Immediate delivery
        )

        notificationCenter.add(request) { [weak self] error in
            if let error = error {
                print("ReminderScheduler: Failed to send escalation - \(error)")
            } else {
                // Play voice for escalation notification (force = true to interrupt any current audio)
                self?.playVoiceReminder(for: level, force: true)

                // Record escalation
                self?.escalationEngine.recordEscalation(for: memoryId, toLevel: level)
            }
        }
    }

    // MARK: - Level Tracking

    private func getLastNotifiedLevel(for memory: MemoryEntity) -> RoastLevel {
        guard let id = memory.id else { return .whisper }
        let key = "chicha.lastNotified.\(id.uuidString)"
        let rawValue = UserDefaults.standard.integer(forKey: key)
        return RoastLevel(rawValue: rawValue) ?? .whisper
    }

    private func setLastNotifiedLevel(_ level: RoastLevel, for memory: MemoryEntity) {
        guard let id = memory.id else { return }
        let key = "chicha.lastNotified.\(id.uuidString)"
        UserDefaults.standard.set(level.rawValue, forKey: key)
    }

    // MARK: - Voice Reminders

    /// Play voice reminder for a specific roast level
    /// - Parameters:
    ///   - level: The roast level to play audio for
    ///   - force: If true, interrupts any currently playing audio
    func playVoiceReminder(for level: RoastLevel, force: Bool = false) {
        print("[ReminderScheduler] playVoiceReminder called for level: \(level.displayName)")
        print("[ReminderScheduler] voiceRemindersEnabled: \(voiceRemindersEnabled)")
        print("[ReminderScheduler] voiceMinimumLevel: \(voiceMinimumLevel.displayName)")
        print("[ReminderScheduler] audioManager.isMuted: \(audioManager.isMuted)")

        guard voiceRemindersEnabled else {
            print("[ReminderScheduler] Voice reminders disabled, skipping")
            return
        }
        guard level >= voiceMinimumLevel else {
            print("[ReminderScheduler] Level \(level.displayName) is below minimum \(voiceMinimumLevel.displayName), skipping")
            return
        }
        guard !audioManager.isMuted else {
            print("[ReminderScheduler] Audio is muted, skipping")
            return
        }

        print("[ReminderScheduler] Playing audio for level: \(level.displayName)")

        // Play on main thread
        DispatchQueue.main.async { [weak self] in
            self?.audioManager.play(for: level, force: force)
        }
    }

    /// Play voice reminder for a memory's current roast level
    func playVoiceReminder(for memory: MemoryEntity) {
        let level = memory.currentRoastLevel
        playVoiceReminder(for: level)
    }

    /// Check if voice should play for a given level
    func shouldPlayVoice(for level: RoastLevel) -> Bool {
        return voiceRemindersEnabled && level >= voiceMinimumLevel && !audioManager.isMuted
    }

    // MARK: - Helpers

    private func updatePendingCount() {
        notificationCenter.getPendingNotificationRequests { [weak self] requests in
            DispatchQueue.main.async {
                self?.pendingNotificationCount = requests.count
            }
        }
    }
}

// MARK: - UNUserNotificationCenterDelegate

extension ReminderScheduler: UNUserNotificationCenterDelegate {

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        print("[ReminderScheduler] willPresent called - notification received")

        // Extract roast level from notification
        let userInfo = notification.request.content.userInfo
        print("[ReminderScheduler] userInfo: \(userInfo)")

        if let roastLevelRaw = userInfo["roastLevel"] as? Int,
           let roastLevel = RoastLevel(rawValue: roastLevelRaw) {

            print("[ReminderScheduler] Roast level: \(roastLevel.displayName) (raw: \(roastLevelRaw))")

            // Play voice reminder for appropriate levels
            playVoiceReminder(for: roastLevel, force: true)

            // Post notification that reminder fired (for UI updates)
            NotificationCenter.default.post(
                name: .reminderFired,
                object: nil,
                userInfo: userInfo
            )
        } else {
            print("[ReminderScheduler] Could not extract roast level from notification")
        }

        // Show notification even when app is in foreground
        completionHandler([.banner, .sound, .badge])
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let userInfo = response.notification.request.content.userInfo

        guard let memoryIdString = userInfo["memoryId"] as? String,
              let memoryId = UUID(uuidString: memoryIdString),
              let memory = memoryService.fetchMemory(byId: memoryId) else {
            completionHandler()
            return
        }

        switch response.actionIdentifier {
        case "SNOOZE_1H":
            memoryService.snoozeForOneHour(memory)
            cancelReminder(for: memory)
            // Reschedule for after snooze
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                self?.scheduleReminder(for: memory)
            }

        case "SNOOZE_TOMORROW":
            memoryService.snoozeUntilTomorrow(memory)
            cancelReminder(for: memory)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                self?.scheduleReminder(for: memory)
            }

        case "MARK_DONE":
            memoryService.markAsCompleted(memory)
            cancelReminder(for: memory)

        case "OPEN_APP":
            // Post notification to open main window
            NotificationCenter.default.post(name: .openMainWindow, object: nil)

        case UNNotificationDefaultActionIdentifier:
            // User tapped the notification
            NotificationCenter.default.post(name: .openMainWindow, object: nil)

        case UNNotificationDismissActionIdentifier:
            // User dismissed - do nothing
            break

        default:
            break
        }

        completionHandler()
    }
}

// MARK: - Notification Names

extension Notification.Name {
    static let reminderFired = Notification.Name("com.chicha.reminderFired")
    static let reminderSnoozed = Notification.Name("com.chicha.reminderSnoozed")
}
