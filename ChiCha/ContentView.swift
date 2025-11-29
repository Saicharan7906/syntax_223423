//
//  ContentView.swift
//  ChiCha
//
//  Main content view for the full app window.
//  Beautiful, premium design for managing memories.
//

import SwiftUI
import CoreData

struct ContentView: View {

    @Environment(\.managedObjectContext) private var viewContext
    @EnvironmentObject var memoryService: MemoryService
    @EnvironmentObject var audioManager: AudioManager

    // Fetch all memories sorted by due date
    @FetchRequest(
        sortDescriptors: [
            NSSortDescriptor(keyPath: \MemoryEntity.dueDate, ascending: true),
            NSSortDescriptor(keyPath: \MemoryEntity.createdAt, ascending: false)
        ],
        animation: .default
    )
    private var memories: FetchedResults<MemoryEntity>

    @State private var showingAddMemory = false
    @State private var selectedCategory: MemoryCategory = .randomMisc
    @State private var searchText: String = ""

    var body: some View {
        NavigationSplitView {
            // Sidebar
            SidebarView(
                selectedCategory: $selectedCategory,
                memories: Array(memories),
                memoryService: memoryService,
                audioManager: audioManager
            )
        } detail: {
            // Memory list for selected category
            DetailView(
                selectedCategory: selectedCategory,
                memories: Array(memories),
                showingAddMemory: $showingAddMemory,
                searchText: $searchText,
                memoryService: memoryService
            )
        }
        .sheet(isPresented: $showingAddMemory) {
            AddMemoryView(category: selectedCategory)
                .environmentObject(memoryService)
        }
        .frame(minWidth: 800, minHeight: 500)
    }
}

// MARK: - Sidebar View

struct SidebarView: View {
    @Binding var selectedCategory: MemoryCategory
    let memories: [MemoryEntity]
    let memoryService: MemoryService
    let audioManager: AudioManager

    var body: some View {
        List {
            // App Header
            VStack(spacing: 8) {
                RoundedRectangle(cornerRadius: 16)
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
                    .frame(width: 56, height: 56)
                    .overlay(
                        Image(systemName: "face.smiling")
                            .font(.system(size: 28, weight: .semibold))
                            .foregroundColor(.white)
                    )
                    .shadow(color: Color.blue.opacity(0.3), radius: 10, x: 0, y: 4)

                Text("CHICHA")
                    .font(.system(size: 18, weight: .bold, design: .rounded))

                Text("Your sarcastic assistant")
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)

            Section {
                ForEach(MemoryCategory.allCases, id: \.self) { category in
                    CategoryRowView(
                        category: category,
                        count: memories.filter { $0.category == category }.count,
                        isSelected: selectedCategory == category
                    )
                    .contentShape(Rectangle())
                    .onTapGesture {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                            selectedCategory = category
                        }
                    }
                }
            } header: {
                Text("Categories")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(.secondary)
                    .textCase(.uppercase)
            }

            Section {
                StatRowView(title: "Total", value: "\(memoryService.memoriesCount)", icon: "tray.full.fill", color: .blue)
                StatRowView(title: "Pending", value: "\(memoryService.pendingCount)", icon: "clock.fill", color: .orange)
                StatRowView(title: "Overdue", value: "\(memoryService.overdueCount)", icon: "exclamationmark.triangle.fill", color: .red)
            } header: {
                Text("Stats")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(.secondary)
                    .textCase(.uppercase)
            }

            Section {
                ForEach(RoastLevel.allCases, id: \.self) { level in
                    AudioTestButton(level: level, audioManager: audioManager)
                }

                if audioManager.isPlaying {
                    Button {
                        audioManager.stopAllAudio()
                    } label: {
                        HStack {
                            Image(systemName: "stop.fill")
                            Text("Stop Audio")
                        }
                        .foregroundColor(.red)
                    }
                    .buttonStyle(.plain)
                }
            } header: {
                Text("Audio Test")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(.secondary)
                    .textCase(.uppercase)
            }
        }
        .listStyle(.sidebar)
        .frame(minWidth: 220)
    }
}

// MARK: - Detail View

struct DetailView: View {
    let selectedCategory: MemoryCategory
    let memories: [MemoryEntity]
    @Binding var showingAddMemory: Bool
    @Binding var searchText: String
    let memoryService: MemoryService

