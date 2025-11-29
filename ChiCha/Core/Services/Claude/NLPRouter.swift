//
//  NLPRouter.swift
//  ChiCha
//
//  Routes user input through NLP processing and handles responses.
//

import Foundation
import Combine

/// Routes user input to appropriate handlers via Claude NLP
final class NLPRouter: ObservableObject {

    // MARK: - Singleton

    static let shared = NLPRouter()

    // MARK: - Dependencies

    private let claudeService = ClaudeService.shared
    private let memoryService = MemoryService.shared

    // MARK: - Published Properties

    @Published var isProcessing: Bool = false

    // MARK: - Conversation History

    /// Stores conversation history for context continuity
    private var conversationHistory: [ClaudeMessage] = []

    /// Maximum messages to keep in history (to avoid token limits)
    private let maxHistoryMessages = 20

    // MARK: - Initialization

    private init() {}

    // MARK: - Conversation Management

    /// Clear conversation history (call when starting fresh)
    func clearHistory() {
        conversationHistory.removeAll()
    }

    /// Add a user message to history
    private func addUserMessage(_ content: String) {
        conversationHistory.append(.user(content))
        trimHistoryIfNeeded()
    }

    /// Add an assistant message to history
    private func addAssistantMessage(_ content: String) {
        conversationHistory.append(.assistant(content))
        trimHistoryIfNeeded()
    }

    /// Trim history to stay within limits
    private func trimHistoryIfNeeded() {
        while conversationHistory.count > maxHistoryMessages {
            conversationHistory.removeFirst()
        }
    }

    // MARK: - Public Methods

    /// Process user input and return a response with full conversation context
    func processInput(_ input: String) async -> ChatResponse {
        await MainActor.run {
            isProcessing = true
        }

        defer {
            Task { @MainActor in
                isProcessing = false
            }
        }

        // Check if Claude API key is configured
        guard KeychainService.shared.hasClaudeAPIKey else {
            return ChatResponse(
                message: "I'd love to help, but you haven't given me a brain yet. Add your Claude API key in Settings to unlock my full potential.",
                action: .none,
                suggestedActions: [.openSettings]
            )
        }

        // Add user message to history
        addUserMessage(input)

        do {
            // Build comprehensive system prompt with Core Data context
            let systemPrompt = buildConversationalSystemPrompt()

            // Send message with full conversation history
            let response = try await claudeService.sendMessage(
                input,
                systemPrompt: systemPrompt,
                conversationHistory: Array(conversationHistory.dropLast()) // Exclude current message (already added)
            )

            // Add assistant response to history
            addAssistantMessage(response)

            // Try to detect if there's an action in the response (must run on main thread)
            let action = await MainActor.run {
                detectActionFromResponse(response, input: input)
            }

            return ChatResponse(
                message: response,
                action: action,
                suggestedActions: getSuggestedActions(for: action)
            )

        } catch let error as ClaudeAPIError {
            // Remove the user message if there was an error
            if !conversationHistory.isEmpty {
                conversationHistory.removeLast()
            }
            return handleError(error)
        } catch {
            if !conversationHistory.isEmpty {
                conversationHistory.removeLast()
            }
            return ChatResponse(
                message: "Something went wrong and I have no idea what. Classic.",
                action: .error(error.localizedDescription)
            )
        }
    }

