//
//  ClaudeModels.swift
//  ChiCha
//
//  Request and response models for Claude API.
//

import Foundation

// MARK: - Request Models

/// Claude API request body
struct ClaudeRequest: Encodable {
    let model: String
    let max_tokens: Int
    let messages: [ClaudeMessage]
    let system: String?

    init(
        model: String = "claude-3-haiku-20240307",
        maxTokens: Int = 1024,
        messages: [ClaudeMessage],
        system: String? = nil
    ) {
        self.model = model
        self.max_tokens = maxTokens
        self.messages = messages
        self.system = system
    }
}

/// Message in Claude conversation
struct ClaudeMessage: Codable {
    let role: String
    let content: String

    static func user(_ content: String) -> ClaudeMessage {
        ClaudeMessage(role: "user", content: content)
    }

    static func assistant(_ content: String) -> ClaudeMessage {
        ClaudeMessage(role: "assistant", content: content)
    }
}

// MARK: - Response Models

/// Claude API response
struct ClaudeResponse: Decodable {
    let id: String
    let type: String
    let role: String
    let content: [ContentBlock]
    let model: String
    let stop_reason: String?
    let stop_sequence: String?
    let usage: Usage

    /// Get the text content from the response
    var text: String {
        content.compactMap { block in
            if case .text(let text) = block {
                return text
            }
            return nil
        }.joined()
    }
}

/// Content block in Claude response
enum ContentBlock: Decodable {
    case text(String)
    case unknown

    enum CodingKeys: String, CodingKey {
        case type
        case text
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let type = try container.decode(String.self, forKey: .type)

        switch type {
        case "text":
            let text = try container.decode(String.self, forKey: .text)
            self = .text(text)
        default:
            self = .unknown
        }
    }
}

/// Token usage information
struct Usage: Decodable {
    let input_tokens: Int
    let output_tokens: Int
}

// MARK: - Error Models

/// Claude API error response
struct ClaudeErrorResponse: Decodable {
    let type: String
    let error: ClaudeError
}

struct ClaudeError: Decodable {
    let type: String
    let message: String
}

/// Errors that can occur when calling Claude API
enum ClaudeAPIError: Error, LocalizedError {
    case noAPIKey
    case invalidURL
    case networkError(Error)
    case invalidResponse
    case httpError(statusCode: Int, message: String)
    case decodingError(Error)
    case rateLimited(retryAfter: Int?)
    case serverError(String)
    case unknown(String)

    var errorDescription: String? {
        switch self {
        case .noAPIKey:
            return "No API key configured. Please add your Claude API key in Settings."
        case .invalidURL:
            return "Invalid API URL."
        case .networkError(let error):
            return "Network error: \(error.localizedDescription)"
        case .invalidResponse:
            return "Invalid response from Claude API."
        case .httpError(let code, let message):
            return "HTTP \(code): \(message)"
        case .decodingError(let error):
            return "Failed to parse response: \(error.localizedDescription)"
        case .rateLimited(let retryAfter):
            if let seconds = retryAfter {
                return "Rate limited. Retry after \(seconds) seconds."
            }
            return "Rate limited. Please try again later."
        case .serverError(let message):
            return "Server error: \(message)"
        case .unknown(let message):
            return "Unknown error: \(message)"
        }
    }
}

// MARK: - Intent Models

/// Time filter for listing memories
enum TimeFilter: String, CaseIterable {
    case today
    case tomorrow
    case thisWeek
    case thisMonth
    case overdue
    case all

    var displayName: String {
        switch self {
        case .today: return "Today"
        case .tomorrow: return "Tomorrow"
        case .thisWeek: return "This Week"
        case .thisMonth: return "This Month"
        case .overdue: return "Overdue"
        case .all: return "All"
        }
    }
}

/// Parsed intent from user input
enum ParsedIntent {
    case addMemory(content: String, category: MemoryCategory?, dueDate: Date?, dueTime: Date?)
    case queryMemory(query: String)
    case listPending(filter: TimeFilter?)
    case markComplete(query: String)
    case deleteMemory(query: String)
    case snooze(query: String, duration: TimeInterval)
    case whatsPending
    case whatsToday
    case suggest
    case greeting
    case unknown(originalInput: String)

