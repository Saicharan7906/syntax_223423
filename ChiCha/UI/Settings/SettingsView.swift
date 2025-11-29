//
//  SettingsView.swift
//  ChiCha
//
//  Settings panel for configuring ChiCha preferences.
//

import SwiftUI
import UserNotifications
import EventKit

struct SettingsView: View {

    @EnvironmentObject var memoryService: MemoryService
    @EnvironmentObject var audioManager: AudioManager

    var body: some View {
        TabView {
            // General Settings
            GeneralSettingsTab()
                .tabItem {
                    Label("General", systemImage: "gear")
                }

            // AI Settings
            AISettingsTab()
                .tabItem {
                    Label("AI", systemImage: "brain")
                }

            // Reminders Settings
            RemindersSettingsTab()
                .tabItem {
                    Label("Reminders", systemImage: "bell.badge")
                }

            // Screen Watch Settings
            ScreenWatchSettingsTab()
                .tabItem {
                    Label("Screen Watch", systemImage: "eye")
                }

            // Audio Settings
            AudioSettingsTab(audioManager: audioManager)
                .tabItem {
                    Label("Audio", systemImage: "speaker.wave.2")
                }

            // Calendar Settings
            CalendarSettingsTab()
                .tabItem {
                    Label("Calendar", systemImage: "calendar")
                }

            // About
            AboutTab()
                .tabItem {
                    Label("About", systemImage: "info.circle")
                }
        }
        .frame(width: 500, height: 480)
    }
}

// MARK: - AI Settings Tab

struct AISettingsTab: View {

    @State private var apiKey: String = ""
    @State private var showAPIKey: Bool = false
    @State private var hasAPIKey: Bool = false
    @State private var showSaveConfirmation: Bool = false

    var body: some View {
        Form {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Claude API Key")
                        .font(.headline)

                    Text("Required for intelligent responses. Get your key from console.anthropic.com")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }

                HStack {
                    if showAPIKey {
                        TextField("sk-ant-api...", text: $apiKey)
                            .textFieldStyle(.roundedBorder)
                            .font(.system(.body, design: .monospaced))
                    } else {
                        SecureField("sk-ant-api...", text: $apiKey)
                            .textFieldStyle(.roundedBorder)
                            .font(.system(.body, design: .monospaced))
                    }

                    Button {
                        showAPIKey.toggle()
                    } label: {
                        Image(systemName: showAPIKey ? "eye.slash" : "eye")
                            .foregroundColor(.secondary)
                    }
                    .buttonStyle(.borderless)
                }

                HStack {
                    if hasAPIKey {
                        HStack(spacing: 4) {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundColor(.green)
                            Text("API Key configured")
                                .foregroundColor(.green)
                        }
                        .font(.caption)

                        Spacer()

                        Button("Remove") {
                            _ = KeychainService.shared.deleteClaudeAPIKey()
                            apiKey = ""
                            hasAPIKey = false
                        }
                        .foregroundColor(.red)
                        .font(.caption)
                    } else {
                        HStack(spacing: 4) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundColor(.orange)
                            Text("No API Key configured")
                                .foregroundColor(.orange)
                        }
                        .font(.caption)
                    }
                }

