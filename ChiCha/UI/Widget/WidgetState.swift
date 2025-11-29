//
//  WidgetState.swift
//  ChiCha
//
//  Defines the visual states for the floating widget.
//

import SwiftUI

/// Visual states for the floating widget
enum WidgetState: String, CaseIterable {
    case idle = "idle"
    case watching = "watching"
    case pending = "pending"
    case urgent = "urgent"
    case missed = "missed"

    // MARK: - Display Properties

    /// SF Symbol icon for each state
    var iconName: String {
        switch self {
        case .idle:
            return "face.smiling"
        case .watching:
            return "eye"
        case .pending:
            return "clock.fill"
        case .urgent:
            return "exclamationmark.triangle.fill"
        case .missed:
            return "xmark.circle.fill"
        }
    }

    /// Primary color for the state - clean, solid colors
    var color: Color {
        switch self {
        case .idle:
            return Color(red: 0.2, green: 0.5, blue: 1.0)  // Nice blue
        case .watching:
            return Color(red: 0.6, green: 0.4, blue: 0.9)  // Purple
        case .pending:
            return Color(red: 1.0, green: 0.6, blue: 0.2)  // Orange
        case .urgent:
            return Color(red: 1.0, green: 0.3, blue: 0.3)  // Red
        case .missed:
            return Color(red: 0.4, green: 0.4, blue: 0.45) // Dark gray
        }
    }

    /// Whether this state should animate (pulse)
    var shouldPulse: Bool {
        switch self {
        case .pending, .urgent, .missed:
            return true
        default:
            return false
        }
    }

    /// Animation speed for pulsing states
    var pulseSpeed: Double {
        switch self {
        case .pending:
            return 1.5  // Subtle pulse
        case .urgent:
            return 0.5  // Aggressive pulse
        case .missed:
            return 2.0  // Slow, ominous pulse
        default:
            return 0
        }
    }

    /// Description for accessibility
    var accessibilityLabel: String {
        switch self {
        case .idle:
            return "ChiCha is idle, no pending reminders"
        case .watching:
            return "ChiCha is watching your screen"
        case .pending:
            return "You have pending reminders"
        case .urgent:
            return "Urgent! Reminder due soon"
        case .missed:
            return "You missed a reminder"
        }
    }
}