    /// Human-readable description of the intent
    var description: String {
        switch self {
        case .addMemory(let content, let category, let dueDate, _):
            var desc = "Add memory: \"\(content)\""
            if let cat = category {
                desc += " [Category: \(cat.displayName)]"
            }
            if let due = dueDate {
                desc += " [Due: \(due.formatted())]"
            }
            return desc
        case .queryMemory(let query):
            return "Search: \"\(query)\""
        case .listPending(let filter):
            return "List pending: \(filter?.displayName ?? "all")"
        case .markComplete(let query):
            return "Mark complete: \"\(query)\""
        case .deleteMemory(let query):
            return "Delete: \"\(query)\""
        case .snooze(let query, let duration):
            return "Snooze \"\(query)\" for \(Int(duration / 3600))h"
        case .whatsPending:
            return "What's pending?"
        case .whatsToday:
            return "What's today?"
        case .suggest:
            return "Get suggestions"
        case .greeting:
            return "Greeting"
        case .unknown(let input):
            return "Unknown: \"\(input)\""
        }
    }
}

/// Response from Claude for intent parsing
struct IntentParseResult: Decodable {
    let intent: String
    let content: String?
    let category: String?
    let dueDate: String?
    let dueTime: String?
    let query: String?
    let duration: Int?
    let confidence: Double

    /// Convert to ParsedIntent enum
    func toParsedIntent() -> ParsedIntent {
        switch intent.lowercased() {
        case "add_memory", "remember", "add":
            return .addMemory(
                content: content ?? "",
                category: category.flatMap { MemoryCategory.fromString($0) },
                dueDate: parseDateString(dueDate),
                dueTime: parseDateString(dueTime)
            )
        case "query", "search", "find":
            return .queryMemory(query: query ?? content ?? "")
        case "list_pending", "pending":
            return .listPending(filter: parseTimeFilter(query))
        case "mark_complete", "complete", "done":
            return .markComplete(query: query ?? content ?? "")
        case "delete", "remove", "forget":
            return .deleteMemory(query: query ?? content ?? "")
        case "snooze":
            return .snooze(
                query: query ?? content ?? "",
                duration: TimeInterval(duration ?? 3600)
            )
        case "whats_pending":
            return .whatsPending
        case "whats_today":
            return .whatsToday
        case "suggest":
            return .suggest
        case "greeting", "hello", "hi":
            return .greeting
        default:
            return .unknown(originalInput: content ?? "")
        }
    }

    private func parseDateString(_ dateString: String?) -> Date? {
        guard let dateString = dateString else { return nil }

        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = formatter.date(from: dateString) {
            return date
        }

        // Try simpler format
        formatter.formatOptions = [.withInternetDateTime]
        if let date = formatter.date(from: dateString) {
            return date
        }

        // Try relative dates
        let lowercased = dateString.lowercased()
        let calendar = Calendar.current
        let now = Date()

        if lowercased == "today" {
            return calendar.startOfDay(for: now)
        } else if lowercased == "tomorrow" {
            return calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now))
        } else if lowercased.contains("next week") {
            return calendar.date(byAdding: .weekOfYear, value: 1, to: now)
        }

        return nil
    }

    private func parseTimeFilter(_ filterString: String?) -> TimeFilter? {
        guard let filterString = filterString?.lowercased() else { return nil }

        for filter in TimeFilter.allCases {
            if filterString.contains(filter.rawValue.lowercased()) ||
               filterString.contains(filter.displayName.lowercased()) {
                return filter
            }
        }

        return nil
    }
}

// MARK: - Category Extension

extension MemoryCategory {
    /// Create category from string (for parsing)
    static func fromString(_ string: String) -> MemoryCategory? {
        let lowercased = string.lowercased()

        for category in MemoryCategory.allCases {
            if lowercased.contains(category.rawValue.lowercased()) ||
               lowercased.contains(category.displayName.lowercased()) {
                return category
            }
        }

        // Check for common aliases
        if lowercased.contains("girlfriend") || lowercased.contains("relationship") ||
           lowercased.contains("partner") || lowercased.contains("wife") ||
           lowercased.contains("husband") || lowercased.contains("babe") {
            return .girlfriendStuff
        }

        if lowercased.contains("work") || lowercased.contains("meeting") ||
           lowercased.contains("office") || lowercased.contains("job") ||
           lowercased.contains("call") || lowercased.contains("presentation") {
            return .workMeetings
        }

        if lowercased.contains("promise") || lowercased.contains("commit") ||
           lowercased.contains("swear") || lowercased.contains("agreed") {
            return .promises
        }

        if lowercased.contains("birthday") || lowercased.contains("anniversary") ||
           lowercased.contains("holiday") || lowercased.contains("event") {
            return .importantDates
        }

        return nil
    }
}