    /// Build a comprehensive system prompt with all Core Data context
    private func buildConversationalSystemPrompt() -> String {
        var prompt = """
        You are CHICHA, a sarcastic but helpful AI assistant. You help the user remember things but you're not afraid to roast them when appropriate. Keep responses conversational, SHORT (2-3 sentences max), punchy, and dripping with personality.

        PERSONALITY:
        - Sarcastic but ultimately helpful
        - References past failures when relevant
        - Extra protective about girlfriend-related stuff
        - Celebrates wins occasionally (but sarcastically)
        - Uses casual language, contractions
        - Never uses emojis

        CAPABILITIES:
        - Remember things for the user (memories, tasks, reminders)
        - Search through saved memories
        - Mark tasks as complete
        - Snooze reminders
        - Delete memories
        - List pending items

        CURRENT DATE: \(Date().formatted(date: .complete, time: .shortened))

        """

        // Add all memories context
        let allMemories = memoryService.fetchAllMemories()
        let activeMemories = memoryService.fetchActiveMemories()
        let overdueMemories = memoryService.fetchOverdueMemories()
        let todayMemories = memoryService.fetchMemoriesDueToday()

        prompt += """

        USER'S MEMORY DATA:
        - Total memories: \(allMemories.count)
        - Active/pending: \(activeMemories.count)
        - Overdue: \(overdueMemories.count)
        - Due today: \(todayMemories.count)

        """

        // List overdue items first (most important)
        if !overdueMemories.isEmpty {
            prompt += "\nOVERDUE (URGENT):\n"
            for memory in overdueMemories.prefix(10) {
                let category = memory.category.displayName
                let dueDate = memory.effectiveDueDate?.formatted(date: .abbreviated, time: .shortened) ?? "no date"
                prompt += "- [\(category)] \(memory.content ?? "") (was due: \(dueDate))\n"
            }
        }

        // List today's items
        if !todayMemories.isEmpty {
            prompt += "\nDUE TODAY:\n"
            for memory in todayMemories.prefix(10) {
                let category = memory.category.displayName
                let time = memory.dueTime?.formatted(date: .omitted, time: .shortened) ?? "no time set"
                prompt += "- [\(category)] \(memory.content ?? "") (at: \(time))\n"
            }
        }

        // List other active memories
        let otherActive = activeMemories.filter { memory in
            !overdueMemories.contains(where: { $0.id == memory.id }) &&
            !todayMemories.contains(where: { $0.id == memory.id })
        }

        if !otherActive.isEmpty {
            prompt += "\nOTHER PENDING:\n"
            for memory in otherActive.prefix(15) {
                let category = memory.category.displayName
                let dueDate = memory.effectiveDueDate?.formatted(date: .abbreviated, time: .omitted) ?? "no date"
                prompt += "- [\(category)] \(memory.content ?? "") (due: \(dueDate))\n"
            }
        }

        prompt += """

        IMPORTANT RULES:
        1. When user wants to add a memory, acknowledge it and I'll handle the saving
        2. When user asks about their memories/tasks, reference the data above
        3. Be helpful but keep responses brief and sarcastic
        4. If user asks "what's pending" or similar, summarize from the data above
        5. If asked about specific memories, search through the data provided
        6. For girlfriend-related stuff, be extra careful and remind them to prioritize it
        """

        return prompt
    }

    /// Detect if the response indicates an action should be taken
    /// Note: This runs on the calling thread (which should be main thread from sendMessage)
    @MainActor
    private func detectActionFromResponse(_ response: String, input: String) -> ChatAction {
        let lowercasedInput = input.lowercased()

        // Check for memory creation intent
        if lowercasedInput.contains("remember") || lowercasedInput.contains("remind") ||
           lowercasedInput.contains("don't forget") || lowercasedInput.contains("save") {
            // Extract and format memory content
            if let parsed = parseAndFormatMemory(from: input) {
                let memory = memoryService.createMemory(
                    content: parsed.content,
                    category: parsed.category,
                    source: .chat,
                    dueDate: parsed.dueDate,
                    dueTime: parsed.dueTime
                )
                return .memoryCreated(memory)
            }
        }

        // Check for completion intent
        if lowercasedInput.contains("done") || lowercasedInput.contains("completed") ||
           lowercasedInput.contains("finished") || lowercasedInput.contains("mark") {
            if let query = extractCompletionQuery(from: input),
               let memory = memoryService.searchMemories(query: query).first {
                memoryService.markAsCompleted(memory)
                return .memoryCompleted(memory)
            }
        }

        // Check for listing intent
        if lowercasedInput.contains("pending") || lowercasedInput.contains("what's up") ||
           lowercasedInput.contains("list") || lowercasedInput.contains("show") {
            let memories = memoryService.fetchActiveMemories()
            return .list(memories)
        }

        return .none
    }

    // MARK: - Memory Parsing & Formatting

