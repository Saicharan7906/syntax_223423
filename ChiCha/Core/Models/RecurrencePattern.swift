//
//  RecurrencePattern.swift
//  ChiCha
//
//  Defines patterns for recurring memories (daily, weekly, monthly, yearly).
//

import Foundation

/// Patterns for recurring reminders
enum RecurrencePattern: String, CaseIterable, Codable {
    case daily = "daily"
    case weekly = "weekly"
    case monthly = "monthly"
    case yearly = "yearly"

    // MARK: - Display Properties

    /// Human-readable display name
    var displayName: String {
        switch self {
        case .daily:
            return "Daily"
        case .weekly:
            return "Weekly"
        case .monthly:
            return "Monthly"
        case .yearly:
            return "Yearly"
        }
    }

    /// SF Symbol icon
    var iconName: String {
        switch self {
        case .daily:
            return "sunrise.fill"
        case .weekly:
            return "calendar.badge.clock"
        case .monthly:
            return "calendar"
        case .yearly:
            return "calendar.badge.exclamationmark"
        }
    }

    // MARK: - Date Calculation

    /// Calculate the next occurrence date from a given date
    /// - Parameter from: The reference date
    /// - Returns: The next occurrence date
    func nextOccurrence(from date: Date) -> Date {
        let calendar = Calendar.current

        switch self {
        case .daily:
            return calendar.date(byAdding: .day, value: 1, to: date) ?? date
        case .weekly:
            return calendar.date(byAdding: .weekOfYear, value: 1, to: date) ?? date
        case .monthly:
            return calendar.date(byAdding: .month, value: 1, to: date) ?? date
        case .yearly:
            return calendar.date(byAdding: .year, value: 1, to: date) ?? date
        }
    }

    /// Get a descriptive string for the recurrence
    /// - Parameter date: The recurring date
    /// - Returns: Human-readable description
    func description(for date: Date) -> String {
        let formatter = DateFormatter()

        switch self {
        case .daily:
            formatter.dateFormat = "h:mm a"
            return "Every day at \(formatter.string(from: date))"
        case .weekly:
            formatter.dateFormat = "EEEE 'at' h:mm a"
            return "Every \(formatter.string(from: date))"
        case .monthly:
            formatter.dateFormat = "d"
            let day = formatter.string(from: date)
            return "Monthly on the \(day)\(daySuffix(for: Int(day) ?? 1))"
        case .yearly:
            formatter.dateFormat = "MMMM d"
            return "Every year on \(formatter.string(from: date))"
        }
    }

    /// Get the ordinal suffix for a day number
    private func daySuffix(for day: Int) -> String {
        switch day {
        case 1, 21, 31:
            return "st"
        case 2, 22:
            return "nd"
        case 3, 23:
            return "rd"
        default:
            return "th"
        }
    }
}
