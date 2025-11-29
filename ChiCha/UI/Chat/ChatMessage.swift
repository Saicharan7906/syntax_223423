//
//  ChatMessage.swift
//  ChiCha
//
//  Model for chat messages between user and CHICHA.
//

import Foundation

/// Represents a single chat message
struct ChatMessage: Identifiable, Equatable {
    let id: UUID
    let content: String
    let isFromUser: Bool
    let timestamp: Date
    let relatedMemoryId: UUID?

    init(
        id: UUID = UUID(),
        content: String,
        isFromUser: Bool,
        timestamp: Date = Date(),
        relatedMemoryId: UUID? = nil
    ) {
        self.id = id
        self.content = content
        self.isFromUser = isFromUser
        self.timestamp = timestamp
        self.relatedMemoryId = relatedMemoryId
    }

    // MARK: - Static Helpers

    /// Create a user message
    static func user(_ content: String) -> ChatMessage {
        ChatMessage(content: content, isFromUser: true)
    }

    /// Create a CHICHA response
    static func chicha(_ content: String, relatedTo memoryId: UUID? = nil) -> ChatMessage {
        ChatMessage(content: content, isFromUser: false, relatedMemoryId: memoryId)
    }
}

// MARK: - Sample Messages

extension ChatMessage {
    static let sampleConversation: [ChatMessage] = [
        .chicha("Hey there! I'm CHICHA, your sarcastic memory keeper. What do you need?"),
        .user("What's coming up today?"),
        .chicha("Oh, actually checking your schedule? I'm impressed. You have 2 things today:\n\n1. Call mom at 3pm\n2. Submit the report by EOD\n\nTry not to forget this time. 😏"),
        .user("Remember to buy flowers for Sarah"),
        .chicha("Got it! I've saved 'Buy flowers for Sarah' under Girlfriend Stuff. You're welcome for saving your relationship... again."),
    ]
}
