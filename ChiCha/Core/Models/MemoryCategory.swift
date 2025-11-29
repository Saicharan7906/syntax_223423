//
//  MemoryCategory.swift
//  ChiCha
//
//  Defines the categories for organizing memories with their icons and priority weights.
//

import Foundation

/// Categories for organizing memories with different priority levels
enum MemoryCategory: String, CaseIterable, Codable {
    case girlfriendStuff = "girlfriend_stuff"
    case workMeetings = "work_meetings"
    case promises = "promises"
    case importantDates = "important_dates"
    case randomMisc = "random_misc"

    // MARK: - Display Properties

    /// Human-readable display name for the category
    var displayName: String {
        switch self {
        case .girlfriendStuff:
            return "Girlfriend Stuff"
        case .workMeetings:
            return "Work/Meetings"
        case .promises:
            return "Promises"
        case .importantDates:
            return "Important Dates"
        case .randomMisc:
            return "Random/Misc"
        }
    }

    /// SF Symbol icon name for the category
    var iconName: String {
        switch self {
        case .girlfriendStuff:
            return "heart.fill"
        case .workMeetings:
            return "briefcase.fill"
        case .promises:
            return "hand.raised.fill"
        case .importantDates:
            return "gift.fill"
        case .randomMisc:
            return "note.text"
        }
    }

    // MARK: - Priority & Escalation

    /// Priority weight for sorting (higher = more important)
    var priorityWeight: Int {
        switch self {
        case .girlfriendStuff:
            return 100  // Highest priority
        case .workMeetings:
            return 80
        case .promises:
            return 70
        case .importantDates:
            return 70
        case .randomMisc:
            return 50   // Normal priority
        }
    }

    /// Whether this category escalates faster than normal
    /// Girlfriend stuff escalates one level faster
    var escalatesFaster: Bool {
        switch self {
        case .girlfriendStuff:
            return true
        default:
            return false
        }
    }

    /// Description of the category for help text
    var description: String {
        switch self {
        case .girlfriendStuff:
            return "Anything related to your relationship — dates, promises, preferences"
        case .workMeetings:
            return "Professional commitments, calls, deadlines"
        case .promises:
            return "Commitments made to anyone"
        case .importantDates:
            return "Birthdays, anniversaries, recurring events"
        case .randomMisc:
            return "Everything else"
        }
    }
}
