//
//  ChiChaApp.swift
//  ChiCha
//
//  The main entry point for CHICHA - your sarcastic AI assistant.
//  Configures the app for menu bar presence and floating window capability.
//

import SwiftUI

@main
struct ChiChaApp: App {

    // MARK: - Core Services

    /// Persistence controller for Core Data
    private let persistenceController = PersistenceController.shared

    /// Memory service for CRUD operations
    @StateObject private var memoryService = MemoryService.shared

    /// Audio manager for voice playback
    @StateObject private var audioManager = AudioManager.shared

    /// Widget manager for floating widget
    @StateObject private var widgetManager = WidgetManager.shared

    // MARK: - App Delegate

    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    // MARK: - Body

    var body: some Scene {
        // Main window (can be opened from Settings or context menu)
        WindowGroup("ChiCha") {
            ContentView()
                .environment(\.managedObjectContext, persistenceController.viewContext)
                .environmentObject(memoryService)
                .environmentObject(audioManager)
        }
        .defaultSize(width: 800, height: 600)
        .commands {
            CommandGroup(replacing: .newItem) { }  // Remove "New Window" option
        }

        // Settings window
        Settings {
            SettingsView()
                .environmentObject(memoryService)
                .environmentObject(audioManager)
        }
    }
}

// MARK: - App Delegate

/// Handles app lifecycle events and menu bar integration
class AppDelegate: NSObject, NSApplicationDelegate {

    // MARK: - Properties

    private var statusItem: NSStatusItem?
    private var mainWindowController: NSWindowController?

    // MARK: - Lifecycle

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Load audio catalog on launch
        AudioManager.shared.loadAudioCatalog()

        // Process any recurring memories that need renewal
        MemoryService.shared.processRecurringMemories()

        // Perform cleanup of old memories
        let cleanedUp = MemoryService.shared.performCleanup()
        if cleanedUp > 0 {
            print("[ChiCha] Cleaned up \(cleanedUp) old memories")
        }

        // Initialize reminder scheduler and reschedule all reminders
        setupReminders()

        // Setup menu bar item
        setupMenuBarItem()

        // Show the floating widget
        WidgetManager.shared.showWidget()