    /// Parsed memory structure
    private struct ParsedMemory {
        let content: String
        let category: MemoryCategory
        let dueDate: Date?
        let dueTime: Date?
    }

    /// Parse and format a memory from user input
    private func parseAndFormatMemory(from input: String) -> ParsedMemory? {
        // Extract raw content first
        guard let rawContent = extractMemoryContent(from: input) else { return nil }

        let dateTimeHelper = DateTimeHelper.shared

        // Parse date and time from the content
        let (parsedDate, parsedTime) = dateTimeHelper.parseDateTime(from: rawContent)

        // Format the content (remove date/time phrases for cleaner storage)
        let formattedContent = formatMemoryContent(rawContent)

        // Detect category
        let category = detectCategory(from: input)

        // Combine date and time if both present
        var finalDate = parsedDate
        if let date = parsedDate, let time = parsedTime {
            finalDate = dateTimeHelper.combineDateAndTime(date: date, time: time)
        }

        return ParsedMemory(
            content: formattedContent,
            category: category,
            dueDate: finalDate,
            dueTime: parsedTime
        )
    }

    /// Format memory content by cleaning up and making it readable
    private func formatMemoryContent(_ content: String) -> String {
        var formatted = content

        // Remove common date/time phrases that we've already parsed
        let dateTimePhrases = [
            "at \\d{1,2}(:\\d{2})?\\s*(am|pm)?",
            "by \\d{1,2}(:\\d{2})?\\s*(am|pm)?",
            "tomorrow",
            "today",
            "tonight",
            "next (monday|tuesday|wednesday|thursday|friday|saturday|sunday|week|month)",
            "this (monday|tuesday|wednesday|thursday|friday|saturday|sunday|weekend)",
            "in \\d+ (hour|hr|minute|min|day|week)s?",
            "(january|february|march|april|may|june|july|august|september|october|november|december) \\d{1,2}(st|nd|rd|th)?",
            "\\d{1,2}(st|nd|rd|th)? (of )?(january|february|march|april|may|june|july|august|september|october|november|december)",
            "\\d{1,2}/\\d{1,2}(/\\d{2,4})?"
        ]

        for pattern in dateTimePhrases {
            if let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) {
                let range = NSRange(formatted.startIndex..., in: formatted)
                formatted = regex.stringByReplacingMatches(in: formatted, options: [], range: range, withTemplate: "")
            }
        }

        // Clean up extra spaces and punctuation
        formatted = formatted
            .replacingOccurrences(of: "  ", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        // Remove trailing "at", "by", "on" if present
        let trailingWords = ["at", "by", "on", "for"]
        for word in trailingWords {
            if formatted.lowercased().hasSuffix(" \(word)") {
                formatted = String(formatted.dropLast(word.count + 1))
            }
        }

        // Capitalize first letter
        if !formatted.isEmpty {
            formatted = formatted.prefix(1).uppercased() + formatted.dropFirst()
        }

        return formatted.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Extract memory content from user input
    private func extractMemoryContent(from input: String) -> String? {
        var content = input
        let triggers = ["remember to", "remember that", "remind me to", "remind me about",
                        "remind me", "don't forget to", "don't forget", "save that",
                        "remind me that", "remember"]
        for trigger in triggers {
            if let range = content.lowercased().range(of: trigger) {
                content = String(content[range.upperBound...]).trimmingCharacters(in: .whitespaces)
                break
            }
        }

        if content.isEmpty || content.lowercased() == input.lowercased() {
            return nil
        }
        return content
    }

    /// Extract completion query
    private func extractCompletionQuery(from input: String) -> String? {
        var content = input
        let triggers = ["mark", "done with", "completed", "finished", "i did"]
        for trigger in triggers {
            if let range = content.lowercased().range(of: trigger) {
                content = String(content[range.upperBound...]).trimmingCharacters(in: .whitespaces)
                break
            }
        }
        return content.isEmpty ? nil : content
    }

    /// Detect category from input
    private func detectCategory(from input: String) -> MemoryCategory {
        let lowercased = input.lowercased()
        if lowercased.contains("girlfriend") || lowercased.contains("babe") ||
           lowercased.contains("partner") || lowercased.contains("date night") {
            return .girlfriendStuff
        }
        if lowercased.contains("work") || lowercased.contains("meeting") ||
           lowercased.contains("call") || lowercased.contains("deadline") {
            return .workMeetings
        }
        if lowercased.contains("promise") || lowercased.contains("said i would") {
            return .promises
        }
        if lowercased.contains("birthday") || lowercased.contains("anniversary") {
            return .importantDates
        }
        return .randomMisc
    }

    /// Get suggested actions based on the action taken
    private func getSuggestedActions(for action: ChatAction) -> [SuggestedAction] {
        switch action {
        case .memoryCreated:
            return [.addDueDate, .addAnother]
        case .memoryCompleted:
            return [.viewPending]
        case .list:
            return [.addMemory, .markComplete]
        default:
            return []
        }
    }

    /// Process input with quick local parsing (for common patterns)
    func processInputQuick(_ input: String) -> ChatResponse? {
        let lowercased = input.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)

        // Quick pattern matching for common queries
        if lowercased.contains("pending") || lowercased.contains("coming up") || lowercased == "what's up" {
            return handleWhatsPending()
        }

        if lowercased.contains("today") && (lowercased.contains("what") || lowercased.contains("any")) {
            return handleWhatsToday()
        }

        if lowercased.hasPrefix("hi") || lowercased.hasPrefix("hello") || lowercased == "hey" {
            return handleGreeting()
        }

        // For other inputs, return nil to fall through to Claude
        return nil
    }

