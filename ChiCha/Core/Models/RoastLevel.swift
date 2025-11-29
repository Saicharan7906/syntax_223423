//
//  RoastLevel.swift
//  ChiCha
//
//  Defines the escalating roast levels for reminders.
//  Levels go from gentle (1) to brutal (5) based on time remaining before deadline.
//

import Foundation

/// Escalating reminder intensity levels
enum RoastLevel: Int, CaseIterable, Codable, Comparable {
    case whisper = 1    // 2+ days before due
    case nudge = 2      // 1 day (24h) before due
    case push = 3       // 2-6 hours before due
    case roast = 4      // < 1 hour before due
    case brutal = 5     // Missed deadline

    // MARK: - Display Properties

    /// Human-readable name for the level
    var displayName: String {
        switch self {
        case .whisper:
            return "Whisper"
        case .nudge:
            return "Nudge"
        case .push:
            return "Push"
        case .roast:
            return "Roast"
        case .brutal:
            return "Brutal"
        }
    }

    /// Description of the voice tone at this level
    var toneName: String {
        switch self {
        case .whisper:
            return "Gentle, friendly"
        case .nudge:
            return "Slightly concerned"
        case .push:
            return "Urgent, firm"
        case .roast:
            return "Aggressive, sarcastic"
        case .brutal:
            return "Disappointed, savage"
        }
    }

    /// Audio folder name for this level
    var audioFolderName: String {
        switch self {
        case .whisper:
            return "gentle"
        case .nudge:
            return "nudge"
        case .push:
            return "aggressive"
        case .roast:
            return "roast"
        case .brutal:
            return "missed"
        }
    }

    /// File name patterns to match audio files for this level
    /// Used when files are in bundle root without folder structure
    var fileNamePatterns: [String] {
        switch self {
        case .whisper:
            return ["gentle"]
        case .nudge:
            return ["nudge"]
        case .push:
            return ["aggressive"]
        case .roast:
            return ["roast", "full roast"]
        case .brutal:
            return ["missed"]
        }
    }

    // MARK: - Notification Behavior

    /// Type of notification for this level
    var notificationType: NotificationType {
        switch self {
        case .whisper:
            return .silentBadge
        case .nudge:
            return .subtlePopup
        case .push:
            return .prominentPopup
        case .roast:
            return .fullscreenTakeover
        case .brutal:
            return .persistentBanner
        }
    }

    /// Whether audio plays by default at this level
    var playsAudioByDefault: Bool {
        switch self {
        case .whisper:
            return false  // Optional audio
        default:
            return true
        }
    }

    /// Volume multiplier for this level (0.0 to 1.0)
    var volumeMultiplier: Float {
        switch self {
        case .whisper:
            return 0.5
        case .nudge:
            return 0.7
        case .push:
            return 0.85
        case .roast:
            return 1.0
        case .brutal:
            return 1.0
        }
    }

    // MARK: - Time Thresholds

    /// Calculate roast level based on time remaining until due date
    /// - Parameters:
    ///   - timeRemaining: Time interval until due (negative if missed)
    ///   - escalatesFaster: Whether to escalate one level faster (for girlfriend stuff)
    /// - Returns: Appropriate roast level
    static func level(forTimeRemaining timeRemaining: TimeInterval, escalatesFaster: Bool = false) -> RoastLevel {
        let minutes = timeRemaining / 60

        // Adjust thresholds if category escalates faster (girlfriend stuff gets more urgent faster)
        let minuteAdjustment: Double = escalatesFaster ? 5 : 0

        if timeRemaining < 0 {
            // Missed deadline
            return .brutal
        } else if minutes <= (5 - minuteAdjustment) {
            // 5 minutes or less - HIGH URGENCY
            return .roast
        } else if minutes <= (15 - minuteAdjustment) {
            // 5-15 minutes - Getting urgent
            return .push
        } else if minutes <= (30 - minuteAdjustment) {
            // 15-30 minutes - Moderate urgency
            return .nudge
        } else {
            // More than 30 minutes - Low urgency
            return .whisper
        }
    }

    // MARK: - Comparable

    static func < (lhs: RoastLevel, rhs: RoastLevel) -> Bool {
        return lhs.rawValue < rhs.rawValue
    }
}

// MARK: - Notification Type

/// Types of notifications based on roast level
enum NotificationType: String, Codable {
    case silentBadge = "silent_badge"
    case subtlePopup = "subtle_popup"
    case prominentPopup = "prominent_popup"
    case fullscreenTakeover = "fullscreen_takeover"
    case persistentBanner = "persistent_banner"
}
