//
//  ChatPanelView.swift
//  ChiCha
//
//  The main chat panel that slides out from the widget.
//  Contains message history, input field, and quick actions.
//

import SwiftUI
import CoreData

struct ChatPanelView: View {

    @EnvironmentObject var widgetManager: WidgetManager
    @EnvironmentObject var memoryService: MemoryService
    @Environment(\.managedObjectContext) private var viewContext

    @State private var messages: [ChatMessage] = []
    @State private var inputText: String = ""
    @State private var isProcessing: Bool = false
    @State private var showPendingReminders: Bool = false

    var body: some View {
        ZStack {
            // Main chat view
            VStack(spacing: 0) {
                // Header
                ChatHeader()

                Divider()
                    .opacity(0.5)

                // Messages
                ChatMessageList(messages: messages)

                // Quick Actions
                QuickActionsBar(
                    pendingCount: memoryService.pendingCount,
                    onAction: handleQuickAction
                )

                // Input Area
                ChatInputArea(
                    text: $inputText,
                    isProcessing: isProcessing,
                    onSend: sendMessage
                )
            }
            .frame(width: 380, height: 520)
            .background(
                ZStack {
                    // Background with blur effect
                    RoundedRectangle(cornerRadius: 20)
                        .fill(.ultraThinMaterial)

                    // Subtle border
                    RoundedRectangle(cornerRadius: 20)
                        .strokeBorder(
                            LinearGradient(
                                colors: [
                                    Color.white.opacity(0.3),
                                    Color.white.opacity(0.1),
                                    Color.clear
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 1
                        )
                }
            )
            .clipShape(RoundedRectangle(cornerRadius: 20))
            .shadow(color: .black.opacity(0.2), radius: 30, x: 0, y: 15)
            .shadow(color: .black.opacity(0.1), radius: 10, x: 0, y: 5)

            // Pending reminders overlay
            if showPendingReminders {
                Color.black.opacity(0.3)
                    .ignoresSafeArea()
                    .onTapGesture {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                            showPendingReminders = false
                        }
                    }

                PendingRemindersView(
                    isPresented: $showPendingReminders,
                    onAction: handleReminderAction
                )
                .transition(.scale(scale: 0.9).combined(with: .opacity))
            }
        }
        .onAppear {
            if messages.isEmpty {
                addWelcomeMessage()
            }
        }
    }

    // MARK: - Reminder Actions

    private func handleReminderAction(_ memory: MemoryEntity, _ action: ReminderAction) {
        switch action {
        case .complete:
            memoryService.markAsCompleted(memory)
            messages.append(.chicha("Done! Marked '\(memory.content ?? "task")' as completed. Look at you being productive!"))

        case .snooze:
            memoryService.snoozeForOneHour(memory)
            messages.append(.chicha("Snoozed '\(memory.content ?? "task")' for 1 hour. Procrastination is an art form, I guess."))

        case .delete:
            let content = memory.content ?? "that task"
            memoryService.deleteMemory(memory)
            messages.append(.chicha("Deleted '\(content)'. Gone forever. Poof. Hope you didn't need that."))

        case .edit:
            // Could open an edit dialog
            break
        }

        // Close the panel if no more items
        if memoryService.pendingCount == 0 {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                showPendingReminders = false
            }
        }
    }

    // MARK: - Actions

    private func addWelcomeMessage() {
        let pendingCount = memoryService.pendingCount
        let overdueCount = memoryService.overdueCount
        let missedHandler = MissedReminderHandler.shared

        var welcomeText = "Hey! I'm CHICHA. "

        if overdueCount > 0 {
            welcomeText += "You've got \(overdueCount) overdue reminder\(overdueCount == 1 ? "" : "s"). We need to talk about your time management skills..."
        } else if pendingCount > 0 {
            welcomeText += "You have \(pendingCount) thing\(pendingCount == 1 ? "" : "s") pending. Want to see what's coming up?"
        } else {
            welcomeText += "No pending reminders. Either you're on top of things, or you haven't told me about anything yet."
        }

        messages.append(.chicha(welcomeText))

        // Add yesterday's missed summary if any
        if let yesterdaySummary = missedHandler.generateYesterdaysSummary() {
            messages.append(.chicha(yesterdaySummary))
        }
    }