    var filteredMemories: [MemoryEntity] {
        let categoryFiltered = memories.filter { $0.category == selectedCategory }
        if searchText.isEmpty {
            return categoryFiltered
        }
        return categoryFiltered.filter {
            ($0.content ?? "").localizedCaseInsensitiveContains(searchText)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            // Header
            DetailHeaderView(
                category: selectedCategory,
                count: filteredMemories.count,
                showingAddMemory: $showingAddMemory,
                searchText: $searchText
            )

            Divider()

            // Memory list
            if filteredMemories.isEmpty {
                EmptyStateView(category: selectedCategory)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(Array(filteredMemories.enumerated()), id: \.element.id) { index, memory in
                            MemoryCardView(memory: memory, memoryService: memoryService)

                            // Divider between items (not after last)
                            if index < filteredMemories.count - 1 {
                                Divider()
                                    .padding(.horizontal, 20)
                            }
                        }
                    }
                    .padding(.vertical, 8)
                }
            }
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }
}

// MARK: - Detail Header

struct DetailHeaderView: View {
    let category: MemoryCategory
    let count: Int
    @Binding var showingAddMemory: Bool
    @Binding var searchText: String

    @State private var isAddHovering = false

    var body: some View {
        HStack(spacing: 16) {
            // Category icon
            RoundedRectangle(cornerRadius: 12)
                .fill(category.color.opacity(0.15))
                .frame(width: 44, height: 44)
                .overlay(
                    Image(systemName: category.iconName)
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundColor(category.color)
                )

            VStack(alignment: .leading, spacing: 2) {
                Text(category.displayName)
                    .font(.system(size: 20, weight: .bold))

                Text("\(count) memor\(count == 1 ? "y" : "ies")")
                    .font(.system(size: 13))
                    .foregroundColor(.secondary)
            }

            Spacer()

            // Search field
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundColor(.secondary)
                    .font(.system(size: 13))

                TextField("Search...", text: $searchText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))

                if !searchText.isEmpty {
                    Button {
                        searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(.secondary)
                            .font(.system(size: 12))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(Color.primary.opacity(0.05))
            )
            .frame(width: 180)

            // Add button
            Button {
                showingAddMemory = true
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "plus")
                        .font(.system(size: 12, weight: .bold))
                    Text("Add")
                        .font(.system(size: 13, weight: .semibold))
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 10)
                        .fill(isAddHovering ? Color.blue : Color.blue.opacity(0.9))
                )
                .foregroundColor(.white)
                .scaleEffect(isAddHovering ? 1.02 : 1.0)
            }
            .buttonStyle(.plain)
            .onHover { hovering in
                withAnimation(.easeInOut(duration: 0.15)) {
                    isAddHovering = hovering
                }
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 18)
    }
}

// MARK: - Empty State

struct EmptyStateView: View {
    let category: MemoryCategory