                Button {
                    saveAPIKey()
                } label: {
                    HStack {
                        Image(systemName: "key.fill")
                        Text("Save API Key")
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(apiKey.isEmpty || !apiKey.hasPrefix("sk-"))
            } header: {
                Label("Claude AI", systemImage: "brain.head.profile")
            }

            Section {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Image(systemName: "info.circle")
                            .foregroundColor(.blue)
                        Text("How it works")
                            .font(.headline)
                    }

                    Text("CHICHA uses Claude AI to understand your messages and create intelligent responses. Your data is processed securely and never stored by the AI service.")
                        .font(.caption)
                        .foregroundColor(.secondary)

                    Link(destination: URL(string: "https://console.anthropic.com/")!) {
                        HStack {
                            Image(systemName: "arrow.up.right.square")
                            Text("Get API Key from Anthropic")
                        }
                        .font(.caption)
                    }
                }
            } header: {
                Label("About AI Features", systemImage: "questionmark.circle")
            }
        }
        .formStyle(.grouped)
        .padding()
        .onAppear {
            loadAPIKeyStatus()
        }
        .alert("API Key Saved", isPresented: $showSaveConfirmation) {
            Button("OK") { }
        } message: {
            Text("Your Claude API key has been securely stored in the Keychain.")
        }
    }

    private func loadAPIKeyStatus() {
        hasAPIKey = KeychainService.shared.hasClaudeAPIKey
        if hasAPIKey {
            // Show masked version
            if let key = KeychainService.shared.getClaudeAPIKey() {
                let prefix = String(key.prefix(10))
                let suffix = String(key.suffix(4))
                apiKey = "\(prefix)...\(suffix)"
            }
        }
    }

    private func saveAPIKey() {
        guard !apiKey.isEmpty, apiKey.hasPrefix("sk-") else { return }

        if KeychainService.shared.setClaudeAPIKey(apiKey) {
            hasAPIKey = true
            showSaveConfirmation = true
            // Mask the key after saving
            let prefix = String(apiKey.prefix(10))
            let suffix = String(apiKey.suffix(4))
            apiKey = "\(prefix)...\(suffix)"
        }
    }
}

// MARK: - General Settings Tab

struct GeneralSettingsTab: View {

    @AppStorage("launchAtLogin") private var launchAtLogin = false

    var body: some View {
        Form {
            Section("Application") {
                Toggle("Launch ChiCha at login", isOn: $launchAtLogin)

                Button {
                    NotificationCenter.default.post(name: .openMainWindow, object: nil)
                } label: {
                    HStack {
                        Image(systemName: "macwindow")
                        Text("Open Full App Window")
                    }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            }

            Section("Widget") {
                Button("Reset Widget Position") {
                    UserDefaults.standard.removeObject(forKey: "widgetPositionX")
                    UserDefaults.standard.removeObject(forKey: "widgetPositionY")
                    // Reload position
                    if let screen = NSScreen.main {
                        let screenFrame = screen.visibleFrame
                        WidgetManager.shared.widgetPosition = CGPoint(
                            x: screenFrame.maxX - 80,
                            y: screenFrame.minY + 20
                        )
                    }
                }
            }

            Section("Data") {
                HStack {
                    Text("Total Memories")
                    Spacer()
                    Text("\(MemoryService.shared.memoriesCount)")
                        .foregroundColor(.secondary)
                }

                HStack {
                    Text("Pending Reminders")
                    Spacer()
                    Text("\(MemoryService.shared.pendingCount)")
                        .foregroundColor(.secondary)
                }

                Button("Clear Completed Memories") {
                    MemoryService.shared.deleteCompletedMemories()
                }
                .foregroundColor(.red)
            }
        }
        .formStyle(.grouped)
        .padding()
    }
}

// MARK: - Audio Settings Tab

struct AudioSettingsTab: View {

    @ObservedObject var audioManager: AudioManager

    var body: some View {
        Form {
            Section("Volume") {
                HStack {
                    Image(systemName: "speaker.fill")
                        .foregroundColor(.secondary)
                    Slider(value: $audioManager.volume, in: 0...1)
                    Image(systemName: "speaker.wave.3.fill")
                        .foregroundColor(.secondary)
                }

                Toggle("Mute All Audio", isOn: $audioManager.isMuted)
            }

            Section("Audio Files") {
                ForEach(RoastLevel.allCases, id: \.self) { level in
                    HStack {
                        Circle()
                            .fill(levelColor(level))
                            .frame(width: 8, height: 8)
                        Text(level.displayName)
                        Spacer()
                        Text("\(audioManager.fileCount(for: level)) files")
                            .foregroundColor(.secondary)

                        Button {
                            audioManager.play(for: level, force: true)
                        } label: {
                            Image(systemName: "play.fill")
                        }
                        .buttonStyle(.borderless)
                        .disabled(!audioManager.hasAudioFiles(for: level))
                    }
                }
            }

            Section {
                HStack {
                    Text("Total Audio Files")
                    Spacer()
                    Text("\(audioManager.totalFileCount)")
                        .bold()
                }
            }
        }
        .formStyle(.grouped)
        .padding()
    }