    private func sendMessage() {
        let trimmedText = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedText.isEmpty else { return }

        // Add user message
        messages.append(.user(trimmedText))
        inputText = ""
        isProcessing = true

        // Try quick local processing first
        if let quickResponse = NLPRouter.shared.processInputQuick(trimmedText) {
            messages.append(.chicha(quickResponse.message))
            isProcessing = false
            return
        }

        // Fall back to Claude-powered processing
        Task {
            let response = await NLPRouter.shared.processInput(trimmedText)

            await MainActor.run {
                messages.append(.chicha(response.message))
                isProcessing = false
            }
        }
    }

    private func processUserInputLegacy(_ input: String) -> String {
        let lowercased = input.lowercased()

        // Check for common intents
        if lowercased.contains("pending") || lowercased.contains("coming up") || lowercased.contains("what's up") {
            return handlePendingQuery()
        }

        if lowercased.contains("today") {
            return handleTodayQuery()
        }

        if lowercased.contains("remember") || lowercased.contains("remind") || lowercased.contains("don't forget") {
            return handleAddMemory(input)
        }

        if lowercased.contains("done") || lowercased.contains("completed") || lowercased.contains("finished") {
            return "Which task did you complete? Just tell me and I'll mark it done. If you actually did it, that is..."
        }

        // Default response
        return "I heard you say: \"\(input)\"\n\nI can help you with:\n• \"What's pending?\" - see your reminders\n• \"Remember...\" - save something new\n• \"What's today?\" - today's tasks\n\nTry being more specific. I'm smart, but I'm not a mind reader. Yet."
    }

    private func handlePendingQuery() -> String {
        let memories = memoryService.fetchActiveMemories()

        if memories.isEmpty {
            return "Nothing pending! Either you're incredibly organized, or incredibly forgetful about telling me things. I'm betting on the latter."
        }

        var response = "You have \(memories.count) pending:\n\n"
        for (index, memory) in memories.prefix(5).enumerated() {
            let category = memory.category.displayName
            let content = memory.content ?? "No content"
            let dueInfo = memory.effectiveDueDate.map { "due \($0.formatted(date: .abbreviated, time: .shortened))" } ?? "no due date"
            response += "\(index + 1). [\(category)] \(content) - \(dueInfo)\n"
        }

        if memories.count > 5 {
            response += "\n...and \(memories.count - 5) more. You're really stacking them up."
        }

        return response
    }

    private func handleTodayQuery() -> String {
        let todayMemories = memoryService.fetchMemoriesDueToday()

        if todayMemories.isEmpty {
            return "Nothing due today! Free day? Or did you just forget to add things?"
        }

        var response = "Today you have \(todayMemories.count) thing\(todayMemories.count == 1 ? "" : "s"):\n\n"
        for (index, memory) in todayMemories.enumerated() {
            let content = memory.content ?? "No content"
            let timeInfo = memory.dueTime.map { "at \($0.formatted(date: .omitted, time: .shortened))" } ?? ""
            response += "\(index + 1). \(content) \(timeInfo)\n"
        }

        return response
    }

    private func handleAddMemory(_ input: String) -> String {
        // Extract the content after "remember" or "remind"
        var content = input
        let triggers = ["remember to", "remember that", "remind me to", "remind me", "don't forget to", "don't forget"]
        for trigger in triggers {
            if let range = content.lowercased().range(of: trigger) {
                content = String(content[range.upperBound...]).trimmingCharacters(in: .whitespaces)
                break
            }
        }

        if content.isEmpty || content.lowercased() == input.lowercased() {
            return "Remember what exactly? You gotta give me something to work with here."
        }

        // Create the memory
        let _ = memoryService.createMemory(
            content: content,
            category: .randomMisc,
            source: .chat
        )

        return "Got it! I've saved: \"\(content)\"\n\nCategory: Random/Misc (you can change this later)\nNo due date set.\n\nWant to add a due date? Just tell me when."
    }

