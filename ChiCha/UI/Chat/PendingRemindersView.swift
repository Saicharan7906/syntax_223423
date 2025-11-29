//
//  PendingRemindersView.swift
//  ChiCha
//
//  Shows pending reminders in a formatted, actionable list.
//  Each reminder is displayed as a button with proper formatting.
//

import SwiftUI

/// View showing all pending reminders with formatted buttons
struct PendingRemindersView: View {

    @EnvironmentObject var memoryService: MemoryService
    @Binding var isPresented: Bool

    /// Callback when a memory action is taken
    var onAction: ((MemoryEntity, ReminderAction) -> Void)?

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Pending Reminders")
                        .font(.system(size: 16, weight: .bold, design: .rounded))

                    Text("\(memoryService.pendingCount) items")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }

                Spacer()

                Button {
                    isPresented = false
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 20))
                        .foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)

            Divider()

            // Content
            if memoryService.pendingCount == 0 {
                PendingEmptyStateView()
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        // Overdue Section
                        let overdueMemories = memoryService.fetchOverdueMemories()
                        if !overdueMemories.isEmpty {
                            SectionHeader(title: "Overdue", icon: "exclamationmark.triangle.fill", color: .red)

                            ForEach(overdueMemories, id: \.id) { memory in
                                ReminderCard(memory: memory, isOverdue: true, onAction: onAction)
                            }
                        }

                        // Due Today Section
                        let todayMemories = memoryService.fetchMemoriesDueToday()
                            .filter { !overdueMemories.contains($0) }
                        if !todayMemories.isEmpty {
                            SectionHeader(title: "Due Today", icon: "calendar", color: .orange)

                            ForEach(todayMemories, id: \.id) { memory in
                                ReminderCard(memory: memory, isToday: true, onAction: onAction)
                            }
                        }

                        // Upcoming Section
                        let activeMemories = memoryService.fetchActiveMemories()
                        let upcomingMemories = activeMemories.filter { memory in
                            !overdueMemories.contains(where: { $0.id == memory.id }) &&
                            !todayMemories.contains(where: { $0.id == memory.id })
                        }

                        if !upcomingMemories.isEmpty {
                            SectionHeader(title: "Upcoming", icon: "clock", color: .blue)

                            ForEach(upcomingMemories, id: \.id) { memory in
                                ReminderCard(memory: memory, onAction: onAction)
                            }
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                }
            }
        }
        .frame(width: 340, height: 420)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(.ultraThinMaterial)
        )
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .shadow(color: .black.opacity(0.2), radius: 20, x: 0, y: 10)
    }
}

// MARK: - Section Header

struct SectionHeader: View {
    let title: String
    let icon: String
    let color: Color

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(color)

            Text(title)
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundColor(color)

            Spacer()
        }
        .padding(.horizontal, 4)
        .padding(.top, 8)
        .padding(.bottom, 4)
    }
}

// MARK: - Reminder Card

struct ReminderCard: View {

    let memory: MemoryEntity
    var isOverdue: Bool = false
    var isToday: Bool = false
    var onAction: ((MemoryEntity, ReminderAction) -> Void)?

    @State private var isHovering = false
    @State private var showActions = false