        // Listen for open main window notification
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleOpenMainWindow),
            name: .openMainWindow,
            object: nil
        )

        // Listen for open settings notification
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleOpenSettings),
            name: .openSettingsWindow,
            object: nil
        )

        // Close initial window (we want widget-first experience)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            self.closeInitialWindows()
        }

        print("[ChiCha] App launched successfully")
        print("[ChiCha] Total memories: \(MemoryService.shared.memoriesCount)")
        print("[ChiCha] Pending reminders: \(MemoryService.shared.pendingCount)")
        print("[ChiCha] Audio files loaded: \(AudioManager.shared.totalFileCount)")
        print("[ChiCha] Reminder notifications: \(ReminderScheduler.shared.pendingNotificationCount)")
    }

    // MARK: - Reminder Setup

    private func setupReminders() {
        let scheduler = ReminderScheduler.shared

        // Check if we have notification permission
        scheduler.checkAuthorizationStatus()

        // Request authorization if not already granted
        if !scheduler.isAuthorized {
            Task {
                let granted = await scheduler.requestAuthorization()
                if granted {
                    print("[ChiCha] Notification permission granted")
                } else {
                    print("[ChiCha] Notification permission denied")
                }
            }
        }

        // Reschedule all reminders on app launch (handles app restart)
        scheduler.rescheduleAllReminders()
        print("[ChiCha] Reminders rescheduled on launch")

        // Initialize missed reminder handler
        _ = MissedReminderHandler.shared
        print("[ChiCha] Missed reminder handler initialized")

        // Initialize urgent alert manager
        _ = UrgentAlertManager.shared
        print("[ChiCha] Urgent alert manager initialized")

        // Initialize calendar integration
        CalendarIntegration.shared.checkAuthorizationStatus()
        print("[ChiCha] Calendar integration initialized")
    }

    func applicationWillTerminate(_ notification: Notification) {
        // Save any pending changes
        PersistenceController.shared.save()
        print("[ChiCha] App terminating, data saved")
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        // Keep app running even when windows are closed
        return false
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        // Show widget when clicking dock icon (if visible)
        WidgetManager.shared.showWidget()
        return true
    }

    // MARK: - Window Management

    private func closeInitialWindows() {
        for window in NSApplication.shared.windows {
            // Keep panel windows (widget, chat) and settings
            if window is NSPanel { continue }
            if window.title == "Settings" { continue }

            // Close the main ContentView window
            if window.title == "ChiCha" || window.title.isEmpty {
                window.close()
            }
        }
    }

    @objc private func handleOpenMainWindow() {
        // Find or create the main window
        if let existingWindow = NSApplication.shared.windows.first(where: {
            $0.title == "ChiCha" && !($0 is NSPanel)
        }) {
            existingWindow.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
        } else {
            // Create new window directly using SwiftUI hosting
            let contentView = ContentView()
                .environment(\.managedObjectContext, PersistenceController.shared.viewContext)
                .environmentObject(MemoryService.shared)
                .environmentObject(AudioManager.shared)

            let hostingController = NSHostingController(rootView: contentView)

            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 800, height: 600),
                styleMask: [.titled, .closable, .miniaturizable, .resizable],
                backing: .buffered,
                defer: false
            )

            window.contentViewController = hostingController
            window.title = "ChiCha"
            window.center()
            window.setFrameAutosaveName("ChiChaMainWindow")

            // Store reference to prevent deallocation
            mainWindowController = NSWindowController(window: window)
            mainWindowController?.showWindow(nil)

            NSApp.activate(ignoringOtherApps: true)
        }
    }

    // MARK: - Menu Bar

    private func setupMenuBarItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)

        if let button = statusItem?.button {
            button.image = NSImage(systemSymbolName: "face.smiling", accessibilityDescription: "ChiCha")
        }

        // Create menu
        let menu = NSMenu()

        menu.addItem(NSMenuItem(title: "Show Widget", action: #selector(showWidget), keyEquivalent: "w"))
        menu.addItem(NSMenuItem(title: "Open Chat", action: #selector(openChat), keyEquivalent: "c"))
        menu.addItem(NSMenuItem.separator())
        menu.addItem(NSMenuItem(title: "Open Full App", action: #selector(openFullApp), keyEquivalent: "o"))
        menu.addItem(NSMenuItem(title: "Settings...", action: #selector(openSettings), keyEquivalent: ","))
        menu.addItem(NSMenuItem.separator())
        menu.addItem(NSMenuItem(title: "Quit ChiCha", action: #selector(quitApp), keyEquivalent: "q"))

        statusItem?.menu = menu
    }

    @objc private func showWidget() {
        WidgetManager.shared.showWidget()
    }

    @objc private func openChat() {
        WidgetManager.shared.showChatPanel()
    }

    @objc private func openFullApp() {
        handleOpenMainWindow()
    }

    @objc private func handleOpenSettings() {
        openSettings()
    }

    @objc private func openSettings() {
        // For macOS 13+, use the environment-based approach
        if #available(macOS 13.0, *) {
            // Try the new Settings action
            NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil)
            NSApp.activate(ignoringOtherApps: true)

            // Give it a moment, then check if it worked
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
                // If no settings window appeared, create one manually
                let hasSettingsWindow = NSApplication.shared.windows.contains {
                    $0.title == "Settings" || $0.identifier?.rawValue.contains("settings") == true
                }
                if !hasSettingsWindow {
                    self?.createSettingsWindow()
                }
            }
            return
        }

        // Fallback for older macOS
        if NSApp.sendAction(Selector(("showPreferencesWindow:")), to: nil, from: nil) {
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        // Final fallback: Create settings window directly
        createSettingsWindow()
    }

    private var settingsWindowController: NSWindowController?

    private func createSettingsWindow() {
        // Check if settings window already exists
        if let existingWindow = NSApplication.shared.windows.first(where: {
            $0.title == "Settings" || $0.title == "ChiCha Settings"
        }) {
            existingWindow.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let settingsView = SettingsView()
            .environmentObject(MemoryService.shared)
            .environmentObject(AudioManager.shared)

        let hostingController = NSHostingController(rootView: settingsView)

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 500, height: 450),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )

        window.contentViewController = hostingController
        window.title = "ChiCha Settings"
        window.center()

        settingsWindowController = NSWindowController(window: window)
        settingsWindowController?.showWindow(nil)

        NSApp.activate(ignoringOtherApps: true)
    }

    @objc private func quitApp() {
        NSApplication.shared.terminate(nil)
    }
}

// MARK: - Global Hotkey (Cmd + Shift + C)

extension AppDelegate {

    func applicationDidBecomeActive(_ notification: Notification) {
        // Register global hotkey
        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            // Cmd + Shift + C
            if event.modifierFlags.contains([.command, .shift]) && event.keyCode == 8 {
                WidgetManager.shared.toggleChatPanel()
                return nil
            }
            return event
        }
    }
}