    // MARK: - Intent Handlers

    private func handleIntent(_ intent: ParsedIntent, originalInput: String) async -> ChatResponse {
        switch intent {
        case .addMemory(let content, let category, let dueDate, let dueTime):
            return await handleAddMemory(
                content: content,
                category: category,
                dueDate: dueDate,
                dueTime: dueTime
            )

        case .queryMemory(let query):
            return handleQueryMemory(query: query)

        case .listPending(let filter):
            return handleListPending(filter: filter)

        case .markComplete(let query):
            return handleMarkComplete(query: query)

        case .deleteMemory(let query):
            return handleDeleteMemory(query: query)

        case .snooze(let query, let duration):
            return handleSnooze(query: query, duration: duration)

        case .whatsPending:
            return handleWhatsPending()

        case .whatsToday:
            return handleWhatsToday()

        case .suggest:
            return await handleSuggest()

        case .greeting:
            return handleGreeting()

        case .unknown:
            return await handleUnknown(originalInput: originalInput)
        }
    }

    // MARK: - Individual Handlers

    private func handleAddMemory(
        content: String,
        category: MemoryCategory?,
        dueDate: Date?,
        dueTime: Date?
    ) async -> ChatResponse {
        guard !content.isEmpty else {
            return ChatResponse(
                message: "Remember what exactly? You gotta give me something to work with here.",
                action: .none
            )
        }

        // Auto-categorize if not provided
        var finalCategory = category
        if finalCategory == nil {
            do {
                finalCategory = try await claudeService.categorizeMemory(content)
            } catch {
                finalCategory = .randomMisc
            }
        }

        // Create the memory
        let memory = memoryService.createMemory(
            content: content,
            category: finalCategory ?? .randomMisc,
            source: .chat,
            dueDate: dueDate,
            dueTime: dueTime
        )

        // Build response
        var response = "Got it! Saved: \"\(content)\""

        if let cat = finalCategory {
            response += "\n[Category: \(cat.displayName)]"
        }

        if let due = dueDate {
            response += "\n[Due: \(due.formatted(date: .abbreviated, time: dueTime != nil ? .shortened : .omitted))]"
        } else {
            response += "\nNo due date set. Want to add one?"
        }

        // Add sarcastic flair based on category
        if finalCategory == .girlfriendStuff {
            response += "\n\nSmart move saving this one. Don't mess it up."
        } else if memoryService.pendingCount > 5 {
            response += "\n\nThat's \(memoryService.pendingCount) things you're trying to remember now. Good luck with that."
        }

        return ChatResponse(
            message: response,
            action: .memoryCreated(memory),
            suggestedActions: [.addDueDate, .addAnother]
        )
    }