    private func levelColor(_ level: RoastLevel) -> Color {
        switch level {
        case .whisper: return .blue
        case .nudge: return .orange
        case .push: return .yellow
        case .roast: return .red
        case .brutal: return .purple
        }
    }
}

// MARK: - Screen Watch Settings Tab

struct ScreenWatchSettingsTab: View {

    @ObservedObject private var screenCaptureService = ScreenCaptureService.shared
    @ObservedObject private var contentAnalyzer = ContentAnalyzer.shared

    @State private var captureInterval: Double = 30
    @State private var searchText: String = ""

    var body: some View {
        Form {
            // Permission & Status
            Section {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Screen Recording")
                            .font(.headline)

                        Text(screenCaptureService.hasPermission
                             ? "Permission granted"
                             : "Permission required for screen watching")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }

                    Spacer()

                    if screenCaptureService.hasPermission {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.title2)
                            .foregroundColor(.green)
                    } else {
                        Button("Grant Permission") {
                            screenCaptureService.requestPermission()
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }

                Toggle(isOn: Binding(
                    get: { screenCaptureService.isCapturing },
                    set: { newValue in
                        if newValue {
                            screenCaptureService.startCapturing()
                        } else {
                            screenCaptureService.stopCapturing()
                        }
                    }
                )) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Enable Screen Watching")
                        Text("Automatically detect promises and reminders")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
                .disabled(!screenCaptureService.hasPermission)

                if let lastCapture = screenCaptureService.lastCaptureTime {
                    HStack {
                        Text("Last capture")
                            .foregroundColor(.secondary)
                        Spacer()
                        Text(lastCapture, style: .relative)
                            .foregroundColor(.secondary)
                    }
                    .font(.caption)
                }
            } header: {
                Label("Screen Capture", systemImage: "rectangle.dashed.badge.record")
            }

            // Capture Settings
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Capture Interval")
                        Spacer()
                        Text("\(Int(captureInterval)) seconds")
                            .foregroundColor(.secondary)
                    }

                    Slider(value: $captureInterval, in: 10...120, step: 10) { _ in
                        screenCaptureService.captureInterval = captureInterval
                    }
                }

                Toggle("Use Claude for Analysis", isOn: $contentAnalyzer.useClaudeAnalysis)
                    .disabled(!KeychainService.shared.hasClaudeAPIKey)

                if !KeychainService.shared.hasClaudeAPIKey {
                    HStack {
                        Image(systemName: "exclamationmark.triangle")
                            .foregroundColor(.orange)
                        Text("Claude API key required for intelligent analysis")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
            } header: {
                Label("Detection Settings", systemImage: "gearshape")
            }

            // App Blacklist
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Apps in this list will not be captured for privacy")
                        .font(.caption)
                        .foregroundColor(.secondary)

                    TextField("Search apps...", text: $searchText)
                        .textFieldStyle(.roundedBorder)
                }

                // Running apps list
                let runningApps = screenCaptureService.getRunningApps()
                    .filter { searchText.isEmpty || $0.localizedCaseInsensitiveContains(searchText) }

