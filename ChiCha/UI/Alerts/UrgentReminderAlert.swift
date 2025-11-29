//
//  UrgentReminderAlert.swift
//  ChiCha
//
//  Full-screen urgent reminder alert for Level 4-5 (Roast/Brutal) reminders.
//  Requires acknowledgment to dismiss, plays voice, shows memory details.
//

import SwiftUI

/// Full-screen alert for urgent reminders (Level 4-5)
struct UrgentReminderAlert: View {

    let memory: MemoryEntity
    let roastLevel: RoastLevel
    let onAcknowledge: () -> Void
    let onSnooze: () -> Void
    let onComplete: () -> Void

    @State private var shake = false
    @State private var pulse = false
    @State private var showActions = false

    private let escalationEngine = EscalationEngine.shared

    var body: some View {
        ZStack {
            // Background
            backgroundGradient
                .ignoresSafeArea()

            // Content
            VStack(spacing: 0) {
                Spacer()

                // Alert Icon
                alertIcon
                    .padding(.bottom, 24)

                // Title
                Text(escalationEngine.generateTitle(for: roastLevel, category: memory.category))
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .foregroundColor(.white)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
                    .modifier(ShakeEffect(shake: shake))

                // Memory Content
                VStack(spacing: 12) {
                    Text(memory.content ?? "Something important")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundColor(.white.opacity(0.95))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 40)
                        .padding(.top, 20)

                    // Due info
                    if let dueDate = memory.effectiveDueDate {
                        HStack(spacing: 6) {
                            Image(systemName: memory.isOverdue ? "exclamationmark.triangle.fill" : "clock.fill")
                                .font(.system(size: 14))

                            Text(formatDueDate(dueDate))
                                .font(.system(size: 14, weight: .medium))
                        }
                        .foregroundColor(.white.opacity(0.8))
                    }

                    // Category badge
                    HStack(spacing: 6) {
                        Circle()
                            .fill(categoryColor)
                            .frame(width: 8, height: 8)

                        Text(memory.category.displayName)
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .foregroundColor(.white.opacity(0.7))
                    .padding(.horizontal, 16)
                    .padding(.vertical, 6)
                    .background(
                        Capsule()
                            .fill(Color.white.opacity(0.15))
                    )
                }
                .padding(.bottom, 40)

                Spacer()

                // Action Buttons
                VStack(spacing: 16) {
                    // Primary: Complete
                    Button(action: onComplete) {
                        HStack(spacing: 10) {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 20))
                            Text("Mark as Done")
                                .font(.system(size: 18, weight: .semibold))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(Color.green)
                        .foregroundColor(.white)
                        .cornerRadius(14)
                    }
                    .buttonStyle(.plain)

                    // Secondary actions row
                    HStack(spacing: 12) {
                        // Snooze 10 min
                        Button(action: onSnooze) {
                            HStack(spacing: 8) {
                                Image(systemName: "clock.arrow.circlepath")
                                    .font(.system(size: 16))
                                Text("Snooze 10 min")
                                    .font(.system(size: 16, weight: .medium))
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(Color.white.opacity(0.2))
                            .foregroundColor(.white)
                            .cornerRadius(12)
                        }
                        .buttonStyle(.plain)

                        // Dismiss
                        Button(action: onAcknowledge) {
                            HStack(spacing: 8) {
                                Image(systemName: "xmark")
                                    .font(.system(size: 16, weight: .semibold))
                                Text("Dismiss")
                                    .font(.system(size: 16, weight: .medium))
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(Color.white.opacity(0.1))
                            .foregroundColor(.white.opacity(0.8))
                            .cornerRadius(12)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 32)
                .padding(.bottom, 40)
            }
        }
        .onAppear {
            startAnimations()
            playVoice()
        }
    }

    // MARK: - Subviews

    private var backgroundGradient: some View {
        LinearGradient(
            colors: gradientColors,
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    private var gradientColors: [Color] {
        switch roastLevel {
        case .whisper:
            return [Color.blue.opacity(0.8), Color.cyan.opacity(0.7), Color.black.opacity(0.8)]
        case .nudge:
            return [Color.green.opacity(0.8), Color.teal.opacity(0.7), Color.black.opacity(0.8)]
        case .push:
            return [Color.orange.opacity(0.9), Color.yellow.opacity(0.7), Color.black.opacity(0.9)]
        case .roast:
            return [Color.orange.opacity(0.9), Color.red.opacity(0.8), Color.black.opacity(0.9)]
        case .brutal:
            return [Color.red.opacity(0.9), Color.purple.opacity(0.8), Color.black]
        }
    }

    private var alertIcon: some View {
        ZStack {
            // Pulsing background
            Circle()
                .fill(Color.white.opacity(0.1))
                .frame(width: 120, height: 120)
                .scaleEffect(pulse ? 1.2 : 1.0)
                .opacity(pulse ? 0.3 : 0.6)

            Circle()
                .fill(Color.white.opacity(0.15))
                .frame(width: 100, height: 100)

            Image(systemName: alertIconName)
                .font(.system(size: 48, weight: .bold))
                .foregroundColor(.white)
                .modifier(ShakeEffect(shake: shake))
        }
    }

    private var alertIconName: String {
        switch roastLevel {
        case .whisper:
            return "bell.fill"
        case .nudge:
            return "bell.badge.fill"
        case .push:
            return "exclamationmark.triangle.fill"
        case .roast:
            return "exclamationmark.2"
        case .brutal:
            return "flame.fill"
        }
    }

    private var categoryColor: Color {
        switch memory.category {
        case .girlfriendStuff: return .pink
        case .workMeetings: return .blue
        case .promises: return .purple
        case .importantDates: return .orange
        case .randomMisc: return .gray
        }
    }

    // MARK: - Helpers

    private func formatDueDate(_ date: Date) -> String {
        if memory.isOverdue {
            let formatter = RelativeDateTimeFormatter()
            formatter.unitsStyle = .full
            return "Overdue: \(formatter.localizedString(for: date, relativeTo: Date()))"
        } else {
            let formatter = DateFormatter()
            formatter.dateStyle = .medium
            formatter.timeStyle = .short
            return "Due: \(formatter.string(from: date))"
        }
    }

    private func startAnimations() {
        // Shake animation
        withAnimation(.easeInOut(duration: 0.1).repeatCount(5, autoreverses: true)) {
            shake = true
        }

        // Pulse animation
        withAnimation(.easeInOut(duration: 1.5).repeatForever(autoreverses: true)) {
            pulse = true
        }
    }

    private func playVoice() {
        ReminderScheduler.shared.playVoiceReminder(for: roastLevel, force: true)
    }
}

// MARK: - Shake Effect

struct ShakeEffect: GeometryEffect {
    var shake: Bool
    var animatableData: CGFloat {
        get { shake ? 1 : 0 }
        set { }
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        let offset = shake ? sin(animatableData * .pi * 4) * 8 : 0
        return ProjectionTransform(CGAffineTransform(translationX: offset, y: 0))
    }
}

// MARK: - Alert Window Manager

final class UrgentAlertManager: ObservableObject {

    static let shared = UrgentAlertManager()

    @Published private(set) var isShowingAlert = false
    @Published private(set) var currentMemory: MemoryEntity?
    @Published private(set) var currentLevel: RoastLevel = .roast

    private var alertWindow: NSWindow?

    private init() {
        setupNotificationObserver()
    }

    private func setupNotificationObserver() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleReminderFired(_:)),
            name: .reminderFired,
            object: nil
        )
    }

    @objc private func handleReminderFired(_ notification: Notification) {
        guard let userInfo = notification.userInfo,
              let roastLevelRaw = userInfo["roastLevel"] as? Int,
              let roastLevel = RoastLevel(rawValue: roastLevelRaw),
              let memoryIdString = userInfo["memoryId"] as? String,
              let memoryId = UUID(uuidString: memoryIdString),
              let memory = MemoryService.shared.fetchMemory(byId: memoryId) else {
            return
        }

        // Show popup for all reminder levels
        DispatchQueue.main.async {
            self.showAlert(for: memory, level: roastLevel)
        }
    }

    func showAlert(for memory: MemoryEntity, level: RoastLevel) {
        // Show alert for all levels now

        currentMemory = memory
        currentLevel = level
        isShowingAlert = true

        createAlertWindow()
    }

    private func createAlertWindow() {
        guard let memory = currentMemory,
              let memoryId = memory.id else { return }

        // Capture the memory ID, not the object itself (to avoid Core Data crashes)
        let capturedMemoryId = memoryId

        let alertView = UrgentReminderAlert(
            memory: memory,
            roastLevel: currentLevel,
            onAcknowledge: { [weak self] in
                self?.dismissAlert()
            },
            onSnooze: { [weak self] in
                // Fetch fresh memory reference to avoid Core Data crashes
                guard let freshMemory = MemoryService.shared.fetchMemory(byId: capturedMemoryId) else {
                    self?.dismissAlert()
                    return
                }
                // Snooze for 10 minutes
                MemoryService.shared.snooze(freshMemory, for: 600)
                ReminderScheduler.shared.scheduleReminder(for: freshMemory)
                self?.dismissAlert()
            },
            onComplete: { [weak self] in
                // Fetch fresh memory reference to avoid Core Data crashes
                guard let freshMemory = MemoryService.shared.fetchMemory(byId: capturedMemoryId) else {
                    self?.dismissAlert()
                    return
                }
                MemoryService.shared.markAsCompleted(freshMemory)
                self?.dismissAlert()
            }
        )

        let hostingView = NSHostingView(rootView: alertView)

        // Create window
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 450, height: 600),
            styleMask: [.titled, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )

        window.contentView = hostingView
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isMovableByWindowBackground = true
        window.backgroundColor = .clear
        window.level = .floating
        window.center()

        alertWindow = window
        window.makeKeyAndOrderFront(nil)

        // Bring app to front
        NSApp.activate(ignoringOtherApps: true)
    }

    func dismissAlert() {
        alertWindow?.close()
        alertWindow = nil
        isShowingAlert = false
        currentMemory = nil
    }
}

// MARK: - Preview

#Preview {
    let context = PersistenceController.preview.viewContext
    let memory = MemoryEntity.create(
        in: context,
        content: "Call your girlfriend back!",
        category: .girlfriendStuff,
        dueDate: Date().addingTimeInterval(-3600)
    )

    return UrgentReminderAlert(
        memory: memory,
        roastLevel: .brutal,
        onAcknowledge: {},
        onSnooze: {},
        onComplete: {}
    )
}