    private let dateTimeHelper = DateTimeHelper.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Main content button
            Button {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                    showActions.toggle()
                }
            } label: {
                HStack(spacing: 12) {
                    // Category indicator
                    Circle()
                        .fill(categoryColor)
                        .frame(width: 8, height: 8)

                    VStack(alignment: .leading, spacing: 4) {
                        // Content
                        Text(memory.content ?? "No content")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(.primary)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)

                        // Due date and category
                        HStack(spacing: 8) {
                            // Due date/time
                            if let dueDate = memory.effectiveDueDate {
                                HStack(spacing: 3) {
                                    Image(systemName: timeIcon)
                                        .font(.system(size: 9))
                                    Text(formattedDueDate(dueDate))
                                        .font(.system(size: 10, weight: .medium))
                                }
                                .foregroundColor(dueDateColor)
                            }

                            // Category badge
                            Text(memory.category.displayName)
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundColor(.secondary)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(
                                    Capsule()
                                        .fill(Color.secondary.opacity(0.1))
                                )
                        }
                    }

                    Spacer()

                    // Chevron indicator
                    Image(systemName: showActions ? "chevron.up" : "chevron.down")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(.secondary)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(
                    RoundedRectangle(cornerRadius: 12)
                        .fill(isHovering ? cardBackgroundHover : cardBackground)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .strokeBorder(borderColor, lineWidth: isOverdue ? 1.5 : 1)
                )
            }
            .buttonStyle(.plain)
            .onHover { hovering in
                withAnimation(.easeInOut(duration: 0.15)) {
                    isHovering = hovering
                }
            }

            // Action buttons (when expanded)
            if showActions {
                HStack(spacing: 8) {
                    ReminderActionButton(
                        title: "Done",
                        icon: "checkmark",
                        color: .green
                    ) {
                        onAction?(memory, .complete)
                    }

                    ReminderActionButton(
                        title: "Snooze",
                        icon: "clock.arrow.circlepath",
                        color: .orange
                    ) {
                        onAction?(memory, .snooze)
                    }

                    ReminderActionButton(
                        title: "Delete",
                        icon: "trash",
                        color: .red
                    ) {
                        onAction?(memory, .delete)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }

    // MARK: - Computed Properties

    private var categoryColor: Color {
        switch memory.category {
        case .girlfriendStuff: return .pink
        case .workMeetings: return .blue
        case .promises: return .purple
        case .importantDates: return .orange
        case .randomMisc: return .gray
        }
    }

    private var cardBackground: Color {
        if isOverdue {
            return Color.red.opacity(0.05)
        } else if isToday {
            return Color.orange.opacity(0.05)
        }
        return Color.primary.opacity(0.03)
    }

    private var cardBackgroundHover: Color {
        if isOverdue {
            return Color.red.opacity(0.1)
        } else if isToday {
            return Color.orange.opacity(0.1)
        }
        return Color.primary.opacity(0.06)
    }

    private var borderColor: Color {
        if isOverdue {
            return Color.red.opacity(0.3)
        } else if isToday {
            return Color.orange.opacity(0.2)
        }
        return Color.primary.opacity(0.08)
    }

    private var dueDateColor: Color {
        if isOverdue {
            return .red
        } else if isToday {
            return .orange
        }
        return .secondary
    }

    private var timeIcon: String {
        if isOverdue {
            return "exclamationmark.circle"
        } else if isToday {
            return "clock.fill"
        }
        return "calendar"
    }

    private func formattedDueDate(_ date: Date) -> String {
        if isOverdue {
            return "Overdue - \(dateTimeHelper.relativeTimeString(from: date))"
        } else if isToday {
            if let time = memory.dueTime {
                return "Today at \(dateTimeHelper.formatTimeForDisplay(time))"
            }
            return "Today"
        } else {
            return dateTimeHelper.formatDateTimeForDisplay(date: date, time: memory.dueTime)
        }
    }
}

// MARK: - Reminder Action Button

struct ReminderActionButton: View {

    let title: String
    let icon: String
    let color: Color
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 10, weight: .semibold))
                Text(title)
                    .font(.system(size: 10, weight: .semibold))
            }
            .foregroundColor(isHovering ? .white : color)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                Capsule()
                    .fill(isHovering ? color : color.opacity(0.1))
            )
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            withAnimation(.easeInOut(duration: 0.15)) {
                isHovering = hovering
            }
        }
    }
}

// MARK: - Empty State

struct PendingEmptyStateView: View {
    var body: some View {
        VStack(spacing: 16) {
            Spacer()

            Image(systemName: "checkmark.circle")
                .font(.system(size: 48, weight: .light))
                .foregroundColor(.green.opacity(0.6))

            VStack(spacing: 4) {
                Text("All Clear!")
                    .font(.system(size: 16, weight: .semibold, design: .rounded))

                Text("No pending reminders.\nEither you're on top of things, or you forgot to tell me something.")
                    .font(.system(size: 12))
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
            }

            Spacer()
        }
        .padding(24)
    }
}

// MARK: - Reminder Action

enum ReminderAction {
    case complete
    case snooze
    case delete
    case edit
}

// MARK: - Preview

#Preview {
    PendingRemindersView(isPresented: .constant(true))
        .environmentObject(MemoryService.shared)
}