                ForEach(runningApps, id: \.self) { appName in
                    HStack {
                        Text(appName)

                        Spacer()

                        if screenCaptureService.isBlacklisted(appName) {
                            Button {
                                screenCaptureService.unblacklistApp(appName)
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: "checkmark")
                                    Text("Blocked")
                                }
                                .font(.caption)
                                .foregroundColor(.white)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(
                                    Capsule()
                                        .fill(Color.red)
                                )
                            }
                            .buttonStyle(.plain)
                        } else {
                            Button {
                                screenCaptureService.blacklistApp(appName)
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: "plus")
                                    Text("Block")
                                }
                                .font(.caption)
                                .foregroundColor(.secondary)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(
                                    Capsule()
                                        .strokeBorder(Color.secondary.opacity(0.3), lineWidth: 1)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                // Default blocked apps
                if !searchText.isEmpty {
                    EmptyView()
                } else {
                    Divider()

                    Text("Default blocked apps:")
                        .font(.caption)
                        .foregroundColor(.secondary)

                    ForEach(Array(screenCaptureService.blacklistedApps.sorted()), id: \.self) { appName in
                        HStack {
                            Image(systemName: "lock.shield")
                                .foregroundColor(.secondary)
                            Text(appName)
                                .foregroundColor(.secondary)
                            Spacer()
                            Button {
                                screenCaptureService.unblacklistApp(appName)
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.caption)
                                    .foregroundColor(.red)
                            }
                            .buttonStyle(.plain)
                        }
                        .font(.caption)
                    }
                }
            } header: {
                Label("App Blacklist", systemImage: "eye.slash")
            }

            // Pending Detections
            if !contentAnalyzer.pendingDetections.isEmpty {
                Section {
                    ForEach(contentAnalyzer.pendingDetections) { detection in
                        HStack {
                            Image(systemName: detection.type.icon)
                                .foregroundColor(.orange)

                            VStack(alignment: .leading, spacing: 2) {
                                Text(detection.content)
                                    .lineLimit(1)
                                Text(detection.sourceApp ?? "Unknown")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }

                            Spacer()

                            Button {
                                contentAnalyzer.dismissDetection(detection)
                            } label: {
                                Image(systemName: "xmark")
                                    .foregroundColor(.secondary)
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    Button("Clear All") {
                        contentAnalyzer.clearPendingDetections()
                    }
                    .foregroundColor(.red)
                } header: {
                    Label("Pending Detections (\(contentAnalyzer.pendingDetections.count))", systemImage: "bell.badge")
                }
            }
        }
        .formStyle(.grouped)
        .padding()
        .onAppear {
            captureInterval = screenCaptureService.captureInterval
        }
    }
}

// MARK: - Reminders Settings Tab

struct RemindersSettingsTab: View {

    @ObservedObject private var scheduler = ReminderScheduler.shared
    @ObservedObject private var escalationEngine = EscalationEngine.shared

    @State private var advanceMinutes: Double = 30
    @State private var showTestNotification = false

    var body: some View {
        Form {
            // Permission & Status
            Section {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Notification Permission")
                            .font(.headline)

                        Text(scheduler.isAuthorized
                             ? "Notifications enabled"
                             : "Permission required for reminders")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }

                    Spacer()

                    if scheduler.isAuthorized {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.title2)
                            .foregroundColor(.green)
                    } else {
                        Button("Enable") {
                            Task {
                                await scheduler.requestAuthorization()
                            }
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }

                Toggle("Enable Reminders", isOn: $scheduler.remindersEnabled)
                    .disabled(!scheduler.isAuthorized)

                Toggle("Notification Sounds", isOn: $scheduler.soundEnabled)
                    .disabled(!scheduler.isAuthorized || !scheduler.remindersEnabled)

                HStack {
                    Text("Scheduled Notifications")
                        .foregroundColor(.secondary)
                    Spacer()
                    Text("\(scheduler.pendingNotificationCount)")
                        .foregroundColor(.secondary)
                        .font(.system(.body, design: .monospaced))
                }

                if let lastUpdate = scheduler.lastScheduleUpdate {
                    HStack {
                        Text("Last Updated")
                            .foregroundColor(.secondary)
                        Spacer()
                        Text(lastUpdate, style: .relative)
                            .foregroundColor(.secondary)
                    }
                    .font(.caption)
                }
            } header: {
                Label("Notifications", systemImage: "bell")
            }

            // Timing Settings
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Advance Reminder")
                        Spacer()
                        Text("\(Int(advanceMinutes)) minutes before")
                            .foregroundColor(.secondary)
                    }

                    Slider(value: $advanceMinutes, in: 5...120, step: 5) { _ in
                        scheduler.advanceReminderMinutes = Int(advanceMinutes)
                    }