    private func handleQueryMemory(query: String) -> ChatResponse {
        let results = memoryService.searchMemories(query: query)

        if results.isEmpty {
            return ChatResponse(
                message: "I searched everywhere (well, in your memories at least) and found nothing matching \"\(query)\". Either you never told me about it, or you're looking for something that doesn't exist. Both are very on-brand for you.",
                action: .searchResults([])
            )
        }

        var response = "Found \(results.count) thing\(results.count == 1 ? "" : "s"):\n"

        for (index, memory) in results.prefix(5).enumerated() {
            let status = memory.isOverdue ? " (OVERDUE!)" : ""
            let dueInfo = memory.effectiveDueDate.map { " - due \($0.formatted(date: .abbreviated, time: .shortened))" } ?? ""
            response += "\n\(index + 1). \(memory.content ?? "")\(dueInfo)\(status)"
        }

        if results.count > 5 {
            response += "\n\n...and \(results.count - 5) more. You really like making promises, huh?"
        }

        return ChatResponse(
            message: response,
            action: .searchResults(results)
        )
    }

    private func handleListPending(filter: TimeFilter?) -> ChatResponse {
        let memories: [MemoryEntity]

        switch filter {
        case .today:
            memories = memoryService.fetchMemoriesDueToday()
        case .overdue:
            memories = memoryService.fetchOverdueMemories()
        case .thisWeek:
            memories = memoryService.fetchMemoriesDue(within: 168) // 7 days in hours
        default:
            memories = memoryService.fetchActiveMemories()
        }

        if memories.isEmpty {
            let filterName = filter?.displayName ?? "pending"
            return ChatResponse(
                message: "No \(filterName.lowercased()) items! Either you're on top of things (unlikely) or you forgot to tell me about stuff (more likely).",
                action: .list([])
            )
        }

        var response = "\(filter?.displayName ?? "Pending") (\(memories.count)):\n"

        for (index, memory) in memories.prefix(8).enumerated() {
            let category = memory.category.displayName
            let dueInfo = memory.effectiveDueDate.map { formatRelativeDate($0) } ?? "no due date"
            response += "\n\(index + 1). [\(category)] \(memory.content ?? "") - \(dueInfo)"
        }

        if memories.count > 8 {
            response += "\n\n...plus \(memories.count - 8) more. You're really stacking them up."
        }

        return ChatResponse(
            message: response,
            action: .list(memories)
        )
    }

    private func handleMarkComplete(query: String) -> ChatResponse {
        let results = memoryService.searchMemories(query: query)

        guard let memory = results.first else {
            return ChatResponse(
                message: "I don't see anything matching \"\(query)\" in your pending stuff. Are you sure you actually had that as a reminder? Or are you trying to claim credit for something you never planned to do?",
                action: .none
            )
        }

        memoryService.markAsCompleted(memory)

        let sarcasm: String
        if memoryService.overdueCount > 0 {
            sarcasm = "One down, \(memoryService.overdueCount) overdue to go. Baby steps, I guess."
        } else if memory.category == .girlfriendStuff {
            sarcasm = "Look at you, being a good partner! She might actually keep you around."
        } else {
            sarcasm = "Done! That's... surprisingly responsible of you."
        }

        return ChatResponse(
            message: "Marked as complete: \"\(memory.content ?? "")\"\n\n\(sarcasm)",
            action: .memoryCompleted(memory)
        )
    }

    private func handleDeleteMemory(query: String) -> ChatResponse {
        let results = memoryService.searchMemories(query: query)

        guard let memory = results.first else {
            return ChatResponse(
                message: "Can't find anything matching \"\(query)\" to delete. Maybe it's already gone? Or maybe you're imagining things again.",
                action: .none
            )
        }

        return ChatResponse(
            message: "Found: \"\(memory.content ?? "")\"\n\nAre you sure you want to delete this? There's no going back.",
            action: .confirmDelete(memory),
            suggestedActions: [.confirmDelete, .cancel]
        )
    }