    private func handleQuickAction(_ action: QuickAction) {
        switch action {
        case .pending:
            // Show the pending reminders view
            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                showPendingReminders = true
            }

        case .today:
            messages.append(.user("What's today?"))
            let response = handleTodayQuery()
            messages.append(.chicha(response))

        case .add:
            messages.append(.chicha("What do you want me to remember? Just type it out and I'll save it.\n\nTip: Include a time like 'tomorrow at 3pm' and I'll set a reminder automatically!"))
        }
    }
}

// MARK: - Chat Header

struct ChatHeader: View {

    @EnvironmentObject var widgetManager: WidgetManager
    @State private var isCloseHovering = false

    var body: some View {
        HStack(spacing: 12) {
            // Logo/Icon with subtle glow - rounded square
            ZStack {
                RoundedRectangle(cornerRadius: 10)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(red: 0.3, green: 0.55, blue: 1.0),
                                Color(red: 0.2, green: 0.45, blue: 0.95)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 36, height: 36)
                    .shadow(color: Color.blue.opacity(0.3), radius: 8, x: 0, y: 2)

                Image(systemName: "face.smiling")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(.white)
            }

            VStack(alignment: .leading, spacing: 1) {
                Text("CHICHA")
                    .font(.system(size: 15, weight: .bold, design: .rounded))

                Text("Your sarcastic assistant")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(.secondary)
            }

            Spacer()

            // Close button with hover effect
            Button {
                withAnimation(.spring(response: 0.25, dampingFraction: 0.7)) {
                    widgetManager.hideChatPanel()
                }
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(isCloseHovering ? .white : .secondary)
                    .frame(width: 26, height: 26)
                    .background(
                        Circle()
                            .fill(isCloseHovering ? Color.red.opacity(0.8) : Color.secondary.opacity(0.12))
                    )
            }
            .buttonStyle(.plain)
            .onHover { hovering in
                withAnimation(.easeInOut(duration: 0.15)) {
                    isCloseHovering = hovering
                }
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 16)
    }
}

// MARK: - Message List

struct ChatMessageList: View {

    let messages: [ChatMessage]

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 8) {
                    ForEach(messages) { message in
                        ChatBubble(message: message)
                            .id(message.id)
                    }
                }
                .padding(.vertical, 12)
            }
            .onChange(of: messages.count) { _, _ in
                if let lastMessage = messages.last {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                        proxy.scrollTo(lastMessage.id, anchor: .bottom)
                    }
                }
            }
        }
    }
}

// MARK: - Quick Actions

enum QuickAction {
    case pending
    case today
    case add
}

struct QuickActionsBar: View {

    let pendingCount: Int
    let onAction: (QuickAction) -> Void

