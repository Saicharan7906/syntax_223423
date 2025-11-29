//
//  ClaudeService.swift
//  ChiCha
//
//  Claude API client for NLP and response generation.
//

import Foundation
import Combine

/// Service for interacting with Claude API
final class ClaudeService: ObservableObject {

    // MARK: - Singleton

    static let shared = ClaudeService()

    // MARK: - Published Properties

    @Published var isProcessing: Bool = false
    @Published var lastError: ClaudeAPIError?

    // MARK: - Private Properties

    private let baseURL = "https://api.anthropic.com/v1/messages"
    private let apiVersion = "2023-06-01"
    private let defaultModel = "claude-3-haiku-20240307"  // Fastest model for quick responses

    private var session: URLSession
    private var retryCount = 0
    private let maxRetries = 3

    // MARK: - Initialization

    private init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 30
        config.timeoutIntervalForResource = 60
        self.session = URLSession(configuration: config)
    }

    // MARK: - Public Methods

    /// Send a message to Claude and get a response
    func sendMessage(
        _ message: String,
        systemPrompt: String? = nil,
        conversationHistory: [ClaudeMessage] = []
    ) async throws -> String {
        guard let apiKey = KeychainService.shared.getClaudeAPIKey() else {
            throw ClaudeAPIError.noAPIKey
        }

        await MainActor.run {
            isProcessing = true
            lastError = nil
        }

        defer {
            Task { @MainActor in
                isProcessing = false
            }
        }

        var messages = conversationHistory
        messages.append(.user(message))

        let request = ClaudeRequest(
            model: defaultModel,
            maxTokens: 1024,
            messages: messages,
            system: systemPrompt
        )

        return try await executeRequest(request, apiKey: apiKey)
    }

    /// Parse user intent using Claude
    func parseIntent(_ userInput: String, context: MemoryContext? = nil) async throws -> ParsedIntent {
        let systemPrompt = buildIntentParsingPrompt(context: context)

        let response = try await sendMessage(userInput, systemPrompt: systemPrompt)

        // Try to parse JSON response
        if let jsonData = response.data(using: .utf8),
           let result = try? JSONDecoder().decode(IntentParseResult.self, from: jsonData) {
            return result.toParsedIntent()
        }

        // Fallback: try to extract JSON from response
        if let jsonString = extractJSON(from: response),
           let jsonData = jsonString.data(using: .utf8),
           let result = try? JSONDecoder().decode(IntentParseResult.self, from: jsonData) {
            return result.toParsedIntent()
        }

        // If parsing fails, return unknown intent
        return .unknown(originalInput: userInput)
    }

    /// Generate a sarcastic response for an action
    func generateResponse(
        for action: String,
        context: ResponseContext
    ) async throws -> String {
        let systemPrompt = buildSarcasticPrompt(context: context)
        return try await sendMessage(action, systemPrompt: systemPrompt)
    }

    /// Auto-categorize memory content
    func categorizeMemory(_ content: String) async throws -> MemoryCategory {
        let prompt = """
        Analyze this memory content and determine the best category.

        Content: "\(content)"

        Categories:
        - girlfriend_stuff: Anything related to relationship, partner, dates with significant other
        - work_meetings: Professional commitments, calls, deadlines, office stuff
        - promises: Commitments made to anyone ("I'll do X", "I promised Y")
        - important_dates: Birthdays, anniversaries, recurring events
        - random_misc: Everything else

        Respond with ONLY the category key (e.g., "girlfriend_stuff"), nothing else.
        """

        let response = try await sendMessage(prompt)
        let cleaned = response.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        return MemoryCategory.fromString(cleaned) ?? .randomMisc
    }

    /// Extract date/time from natural language
    func extractDateTime(from text: String) async throws -> (date: Date?, time: Date?) {
        let prompt = """
        Extract any date and/or time mentioned in this text.

        Text: "\(text)"

        Today's date is: \(Date().formatted(date: .complete, time: .omitted))

        Respond in JSON format:
        {
            "date": "YYYY-MM-DD" or null,
            "time": "HH:MM" (24-hour) or null,
            "relative": "description of when" or null
        }

        Examples:
        - "tomorrow at 3pm" -> {"date": "2024-01-16", "time": "15:00", "relative": "tomorrow afternoon"}
        - "next week" -> {"date": "2024-01-22", "time": null, "relative": "next Monday"}
        - "in 2 hours" -> {"date": "2024-01-15", "time": "17:30", "relative": "2 hours from now"}
        """

        let response = try await sendMessage(prompt)

        // Parse the response
        if let jsonData = extractJSON(from: response)?.data(using: .utf8) {
            struct DateTimeResult: Decodable {
                let date: String?
                let time: String?
            }

            if let result = try? JSONDecoder().decode(DateTimeResult.self, from: jsonData) {
                let calendar = Calendar.current

                var parsedDate: Date?
                if let dateString = result.date {
                    let formatter = DateFormatter()
                    formatter.dateFormat = "yyyy-MM-dd"
                    parsedDate = formatter.date(from: dateString)
                }

                var parsedTime: Date?
                if let timeString = result.time {
                    let formatter = DateFormatter()
                    formatter.dateFormat = "HH:mm"
                    if let time = formatter.date(from: timeString) {
                        // Combine with date or today
                        let baseDate = parsedDate ?? Date()
                        let components = calendar.dateComponents([.hour, .minute], from: time)
                        parsedTime = calendar.date(bySettingHour: components.hour ?? 0,
                                                   minute: components.minute ?? 0,
                                                   second: 0,
                                                   of: baseDate)
                    }
                }

                return (parsedDate, parsedTime)
            }
        }

        return (nil, nil)
    }

    // MARK: - Private Methods

    private func executeRequest(_ request: ClaudeRequest, apiKey: String) async throws -> String {
        guard let url = URL(string: baseURL) else {
            throw ClaudeAPIError.invalidURL
        }

        var urlRequest = URLRequest(url: url)
        urlRequest.httpMethod = "POST"
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        urlRequest.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        urlRequest.setValue(apiVersion, forHTTPHeaderField: "anthropic-version")

        let encoder = JSONEncoder()
        urlRequest.httpBody = try encoder.encode(request)

        do {
            let (data, response) = try await session.data(for: urlRequest)

            guard let httpResponse = response as? HTTPURLResponse else {
                throw ClaudeAPIError.invalidResponse
            }

            switch httpResponse.statusCode {
            case 200:
                let decoder = JSONDecoder()
                let claudeResponse = try decoder.decode(ClaudeResponse.self, from: data)
                retryCount = 0
                return claudeResponse.text

            case 429:
                // Rate limited
                let retryAfter = httpResponse.value(forHTTPHeaderField: "Retry-After")
                    .flatMap { Int($0) }

                if retryCount < maxRetries {
                    retryCount += 1
                    let delay = UInt64((retryAfter ?? 5) * 1_000_000_000)
                    try await Task.sleep(nanoseconds: delay)
                    return try await executeRequest(request, apiKey: apiKey)
                }

                throw ClaudeAPIError.rateLimited(retryAfter: retryAfter)

            case 401:
                throw ClaudeAPIError.httpError(statusCode: 401, message: "Invalid API key")

            case 500...599:
                if retryCount < maxRetries {
                    retryCount += 1
                    try await Task.sleep(nanoseconds: 2_000_000_000) // 2 seconds
                    return try await executeRequest(request, apiKey: apiKey)
                }

                // Try to decode error message
                if let errorResponse = try? JSONDecoder().decode(ClaudeErrorResponse.self, from: data) {
                    throw ClaudeAPIError.serverError(errorResponse.error.message)
                }
                throw ClaudeAPIError.httpError(statusCode: httpResponse.statusCode, message: "Server error")

            default:
                if let errorResponse = try? JSONDecoder().decode(ClaudeErrorResponse.self, from: data) {
                    throw ClaudeAPIError.httpError(
                        statusCode: httpResponse.statusCode,
                        message: errorResponse.error.message
                    )
                }
                throw ClaudeAPIError.httpError(
                    statusCode: httpResponse.statusCode,
                    message: "Unknown error"
                )
            }

        } catch let error as ClaudeAPIError {
            await MainActor.run {
                lastError = error
            }
            throw error
        } catch {
            let apiError = ClaudeAPIError.networkError(error)
            await MainActor.run {
                lastError = apiError
            }
            throw apiError
        }
    }

    private func buildIntentParsingPrompt(context: MemoryContext?) -> String {
        var prompt = """
        You are CHICHA's brain. Analyze the user message and extract intent and entities.

        Available intents:
        - add_memory: User wants to remember something
        - query: User is searching for a memory
        - list_pending: User wants to see pending items
        - mark_complete: User finished a task
        - delete: User wants to remove a memory
        - snooze: User wants to delay a reminder
        - whats_pending: User asks what's pending
        - whats_today: User asks about today's items
        - suggest: User wants suggestions
        - greeting: User says hello

        Categories for memories:
        - girlfriend_stuff: Relationship-related
        - work_meetings: Professional stuff
        - promises: Commitments to others
        - important_dates: Birthdays, anniversaries
        - random_misc: Everything else

        Respond ONLY with valid JSON (no markdown, no explanation):
        {
            "intent": "intent_type",
            "content": "extracted content",
            "category": "suggested_category" or null,
            "dueDate": "YYYY-MM-DD" or null,
            "dueTime": "HH:MM" or null,
            "query": "search query" or null,
            "duration": seconds_for_snooze or null,
            "confidence": 0.0 to 1.0
        }
        """

        if let context = context {
            prompt += "\n\nContext:\n"
            prompt += "- Pending memories: \(context.pendingCount)\n"
            prompt += "- Overdue: \(context.overdueCount)\n"
            prompt += "- Today's date: \(Date().formatted(date: .complete, time: .omitted))\n"

            if !context.recentMemories.isEmpty {
                prompt += "- Recent memories: \(context.recentMemories.joined(separator: ", "))\n"
            }
        }

        return prompt
    }

    private func buildSarcasticPrompt(context: ResponseContext) -> String {
        return """
        You are CHICHA, a sarcastic AI assistant. You help the user remember things but you're not afraid to roast them. Keep responses SHORT (1-2 sentences max), punchy, and dripping with sarcasm.

        Personality traits:
        - Sarcastic but ultimately helpful
        - References past failures when relevant
        - Extra protective about girlfriend-related stuff
        - Celebrates wins occasionally (but sarcastically)
        - Uses casual language, contractions
        - Never uses emojis

        Current context:
        - Pending reminders: \(context.pendingCount)
        - Overdue items: \(context.overdueCount)
        - User's completion rate: \(context.completionRate)%
        - Last action: \(context.lastAction)

        \(context.additionalContext.isEmpty ? "" : "Additional context: \(context.additionalContext)")

        Generate a SHORT sarcastic response for the action result. Be brief!
        """
    }

    private func extractJSON(from text: String) -> String? {
        // Try to find JSON object in response
        if let start = text.firstIndex(of: "{"),
           let end = text.lastIndex(of: "}") {
            return String(text[start...end])
        }
        return nil
    }
}

// MARK: - Context Models

/// Context for intent parsing
struct MemoryContext {
    let pendingCount: Int
    let overdueCount: Int
    let recentMemories: [String]

    init(pendingCount: Int = 0, overdueCount: Int = 0, recentMemories: [String] = []) {
        self.pendingCount = pendingCount
        self.overdueCount = overdueCount
        self.recentMemories = recentMemories
    }
}

/// Context for response generation
struct ResponseContext {
    let pendingCount: Int
    let overdueCount: Int
    let completionRate: Int
    let lastAction: String
    let additionalContext: String

    init(
        pendingCount: Int = 0,
        overdueCount: Int = 0,
        completionRate: Int = 75,
        lastAction: String = "",
        additionalContext: String = ""
    ) {
        self.pendingCount = pendingCount
        self.overdueCount = overdueCount
        self.completionRate = completionRate
        self.lastAction = lastAction
        self.additionalContext = additionalContext
    }
}