    var body: some View {
        VStack(spacing: 16) {
            Spacer()

            RoundedRectangle(cornerRadius: 20)
                .fill(category.color.opacity(0.1))
                .frame(width: 80, height: 80)
                .overlay(
                    Image(systemName: category.iconName)
                        .font(.system(size: 36))
                        .foregroundColor(category.color.opacity(0.6))
                )

            Text("No memories yet")
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(.primary)

            Text("Add your first \(category.displayName.lowercased()) memory\nto get started")
                .font(.system(size: 14))
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)

            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Memory Card View

struct MemoryCardView: View {
    @ObservedObject var memory: MemoryEntity
    let memoryService: MemoryService

    @State private var isHovering = false
    @State private var showDeleteConfirm = false

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            // Status indicator
            RoundedRectangle(cornerRadius: 4)
                .fill(statusColor)
                .frame(width: 4)
                .frame(maxHeight: .infinity)

            VStack(alignment: .leading, spacing: 10) {
                // Content
                Text(memory.content ?? "")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.primary)
                    .lineLimit(3)

                // Meta info row
                HStack(spacing: 16) {
                    // Status badge
                    HStack(spacing: 4) {
                        Image(systemName: memory.reminderStatus.iconName)
                            .font(.system(size: 10))
                        Text(memory.reminderStatus.displayName)
                            .font(.system(size: 11, weight: .medium))
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(
                        RoundedRectangle(cornerRadius: 6)
                            .fill(statusColor.opacity(0.12))
                    )
                    .foregroundColor(statusColor)

                    // Roast level
                    HStack(spacing: 4) {
                        Image(systemName: "flame.fill")
                            .font(.system(size: 10))
                        Text("Level \(memory.currentRoastLevel.rawValue)")
                            .font(.system(size: 11, weight: .medium))
                    }
                    .foregroundColor(.orange)

                    // Due date
                    if let dueDate = memory.effectiveDueDate {
                        HStack(spacing: 4) {
                            Image(systemName: "clock")
                                .font(.system(size: 10))
                            Text(dueDate, style: .relative)
                                .font(.system(size: 11, weight: .medium))
                        }
                        .foregroundColor(memory.isOverdue ? .red : .secondary)
                    }

                    if memory.isPermanent {
                        HStack(spacing: 4) {
                            Image(systemName: "pin.fill")
                                .font(.system(size: 10))
                            Text("Pinned")
                                .font(.system(size: 11, weight: .medium))
                        }
                        .foregroundColor(.purple)
                    }

                    Spacer()
                }

                // Action buttons
                HStack(spacing: 12) {
                    ActionButton(
                        title: "Complete",
                        icon: "checkmark.circle.fill",
                        color: .green
                    ) {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                            memoryService.markAsCompleted(memory)
                        }
                    }

                    ActionButton(
                        title: "Snooze 1h",
                        icon: "clock.arrow.circlepath",
                        color: .blue
                    ) {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                            memoryService.snoozeForOneHour(memory)
                        }
                    }

                    Spacer()

                    // Delete button
                    Button {
                        showDeleteConfirm = true
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "trash")
                                .font(.system(size: 11))
                            Text("Delete")
                                .font(.system(size: 12, weight: .medium))
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            RoundedRectangle(cornerRadius: 8)
                                .fill(Color.red.opacity(0.1))
                        )
                        .foregroundColor(.red)
                    }
                    .buttonStyle(.plain)
                    .opacity(isHovering ? 1 : 0.6)
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
        .background(
            RoundedRectangle(cornerRadius: 0)
                .fill(isHovering ? Color.primary.opacity(0.03) : Color.clear)
        )
        .onHover { hovering in
            withAnimation(.easeInOut(duration: 0.15)) {
                isHovering = hovering
            }
        }
        .alert("Delete Memory?", isPresented: $showDeleteConfirm) {
            Button("Cancel", role: .cancel) { }
            Button("Delete", role: .destructive) {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                    memoryService.deleteMemories([memory])
                }
            }
        } message: {
            Text("This action cannot be undone.")
        }
    }

    private var statusColor: Color {
        switch memory.reminderStatus {
        case .pending: return .blue
        case .reminded: return .orange
        case .snoozed: return .purple
        case .completed: return .green
        case .missed: return .red
        }
    }
}

// MARK: - Action Button

struct ActionButton: View {
    let title: String
    let icon: String
    let color: Color
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 11))
                Text(title)
                    .font(.system(size: 12, weight: .medium))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(isHovering ? color.opacity(0.18) : color.opacity(0.1))
            )
            .foregroundColor(color)
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            withAnimation(.easeInOut(duration: 0.15)) {
                isHovering = hovering
            }
        }
    }
}

// MARK: - Category Row View

struct CategoryRowView: View {
    let category: MemoryCategory
    let count: Int
    let isSelected: Bool

    var body: some View {
        HStack(spacing: 10) {
            RoundedRectangle(cornerRadius: 8)
                .fill(isSelected ? category.color : category.color.opacity(0.15))
                .frame(width: 28, height: 28)
                .overlay(
                    Image(systemName: category.iconName)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(isSelected ? .white : category.color)
                )

            Text(category.displayName)
                .font(.system(size: 13, weight: isSelected ? .semibold : .regular))

            Spacer()

            if count > 0 {
                Text("\(count)")
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundColor(isSelected ? .white : .secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(
                        Capsule()
                            .fill(isSelected ? Color.white.opacity(0.2) : Color.primary.opacity(0.08))
                    )
            }
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 8)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(isSelected ? category.color.opacity(0.15) : Color.clear)
        )
    }
}

// MARK: - Stat Row View

