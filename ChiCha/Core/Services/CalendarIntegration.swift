//
//  CalendarIntegration.swift
//  ChiCha
//
//  Integrates with macOS Calendar via EventKit.
//  Creates calendar events from memories and can detect existing events.
//

import Foundation
import EventKit
import Combine

/// Service for calendar integration via EventKit
final class CalendarIntegration: ObservableObject {

    // MARK: - Singleton

    static let shared = CalendarIntegration()

    // MARK: - Published Properties

    @Published private(set) var isAuthorized: Bool = false
    @Published private(set) var calendars: [EKCalendar] = []
    @Published var selectedCalendarIdentifier: String? {
        didSet {
            UserDefaults.standard.set(selectedCalendarIdentifier, forKey: "chicha.calendar.selectedId")
        }
    }

    /// Whether to automatically create calendar events for new memories with due dates
    @Published var autoCreateEvents: Bool = false {
        didSet {
            UserDefaults.standard.set(autoCreateEvents, forKey: "chicha.calendar.autoCreate")
        }
    }

    // MARK: - Private Properties

    private let eventStore = EKEventStore()
    private var cancellables = Set<AnyCancellable>()

    // MARK: - Initialization

    private init() {
        loadSettings()
        checkAuthorizationStatus()
    }

    private func loadSettings() {
        selectedCalendarIdentifier = UserDefaults.standard.string(forKey: "chicha.calendar.selectedId")
        autoCreateEvents = UserDefaults.standard.bool(forKey: "chicha.calendar.autoCreate")
    }

    // MARK: - Authorization

    /// Check current calendar authorization status
    func checkAuthorizationStatus() {
        let status = EKEventStore.authorizationStatus(for: .event)

        switch status {
        case .authorized, .fullAccess:
            isAuthorized = true
            loadCalendars()
        case .writeOnly:
            // Can write but not read - still useful
            isAuthorized = true
            loadCalendars()
        default:
            isAuthorized = false
        }
    }