    var body: some View {
        HStack(spacing: 10) {
            QuickActionButton(
                title: "Pending",
                icon: "clock.fill",
                color: .orange,
                badge: pendingCount > 0 ? pendingCount : nil,
                action: { onAction(.pending) }
            )
            QuickActionButton(title: "Today", icon: "calendar", color: .green, action: { onAction(.today) })
            QuickActionButton(title: "Add", icon: "plus", color: .blue, action: { onAction(.add) })
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
}

struct QuickActionButton: View {

    let title: String
    let icon: String
    let color: Color
    var badge: Int? = nil
    let action: () -> Void

    @State private var isHovering = false
    @State private var isPressed = false

    var body: some View {
        Button(action: action) {
            ZStack(alignment: .topTrailing) {
                HStack(spacing: 6) {
                    Image(systemName: icon)
                        .font(.system(size: 11, weight: .semibold))
                    Text(title)
                        .font(.system(size: 12, weight: .semibold))
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(
                    Capsule()
                        .fill(isHovering ? color.opacity(0.18) : color.opacity(0.1))
                )
                .overlay(
                    Capsule()
                        .strokeBorder(color.opacity(isHovering ? 0.4 : 0.2), lineWidth: 1)
                )
                .foregroundColor(color)

                // Badge
                if let badge = badge, badge > 0 {
                    Text(badge > 99 ? "99+" : "\(badge)")
                        .font(.system(size: 9, weight: .bold, design: .rounded))
                        .foregroundColor(.white)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(
                            Capsule()
                                .fill(Color.red)
                        )
                        .offset(x: 6, y: -6)
                }
            }
            .scaleEffect(isPressed ? 0.95 : 1.0)
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            withAnimation(.easeInOut(duration: 0.15)) {
                isHovering = hovering
            }
        }
        .simultaneousGesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in isPressed = true }
                .onEnded { _ in
                    isPressed = false
                    action()
                }
        )
        .animation(.spring(response: 0.2, dampingFraction: 0.7), value: isPressed)
    }
}

// MARK: - Input Area

struct ChatInputArea: View {

    @Binding var text: String
    let isProcessing: Bool
    let onSend: () -> Void

    @State private var isFocused = false
    @State private var isSendHovering = false

    var body: some View {
        HStack(spacing: 12) {
            // Text input with focus ring
            ZStack(alignment: .leading) {
                if text.isEmpty {
                    Text("Type a message...")
                        .font(.system(size: 14))
                        .foregroundColor(.secondary.opacity(0.7))
                        .padding(.leading, 16)
                }

                TextField("", text: $text)
                    .textFieldStyle(.plain)
                    .font(.system(size: 14))
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .onSubmit {
                        if !text.isEmpty {
                            onSend()
                        }
                    }
            }
            .background(
                RoundedRectangle(cornerRadius: 22)
                    .fill(Color.primary.opacity(0.05))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 22)
                    .strokeBorder(
                        isFocused ? Color.blue.opacity(0.5) : Color.primary.opacity(0.1),
                        lineWidth: isFocused ? 2 : 1
                    )
            )
            .animation(.easeInOut(duration: 0.2), value: isFocused)

            // Send button with animations
            Button {
                if !text.isEmpty && !isProcessing {
                    onSend()
                }
            } label: {
                ZStack {
                    if isProcessing {
                        ProgressView()
                            .scaleEffect(0.55)
                            .tint(.white)
                    } else {
                        Image(systemName: "arrow.up")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(.white)
                    }
                }
                .frame(width: 38, height: 38)
                .background(
                    Circle()
                        .fill(
                            text.isEmpty || isProcessing
                                ? Color.secondary.opacity(0.3)
                                : (isSendHovering ? Color.blue.opacity(0.9) : Color.blue)
                        )
                )
                .shadow(
                    color: text.isEmpty ? .clear : Color.blue.opacity(0.3),
                    radius: isSendHovering ? 8 : 4,
                    x: 0,
                    y: 2
                )
                .scaleEffect(isSendHovering && !text.isEmpty ? 1.05 : 1.0)
            }
            .buttonStyle(.plain)
            .disabled(text.isEmpty || isProcessing)
            .onHover { hovering in
                withAnimation(.easeInOut(duration: 0.15)) {
                    isSendHovering = hovering
                }
            }
            .animation(.spring(response: 0.25, dampingFraction: 0.6), value: text.isEmpty)
            .animation(.spring(response: 0.2, dampingFraction: 0.7), value: isSendHovering)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
    }
}

// MARK: - Preview

#Preview {
    ChatPanelView()
        .environmentObject(WidgetManager.shared)
        .environmentObject(MemoryService.shared)
        .environment(\.managedObjectContext, PersistenceController.preview.viewContext)
}