struct StatRowView: View {
    let title: String
    let value: String
    let icon: String
    let color: Color

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 13))
                .foregroundColor(color)

            Text(title)
                .font(.system(size: 13))

            Spacer()

            Text(value)
                .font(.system(size: 14, weight: .bold, design: .rounded))
                .foregroundColor(color)
        }
        .padding(.vertical, 4)
    }
}

// MARK: - Audio Test Button

struct AudioTestButton: View {
    let level: RoastLevel
    let audioManager: AudioManager

    @State private var isHovering = false

    var body: some View {
        Button {
            audioManager.play(for: level, force: true)
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "speaker.wave.2.fill")
                    .font(.system(size: 11))
                    .foregroundColor(level.color)

                Text(level.displayName)
                    .font(.system(size: 12))

                Spacer()

                Text("\(audioManager.fileCount(for: level))")
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundColor(.secondary)
            }
            .padding(.vertical, 4)
            .opacity(audioManager.hasAudioFiles(for: level) ? 1 : 0.4)
        }
        .buttonStyle(.plain)
        .disabled(!audioManager.hasAudioFiles(for: level))
    }
}

// MARK: - Category Color Extension

extension MemoryCategory {
    var color: Color {
        switch self {
        case .girlfriendStuff: return .pink
        case .workMeetings: return .blue
        case .promises: return .purple
        case .importantDates: return .orange
        case .randomMisc: return .green
        }
    }
}

// MARK: - Roast Level Color Extension

extension RoastLevel {
    var color: Color {
        switch self {
        case .whisper: return .blue
        case .nudge: return .orange
        case .push: return .yellow
        case .roast: return .red
        case .brutal: return .purple
        }
    }
}

// MARK: - Add Memory View

struct AddMemoryView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var memoryService: MemoryService

    let category: MemoryCategory

    @State private var content: String = ""
    @State private var selectedCategory: MemoryCategory
    @State private var hasDueDate: Bool = false
    @State private var dueDate: Date = Date()
    @State private var isPermanent: Bool = false
    @State private var isRecurring: Bool = false
    @State private var recurrencePattern: RecurrencePattern = .daily

    init(category: MemoryCategory) {
        self.category = category
        _selectedCategory = State(initialValue: category)
    }

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Button("Cancel") {
                    dismiss()
                }
                .buttonStyle(.plain)
                .foregroundColor(.secondary)

                Spacer()

                Text("New Memory")
                    .font(.system(size: 15, weight: .semibold))

                Spacer()

                Button("Save") {
                    saveMemory()
                }
                .buttonStyle(.borderedProminent)
                .disabled(content.isEmpty)
                .keyboardShortcut(.return, modifiers: .command)
            }
            .padding()

            Divider()

            // Form
            Form {
                Section("What do you want to remember?") {
                    TextEditor(text: $content)
                        .frame(minHeight: 80)
                        .font(.system(size: 14))
                }

                Section("Category") {
                    Picker("Category", selection: $selectedCategory) {
                        ForEach(MemoryCategory.allCases, id: \.self) { cat in
                            Label(cat.displayName, systemImage: cat.iconName)
                                .tag(cat)
                        }
                    }
                    .pickerStyle(.menu)
                }

                Section("Due Date") {
                    Toggle("Has due date", isOn: $hasDueDate)

                    if hasDueDate {
                        DatePicker("Due", selection: $dueDate)
                    }
                }

                Section("Options") {
                    Toggle("Permanent (never expires)", isOn: $isPermanent)

                    Toggle("Recurring", isOn: $isRecurring)

                    if isRecurring {
                        Picker("Repeat", selection: $recurrencePattern) {
                            ForEach(RecurrencePattern.allCases, id: \.self) { pattern in
                                Text(pattern.displayName).tag(pattern)
                            }
                        }
                    }
                }
            }
            .formStyle(.grouped)
        }
        .frame(width: 420, height: 480)
    }

    private func saveMemory() {
        memoryService.createMemory(
            content: content,
            category: selectedCategory,
            source: .manual,
            dueDate: hasDueDate ? dueDate : nil,
            isRecurring: isRecurring,
            recurrencePattern: isRecurring ? recurrencePattern : nil,
            isPermanent: isPermanent
        )
        dismiss()
    }
}

// MARK: - Preview

#Preview {
    ContentView()
        .environment(\.managedObjectContext, PersistenceController.preview.viewContext)
        .environmentObject(MemoryService(persistenceController: .preview))
        .environmentObject(AudioManager.shared)
}