                    Text("Get notified this many minutes before a task is due")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            } header: {
                Label("Timing", systemImage: "clock")
            }

            // Voice Reminders
            Section {
                Toggle("Voice Reminders", isOn: $scheduler.voiceRemindersEnabled)
                    .disabled(!scheduler.isAuthorized || !scheduler.remindersEnabled)

                VStack(alignment: .leading, spacing: 8) {
                    Text("Minimum Level for Voice")

                    Picker("Minimum Level", selection: $scheduler.voiceMinimumLevel) {
                        ForEach(RoastLevel.allCases, id: \.self) { level in
                            Text(level.displayName)
                                .tag(level)
                        }
                    }
                    .pickerStyle(.segmented)
                    .disabled(!scheduler.voiceRemindersEnabled)

                    Text("Voice reminders will only play at this level or higher")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }

                // Voice preview button
                Button {
                    playVoicePreview()
                } label: {
                    HStack {
                        Image(systemName: "speaker.wave.2")
                        Text("Preview Voice Reminder")
                    }
                }
                .disabled(!scheduler.voiceRemindersEnabled || AudioManager.shared.totalFileCount == 0)

                HStack {
                    Text("Audio Files Loaded")
                        .foregroundColor(.secondary)
                    Spacer()
                    Text("\(AudioManager.shared.totalFileCount)")
                        .foregroundColor(.secondary)
                        .font(.system(.body, design: .monospaced))
                }
            } header: {
                Label("Voice", systemImage: "waveform")
            }

            // Escalation Settings
            Section {
                VStack(alignment: .leading, spacing: 12) {
                    Text("How quickly reminders escalate to more aggressive levels")
                        .font(.caption)
                        .foregroundColor(.secondary)

                    // Escalation preview
                    ForEach(RoastLevel.allCases, id: \.self) { level in
                        HStack {
                            Circle()
                                .fill(levelColor(level))
                                .frame(width: 10, height: 10)

                            Text(level.displayName)

                            Spacer()

                            Text(level.toneName)
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                }

                // Girlfriend escalation info
                HStack {
                    Image(systemName: "heart.fill")
                        .foregroundColor(.pink)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Girlfriend Stuff")
                            .font(.caption)
                            .fontWeight(.medium)
                        Text("Escalates \(String(format: "%.1fx", escalationEngine.girlfriendMultiplier)) faster")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                }
            } header: {
                Label("Escalation Levels", systemImage: "flame")
            }

            // Actions
            Section {
                Button {
                    scheduler.rescheduleAllReminders()
                } label: {
                    HStack {
                        Image(systemName: "arrow.clockwise")
                        Text("Reschedule All Reminders")
                    }
                }
                .disabled(!scheduler.isAuthorized || !scheduler.remindersEnabled)

                Button(role: .destructive) {
                    scheduler.cancelAllReminders()
                } label: {
                    HStack {
                        Image(systemName: "bell.slash")
                        Text("Cancel All Reminders")
                    }
                }
                .disabled(!scheduler.isAuthorized)

                Button {
                    sendTestNotification()
                } label: {
                    HStack {
                        Image(systemName: "bell.badge")
                        Text("Send Test Notification")
                    }
                }
                .disabled(!scheduler.isAuthorized)
            } header: {
                Label("Actions", systemImage: "wrench")
            }
        }
        .formStyle(.grouped)
        .padding()
        .onAppear {
            advanceMinutes = Double(scheduler.advanceReminderMinutes)
        }
        .alert("Test Notification Sent", isPresented: $showTestNotification) {
            Button("OK") { }
        } message: {
            Text("Check your notification center. You should see a test reminder from CHICHA.")
        }
    }

    private func levelColor(_ level: RoastLevel) -> Color {
        switch level {
        case .whisper: return .blue
        case .nudge: return .orange
        case .push: return .yellow
        case .roast: return .red
        case .brutal: return .purple
        }
    }

    private func sendTestNotification() {
        let content = UNMutableNotificationContent()
        content.title = "Test Reminder from CHICHA"
        content.body = "If you can see this, notifications are working! Now get back to whatever you were avoiding."
        content.sound = scheduler.soundEnabled ? .default : nil

        let request = UNNotificationRequest(
            identifier: "test_notification_\(UUID().uuidString)",
            content: content,
            trigger: nil // Immediate
        )

        UNUserNotificationCenter.current().add(request) { error in
            if error == nil {
                DispatchQueue.main.async {
                    showTestNotification = true
                }
            }
        }
    }

    private func playVoicePreview() {
        // Play a sample voice at the currently selected minimum level
        AudioManager.shared.play(for: scheduler.voiceMinimumLevel, force: true)
    }
}

// MARK: - Calendar Settings Tab

struct CalendarSettingsTab: View {

    @ObservedObject private var calendarService = CalendarIntegration.shared
    @State private var showingRemoveConfirm = false

