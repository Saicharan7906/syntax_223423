//
//  DetectionConfirmationView.swift
//  ChiCha
//
//  Floating confirmation UI for detected content.
//  Allows users to confirm or dismiss detected promises/commitments.
//

import SwiftUI

struct DetectionConfirmationView: View {

    @EnvironmentObject var contentAnalyzer: ContentAnalyzer
    @State private var currentDetection: DetectedContent?
    @State private var isExpanded: Bool = false
    @State private var editedContent: String = ""
    @State private var selectedCategory: MemoryCategory = .randomMisc
    @State private var showDatePicker: Bool = false
    @State private var dueDate: Date = Date()
    @State private var hasDueDate: Bool = false

    var body: some View {
        Group {
            if let detection = currentDetection {
                detectionCard(for: detection)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .contentDetected)) { notification in
            if let detection = notification.userInfo?["detection"] as? DetectedContent {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                    currentDetection = detection
                    editedContent = detection.content
                    selectedCategory = detection.suggestedCategory
                    hasDueDate = detection.suggestedDueDate != nil
                    dueDate = detection.suggestedDueDate ?? Date()
                }
            }
        }
    }

    @ViewBuilder
    private func detectionCard(for detection: DetectedContent) -> some View {
        VStack(spacing: 0) {
            // Header
            HStack(spacing: 10) {
                // Type icon
                ZStack {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(categoryColor(detection.suggestedCategory).opacity(0.2))
                        .frame(width: 32, height: 32)

                    Image(systemName: detection.type.icon)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(categoryColor(detection.suggestedCategory))
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text("Detected: \(detection.type.displayName)")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.primary)

                    if let app = detection.sourceApp {
                        Text("from \(app)")
                            .font(.system(size: 10))
                            .foregroundColor(.secondary)
                    }
                }

                Spacer()

                // Confidence indicator
                Text("\(Int(detection.confidence * 100))%")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(.secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(
                        Capsule()
                            .fill(Color.secondary.opacity(0.1))
                    )

                // Expand/collapse button
                Button {
                    withAnimation(.spring(response: 0.25, dampingFraction: 0.7)) {
                        isExpanded.toggle()
                    }
                } label: {
                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(.secondary)
                        .frame(width: 24, height: 24)
                        .background(
                            Circle()
                                .fill(Color.secondary.opacity(0.1))
                        )
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)

            Divider()
                .opacity(0.5)

            // Content preview/edit
            VStack(alignment: .leading, spacing: 10) {
                if isExpanded {
                    // Editable content
                    TextField("Content", text: $editedContent, axis: .vertical)
                        .textFieldStyle(.plain)
                        .font(.system(size: 13))
                        .lineLimit(3...5)
                        .padding(10)
                        .background(
                            RoundedRectangle(cornerRadius: 8)
                                .fill(Color.primary.opacity(0.03))
                        )

                    // Category picker
                    HStack {
                        Text("Category:")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(.secondary)

                        Picker("", selection: $selectedCategory) {
                            ForEach(MemoryCategory.allCases, id: \.self) { category in
                                Text(category.displayName).tag(category)
                            }
                        }
                        .pickerStyle(.menu)
                        .labelsHidden()
                    }

                    // Due date toggle
                    HStack {
                        Toggle(isOn: $hasDueDate) {
                            Text("Set due date")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundColor(.secondary)
                        }
                        .toggleStyle(.checkbox)

                        if hasDueDate {
                            DatePicker("", selection: $dueDate, displayedComponents: [.date, .hourAndMinute])
                                .labelsHidden()
                                .datePickerStyle(.compact)
                        }
                    }
                } else {
                    // Collapsed content preview
                    Text(detection.content)
                        .font(.system(size: 13))
                        .lineLimit(2)
                        .foregroundColor(.primary)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)

            Divider()
                .opacity(0.5)

            // Action buttons
            HStack(spacing: 10) {
                // Dismiss button
                Button {
                    dismissDetection(detection)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "xmark")
                            .font(.system(size: 10, weight: .bold))
                        Text("Dismiss")
                            .font(.system(size: 12, weight: .medium))
                    }
                    .foregroundColor(.secondary)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(
                        Capsule()
                            .fill(Color.secondary.opacity(0.1))
                    )
                }
                .buttonStyle(.plain)

                Spacer()

                // Confirm button
                Button {
                    confirmDetection(detection)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "checkmark")
                            .font(.system(size: 10, weight: .bold))
                        Text("Save")
                            .font(.system(size: 12, weight: .medium))
                    }
                    .foregroundColor(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(
                        Capsule()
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
                    )
                    .shadow(color: Color.blue.opacity(0.3), radius: 4, x: 0, y: 2)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
        }
        .frame(width: 320)
        .background(
            ZStack {
                RoundedRectangle(cornerRadius: 16)
                    .fill(.ultraThinMaterial)

                RoundedRectangle(cornerRadius: 16)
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
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .shadow(color: .black.opacity(0.15), radius: 20, x: 0, y: 10)
        .shadow(color: .black.opacity(0.08), radius: 8, x: 0, y: 4)
        .transition(.asymmetric(
            insertion: .scale(scale: 0.9).combined(with: .opacity).combined(with: .offset(y: 20)),
            removal: .scale(scale: 0.9).combined(with: .opacity)
        ))
    }

    private func categoryColor(_ category: MemoryCategory) -> Color {
        switch category {
        case .girlfriendStuff: return .pink
        case .workMeetings: return .blue
        case .promises: return .purple
        case .importantDates: return .orange
        case .randomMisc: return .green
        }
    }

    private func confirmDetection(_ detection: DetectedContent) {
        // Create updated detection with edited values
        let updatedDetection = DetectedContent(
            id: detection.id,
            type: detection.type,
            content: editedContent,
            suggestedCategory: selectedCategory,
            suggestedDueDate: hasDueDate ? dueDate : nil,
            suggestedDueTime: hasDueDate ? dueDate : nil,
            confidence: detection.confidence,
            sourceApp: detection.sourceApp,
            sourceContext: detection.sourceContext,
            detectedAt: detection.detectedAt
        )

        contentAnalyzer.confirmDetection(updatedDetection)

        withAnimation(.spring(response: 0.25, dampingFraction: 0.7)) {
            currentDetection = nil
            isExpanded = false
        }

        // Check for next pending detection
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            if let next = contentAnalyzer.pendingDetections.first {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                    currentDetection = next
                    editedContent = next.content
                    selectedCategory = next.suggestedCategory
                    hasDueDate = next.suggestedDueDate != nil
                    dueDate = next.suggestedDueDate ?? Date()
                }
            }
        }
    }

    private func dismissDetection(_ detection: DetectedContent) {
        contentAnalyzer.dismissDetection(detection)

        withAnimation(.spring(response: 0.25, dampingFraction: 0.7)) {
            currentDetection = nil
            isExpanded = false
        }

        // Check for next pending detection
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            if let next = contentAnalyzer.pendingDetections.first {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                    currentDetection = next
                    editedContent = next.content
                    selectedCategory = next.suggestedCategory
                }
            }
        }
    }
}

// MARK: - Detection Badge (for widget)

struct DetectionBadge: View {

    let count: Int

    var body: some View {
        if count > 0 {
            ZStack {
                Circle()
                    .fill(Color.orange)
                    .frame(width: 18, height: 18)

                Text("\(min(count, 9))\(count > 9 ? "+" : "")")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(.white)
            }
            .shadow(color: Color.orange.opacity(0.4), radius: 4, x: 0, y: 2)
        }
    }
}

// MARK: - Preview

#Preview {
    VStack {
        DetectionConfirmationView()
            .environmentObject(ContentAnalyzer.shared)
    }
    .padding(40)
    .frame(width: 400, height: 400)
}