    private func handleSnooze(query: String, duration: TimeInterval) -> ChatResponse {
        let results = memoryService.searchMemories(query: query)

        guard let memory = results.first else {
            return ChatResponse(
                message: "Can't find \"\(query)\" to snooze. But nice try avoiding your responsibilities.",
                action: .none
            )
        }

        // Calculate snooze time
        let hours = Int(duration / 3600)
        if hours <= 1 {
            memoryService.snoozeForOneHour(memory)
        } else if hours <= 3 {
            memoryService.snoozeForTwoHours(memory)
        } else {
            memoryService.snoozeUntilTomorrow(memory)
        }

        return ChatResponse(
            message: "Fine, snoozed \"\(memory.content ?? "")\" for \(hours) hour\(hours == 1 ? "" : "s"). But I WILL be back to bug you about it.",
            action: .memorySnoozed(memory)
        )
    }

    private func handleWhatsPending() -> ChatResponse {
        let pending = memoryService.fetchActiveMemories()
        let overdue = memoryService.fetchOverdueMemories()

        if pending.isEmpty && overdue.isEmpty {
            return ChatResponse(
                message: "Nothing pending! Either you're incredibly organized (doubt it) or incredibly forgetful about telling me things (more likely).",
                action: .list([])
            )
        }

        var response = ""

        if !overdue.isEmpty {
            response += "You have \(overdue.count) OVERDUE item\(overdue.count == 1 ? "" : "s"). We need to talk about your time management skills...\n"
        }

        if !pending.isEmpty {
            response += "\(pending.count) pending:\n"
            for (index, memory) in pending.prefix(5).enumerated() {
                let dueInfo = memory.effectiveDueDate.map { formatRelativeDate($0) } ?? "no due date"
                response += "\n\(index + 1). \(memory.content ?? "") - \(dueInfo)"
            }

            if pending.count > 5 {
                response += "\n\n...and \(pending.count - 5) more. You're really collecting these, huh?"
            }
        }

        return ChatResponse(
            message: response,
            action: .list(pending)
        )
    }

    private func handleWhatsToday() -> ChatResponse {
        let today = memoryService.fetchMemoriesDueToday()

        if today.isEmpty {
            return ChatResponse(
                message: "Nothing due today! Free day? Or did you just forget to add things? Knowing you, it's probably the latter.",
                action: .list([])
            )
        }

        var response = "Today you have \(today.count) thing\(today.count == 1 ? "" : "s"):\n"

        for (index, memory) in today.enumerated() {
            let timeInfo = memory.dueTime.map { " at \($0.formatted(date: .omitted, time: .shortened))" } ?? ""
            response += "\n\(index + 1). \(memory.content ?? "")\(timeInfo)"
        }

        return ChatResponse(
            message: response,
            action: .list(today)
        )
    }

    private func handleGreeting() -> ChatResponse {
        let pending = memoryService.pendingCount
        let overdue = memoryService.overdueCount

        var message = "Hey! "

        if overdue > 0 {
            message += "You've got \(overdue) overdue reminder\(overdue == 1 ? "" : "s"). We really need to work on your follow-through."
        } else if pending > 0 {
            message += "You have \(pending) thing\(pending == 1 ? "" : "s") pending. Want to see what's coming up?"
        } else {
            message += "No pending reminders. Either you're on top of things, or you haven't told me about anything yet. I'm betting on the latter."
        }

        return ChatResponse(
            message: message,
            action: .none,
            suggestedActions: pending > 0 ? [.viewPending, .addMemory] : [.addMemory]
        )
    }

    private func handleSuggest() async -> ChatResponse {
        let pending = memoryService.fetchActiveMemories()
        let overdue = memoryService.fetchOverdueMemories()

        if overdue.isEmpty && pending.isEmpty {
            return ChatResponse(
                message: "I'd suggest adding some stuff for me to remind you about. Otherwise I'm just sitting here looking pretty.",
                action: .none,
                suggestedActions: [.addMemory]
            )
        }

        var suggestion = ""

        if !overdue.isEmpty {
            suggestion = "Maybe start with the \(overdue.count) thing\(overdue.count == 1 ? "" : "s") you've already missed? Just a thought."
        } else if let urgent = pending.first(where: { $0.category == .girlfriendStuff }) {
            suggestion = "You have a girlfriend-related reminder coming up: \"\(urgent.content ?? "")\". I'd prioritize that if I were you."
        } else if let first = pending.first {
            suggestion = "How about tackling \"\(first.content ?? "")\"? It's been sitting there waiting for you."
        }

        return ChatResponse(
            message: suggestion,
            action: .none,
            suggestedActions: [.viewPending, .markComplete]
        )
    }