    /// Request calendar access
    func requestAccess() async -> Bool {
        print("[CalendarIntegration] Requesting calendar access...")

        // Check current status first
        let currentStatus = EKEventStore.authorizationStatus(for: .event)
        print("[CalendarIntegration] Current status: \(currentStatus.rawValue)")

        // If already denied, user must go to System Preferences
        if currentStatus == .denied {
            print("[CalendarIntegration] Access was previously denied. User must enable in System Preferences.")
            return false
        }

        // If already authorized, just return true
        if currentStatus == .authorized || currentStatus == .fullAccess {
            await MainActor.run {
                isAuthorized = true
                loadCalendars()
            }
            print("[CalendarIntegration] Already authorized")
            return true
        }

        do {
            if #available(macOS 14.0, *) {
                print("[CalendarIntegration] Requesting full access (macOS 14+)...")
                let granted = try await eventStore.requestFullAccessToEvents()
                print("[CalendarIntegration] Full access result: \(granted)")
                await MainActor.run {
                    isAuthorized = granted
                    if granted {
                        loadCalendars()
                    }
                }
                return granted
            } else {
                print("[CalendarIntegration] Requesting access (legacy)...")
                let granted = try await eventStore.requestAccess(to: .event)
                print("[CalendarIntegration] Access result: \(granted)")
                await MainActor.run {
                    isAuthorized = granted
                    if granted {
                        loadCalendars()
                    }
                }
                return granted
            }
        } catch {
            print("[CalendarIntegration] Authorization failed: \(error)")
            return false
        }
    }

    // MARK: - Calendar Management

    /// Load available calendars
    private func loadCalendars() {
        calendars = eventStore.calendars(for: .event).filter { calendar in
            // Filter to writable calendars
            calendar.allowsContentModifications
        }

        // Select default calendar if none selected
        if selectedCalendarIdentifier == nil {
            selectedCalendarIdentifier = eventStore.defaultCalendarForNewEvents?.calendarIdentifier
        }

        print("[CalendarIntegration] Loaded \(calendars.count) calendars")
    }

    /// Get the selected calendar or default
    var selectedCalendar: EKCalendar? {
        if let identifier = selectedCalendarIdentifier {
            return eventStore.calendar(withIdentifier: identifier)
        }
        return eventStore.defaultCalendarForNewEvents
    }

    // MARK: - Event Creation

    /// Create a calendar event from a memory
    /// - Parameters:
    ///   - memory: The memory to create an event for
    ///   - addAlert: Whether to add a reminder alert
    /// - Returns: The created event identifier, or nil if failed
    @discardableResult
    func createEvent(for memory: MemoryEntity, addAlert: Bool = true) -> String? {
        guard isAuthorized else {
            print("[CalendarIntegration] Not authorized to create events")
            return nil
        }

        guard let calendar = selectedCalendar else {
            print("[CalendarIntegration] No calendar selected")
            return nil
        }

        guard let dueDate = memory.effectiveDueDate else {
            print("[CalendarIntegration] Memory has no due date")
            return nil
        }

        let event = EKEvent(eventStore: eventStore)

        // Event title with CHICHA branding
        event.title = "📌 \(memory.content ?? "CHICHA Reminder")"

        // Notes with context
        var notes = "Created by CHICHA\n"
        notes += "Category: \(memory.category.displayName)\n"
        if let context = memory.context, !context.isEmpty {
            notes += "Context: \(context)\n"
        }
        notes += "\n---\nManaged by CHICHA - Your sarcastic AI assistant"
        event.notes = notes

        // Date/time
        event.startDate = dueDate
        event.endDate = dueDate.addingTimeInterval(3600) // 1 hour duration
        event.isAllDay = memory.dueTime == nil

        // Calendar
        event.calendar = calendar

        // Alert (30 minutes before)
        if addAlert {
            let alarm = EKAlarm(relativeOffset: -1800) // 30 min before
            event.addAlarm(alarm)
        }

        // URL to identify CHICHA events
        if let memoryId = memory.id {
            event.url = URL(string: "chicha://memory/\(memoryId.uuidString)")
        }

        // Save event
        do {
            try eventStore.save(event, span: .thisEvent)

            // Store event identifier in memory for later reference
            memory.calendarEventId = event.eventIdentifier
            PersistenceController.shared.save()

            print("[CalendarIntegration] Created event: \(event.title ?? "unknown")")
            return event.eventIdentifier

        } catch {
            print("[CalendarIntegration] Failed to save event: \(error)")
            return nil
        }
    }

    /// Update an existing calendar event for a memory
    func updateEvent(for memory: MemoryEntity) -> Bool {
        guard isAuthorized,
              let eventId = memory.calendarEventId,
              let event = eventStore.event(withIdentifier: eventId) else {
            return false
        }

        // Update event details
        event.title = "📌 \(memory.content ?? "CHICHA Reminder")"

        if let dueDate = memory.effectiveDueDate {
            event.startDate = dueDate
            event.endDate = dueDate.addingTimeInterval(3600)
            event.isAllDay = memory.dueTime == nil
        }

        do {
            try eventStore.save(event, span: .thisEvent)
            print("[CalendarIntegration] Updated event: \(event.title ?? "unknown")")
            return true
        } catch {
            print("[CalendarIntegration] Failed to update event: \(error)")
            return false
        }
    }

    /// Delete a calendar event for a memory
    func deleteEvent(for memory: MemoryEntity) -> Bool {
        guard isAuthorized,
              let eventId = memory.calendarEventId,
              let event = eventStore.event(withIdentifier: eventId) else {
            return false
        }

        do {
            try eventStore.remove(event, span: .thisEvent)
            memory.calendarEventId = nil
            PersistenceController.shared.save()
            print("[CalendarIntegration] Deleted event")
            return true
        } catch {
            print("[CalendarIntegration] Failed to delete event: \(error)")
            return false
        }
    }

    // MARK: - Event Detection

    /// Find calendar events for a specific date range
    func findEvents(from startDate: Date, to endDate: Date) -> [EKEvent] {
        guard isAuthorized else { return [] }

        let predicate = eventStore.predicateForEvents(
            withStart: startDate,
            end: endDate,
            calendars: nil
        )

        return eventStore.events(matching: predicate)
    }

    /// Find today's calendar events
    func findTodaysEvents() -> [EKEvent] {
        let calendar = Calendar.current
        let startOfDay = calendar.startOfDay(for: Date())
        let endOfDay = calendar.date(byAdding: .day, value: 1, to: startOfDay)!

        return findEvents(from: startOfDay, to: endOfDay)
    }

    /// Check if a memory has a corresponding calendar event
    func hasCalendarEvent(for memory: MemoryEntity) -> Bool {
        guard let eventId = memory.calendarEventId else { return false }
        return eventStore.event(withIdentifier: eventId) != nil
    }

    // MARK: - Sync

    /// Sync a memory to calendar (create or update)
    func syncToCalendar(_ memory: MemoryEntity) {
        guard isAuthorized, memory.dueDate != nil else { return }

        if let eventId = memory.calendarEventId,
           eventStore.event(withIdentifier: eventId) != nil {
            // Update existing
            updateEvent(for: memory)
        } else {
            // Create new
            createEvent(for: memory)
        }
    }

    /// Remove all CHICHA events from calendar
    func removeAllChichaEvents() {
        guard isAuthorized else { return }

        let calendar = Calendar.current
        let startDate = calendar.date(byAdding: .year, value: -1, to: Date())!
        let endDate = calendar.date(byAdding: .year, value: 1, to: Date())!

        let events = findEvents(from: startDate, to: endDate)

        for event in events {
            if event.url?.scheme == "chicha" {
                do {
                    try eventStore.remove(event, span: .thisEvent)
                } catch {
                    print("[CalendarIntegration] Failed to remove event: \(error)")
                }
            }
        }

        print("[CalendarIntegration] Removed all CHICHA events")
    }
}

// MARK: - MemoryEntity Extension

extension MemoryEntity {
    /// Calendar event identifier (stored in context field with prefix)
    var calendarEventId: String? {
        get {
            guard let context = self.context else { return nil }
            let prefix = "calendar_event:"
            if context.hasPrefix(prefix) {
                return String(context.dropFirst(prefix.count))
            }
            // Check if stored separately
            return UserDefaults.standard.string(forKey: "chicha.calendar.event.\(id?.uuidString ?? "")")
        }
        set {
            if let newValue = newValue, let memoryId = id {
                UserDefaults.standard.set(newValue, forKey: "chicha.calendar.event.\(memoryId.uuidString)")
            } else if let memoryId = id {
                UserDefaults.standard.removeObject(forKey: "chicha.calendar.event.\(memoryId.uuidString)")
            }
        }
    }
}