    var body: some View {
        Form {
            // Permission Section
            Section {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Calendar Access")
                            .font(.headline)

                        Text(calendarService.isAuthorized
                             ? "Calendar integration enabled"
                             : "Permission required to create calendar events")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }

                    Spacer()

                    if calendarService.isAuthorized {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.title2)
                            .foregroundColor(.green)
                    } else {
                        VStack(spacing: 8) {
                            Button("Enable") {
                                Task {
                                    let granted = await calendarService.requestAccess()
                                    if !granted {
                                        // Open System Preferences if not granted
                                        openCalendarPrivacySettings()
                                    }
                                }
                            }
                            .buttonStyle(.borderedProminent)

                            Button("Open Settings") {
                                openCalendarPrivacySettings()
                            }
                            .font(.caption)
                            .foregroundColor(.secondary)
                        }
                    }
                }
            } header: {
                Label("Permission", systemImage: "lock.shield")
            }

            // Calendar Selection
            if calendarService.isAuthorized {
                Section {
                    Picker("Calendar", selection: Binding(
                        get: { calendarService.selectedCalendarIdentifier ?? "" },
                        set: { calendarService.selectedCalendarIdentifier = $0.isEmpty ? nil : $0 }
                    )) {
                        Text("Default Calendar").tag("")
                        ForEach(calendarService.calendars, id: \.calendarIdentifier) { calendar in
                            HStack {
                                Circle()
                                    .fill(Color(cgColor: calendar.cgColor))
                                    .frame(width: 10, height: 10)
                                Text(calendar.title)
                            }
                            .tag(calendar.calendarIdentifier)
                        }
                    }

                    Toggle("Auto-create calendar events", isOn: $calendarService.autoCreateEvents)

                    Text("When enabled, memories with due dates will automatically be added to your calendar")
                        .font(.caption)
                        .foregroundColor(.secondary)
                } header: {
                    Label("Settings", systemImage: "gear")
                }

                // Info Section
                Section {
                    HStack {
                        Image(systemName: "info.circle")
                            .foregroundColor(.blue)
                        Text("Calendar events created by CHICHA include:")
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Label("📌 Pin emoji prefix for easy identification", systemImage: "checkmark")
                        Label("30-minute reminder alert", systemImage: "checkmark")
                        Label("Category and context in notes", systemImage: "checkmark")
                        Label("Link back to CHICHA", systemImage: "checkmark")
                    }
                    .font(.caption)
                    .foregroundColor(.secondary)
                } header: {
                    Label("Features", systemImage: "star")
                }

                // Actions
                Section {
                    Button(role: .destructive) {
                        showingRemoveConfirm = true
                    } label: {
                        HStack {
                            Image(systemName: "trash")
                            Text("Remove All CHICHA Events")
                        }
                    }
                } header: {
                    Label("Actions", systemImage: "wrench")
                }
            }
        }
        .formStyle(.grouped)
        .padding()
        .alert("Remove All Events?", isPresented: $showingRemoveConfirm) {
            Button("Cancel", role: .cancel) { }
            Button("Remove", role: .destructive) {
                calendarService.removeAllChichaEvents()
            }
        } message: {
            Text("This will remove all calendar events created by CHICHA. This cannot be undone.")
        }
    }

    private func openCalendarPrivacySettings() {
        // Open System Preferences > Privacy & Security > Calendars
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") {
            NSWorkspace.shared.open(url)
        }
    }
}

// MARK: - About Tab

struct AboutTab: View {
    var body: some View {
        VStack(spacing: 20) {
            Spacer()

            // App Icon
            Circle()
                .fill(Color.blue)
                .frame(width: 80, height: 80)
                .overlay(
                    Image(systemName: "face.smiling")
                        .font(.system(size: 40, weight: .semibold))
                        .foregroundColor(.white)
                )
                .shadow(color: .blue.opacity(0.3), radius: 10)

            VStack(spacing: 6) {
                Text("CHICHA")
                    .font(.system(size: 28, weight: .bold, design: .rounded))

                Text("The sarcastic AI assistant that\nremembers everything you forget")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
            }

            Spacer()

            VStack(spacing: 4) {
                Text("Version 1.0.0")
                    .font(.caption)
                    .foregroundColor(.secondary)

                Text("Made with care by SyntaxSarcasm")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }
}

#Preview {
    SettingsView()
        .environmentObject(MemoryService.shared)
        .environmentObject(AudioManager.shared)
}