    private func handleUnknown(originalInput: String) async -> ChatResponse {
        // Try to generate a helpful response via Claude
        do {
            let context = ResponseContext(
                pendingCount: memoryService.pendingCount,
                overdueCount: memoryService.overdueCount,
                lastAction: "unknown input"
            )

            let response = try await claudeService.generateResponse(
                for: "User said: \"\(originalInput)\". I don't understand what they want. Generate a short, sarcastic but helpful response explaining what I can do.",
                context: context
            )

            return ChatResponse(message: response, action: .none)
        } catch {
            return ChatResponse(
                message: "I heard you say: \"\(originalInput)\"\n\nBut I have no idea what you want me to do with that. Try:\n\n- \"Remember to...\" - save something\n- \"What's pending?\" - see reminders\n- \"What's today?\" - today's tasks\n- \"Mark X done\" - complete something",
                action: .none
            )
        }
    }

    // MARK: - Error Handling

    private func handleError(_ error: ClaudeAPIError) -> ChatResponse {
        switch error {
        case .noAPIKey:
            return ChatResponse(
                message: "I need a Claude API key to think properly. Go to Settings and add one. I'll wait... impatiently.",
                action: .error("No API key"),
                suggestedActions: [.openSettings]
            )
        case .rateLimited:
            return ChatResponse(
                message: "Whoa, slow down! Even my brain needs a break. Try again in a few seconds.",
                action: .error("Rate limited")
            )
        case .networkError:
            return ChatResponse(
                message: "Can't reach the internet. Are you sure you're connected? Or did your wifi give up on you again?",
                action: .error("Network error")
            )
        default:
            return ChatResponse(
                message: "Something broke on my end. Not my fault (probably). Try again?",
                action: .error(error.localizedDescription ?? "Unknown error")
            )
        }
    }

    // MARK: - Helpers

    private func getRecentMemoryTitles() -> [String] {
        return memoryService.fetchActiveMemories()
            .prefix(5)
            .compactMap { $0.content }
    }

    private func formatRelativeDate(_ date: Date) -> String {
        let now = Date()
        let calendar = Calendar.current

        if calendar.isDateInToday(date) {
            return "today"
        } else if calendar.isDateInTomorrow(date) {
            return "tomorrow"
        } else if date < now {
            return "OVERDUE"
        } else {
            return date.formatted(date: .abbreviated, time: .omitted)
        }
    }
}

// MARK: - Response Models

/// Response from NLP processing
struct ChatResponse {
    let message: String
    let action: ChatAction
    var suggestedActions: [SuggestedAction]

    init(message: String, action: ChatAction, suggestedActions: [SuggestedAction] = []) {
        self.message = message
        self.action = action
        self.suggestedActions = suggestedActions
    }
}

/// Action to take based on NLP result
enum ChatAction {
    case none
    case memoryCreated(MemoryEntity)
    case memoryCompleted(MemoryEntity)
    case memorySnoozed(MemoryEntity)
    case memoryDeleted(MemoryEntity)
    case confirmDelete(MemoryEntity)
    case searchResults([MemoryEntity])
    case list([MemoryEntity])
    case error(String)
}

/// Suggested follow-up actions
enum SuggestedAction: String, CaseIterable {
    case addMemory = "Add Memory"
    case viewPending = "View Pending"
    case markComplete = "Mark Complete"
    case addDueDate = "Add Due Date"
    case addAnother = "Add Another"
    case confirmDelete = "Confirm Delete"
    case cancel = "Cancel"
    case openSettings = "Open Settings"
}
