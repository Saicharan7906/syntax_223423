//
//  ReminderStatus.swift
//  ChiCha
//
//  Tracks the current status of a memory's reminder.
//

import Foundation

/// Status of a memory's reminder
enum ReminderStatus: String, CaseIterable, Codable {
    case pending = "pending"        // Waiting to be reminded
    case reminded = "reminded"      // User has been reminded
    case snoozed = "snoozed"        // User snoozed the reminder
    case completed = "completed"    // User marked as done
    case missed = "missed"          // Deadline passed without completion

    // MARK: - Display Properties

    /// Human-readable display name
    var displayName: String {
        switch self {
        case .pending:
            return "Pending"
        case .reminded:
            return "Reminded"
        case .snoozed:
            return "Snoozed"
        case .completed:
            return "Completed"
        case .missed:
            return "Missed"
        }
    }

    /// SF Symbol icon for the status
    var iconName: String {
        switch self {
        case .pending:
            return "clock"
        case .reminded:
            return "bell.fill"
        case .snoozed:
            return "moon.zzz.fill"
        case .completed:
            return "checkmark.circle.fill"
        case .missed:
            return "xmark.circle.fill"
        }
    }

    /// Color name for the status (use with Color asset or Color(statusName))
    var colorName: String {
        switch self {
        case .pending:
            return "statusPending"      // Blue
        case .reminded:
            return "statusReminded"     // Orange
        case .snoozed:
            return "statusSnoozed"      // Purple
        case .completed:
            return "statusCompleted"    // Green
        case .missed:
            return "statusMissed"       // Red
        }
    }

    // MARK: - State Checks

    /// Whether this status is considered "active" (needs attention)
    var isActive: Bool {
        switch self {
        case .pending, .reminded, .snoozed:
            return true
        case .completed, .missed:
            return false
        }
    }

    /// Whether the memory can be edited in this status
    var isEditable: Bool {
        switch self {
        case .pending, .snoozed:
            return true
        case .reminded, .completed, .missed:
            return false
        }
    }

    /// Whether reminders should still fire for this status
    var shouldRemind: Bool {
        switch self {
        case .pending, .snoozed:
            return true
        default:
            return false
        }
    }
}
