//
//  MemorySource.swift
//  ChiCha
//
//  Identifies how a memory was created/captured.
//

import Foundation

/// Source of how a memory was created
enum MemorySource: String, CaseIterable, Codable {
    case manual = "manual"              // User typed it manually
    case screenCapture = "screen_capture"   // Detected from screen watching
    case chat = "chat"                  // Created via chat interface

    // MARK: - Display Properties

    /// Human-readable display name
    var displayName: String {
        switch self {
        case .manual:
            return "Manual Entry"
        case .screenCapture:
            return "Screen Capture"
        case .chat:
            return "Chat"
        }
    }

    /// SF Symbol icon for the source
    var iconName: String {
        switch self {
        case .manual:
            return "pencil"
        case .screenCapture:
            return "eye"
        case .chat:
            return "message.fill"
        }
    }

    /// Description of how this source works
    var description: String {
        switch self {
        case .manual:
            return "Manually entered by you"
        case .screenCapture:
            return "Detected from your screen"
        case .chat:
            return "Created through chat conversation"
        }
    }
}
