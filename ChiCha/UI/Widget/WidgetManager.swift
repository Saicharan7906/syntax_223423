//
//  WidgetManager.swift
//  ChiCha
//
//  Manages the floating widget window and its state.
//  Handles positioning, visibility, and state updates.
//

import SwiftUI
import AppKit
import Combine

// Custom NSPanel subclass that can become key window
class KeyablePanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

final class WidgetManager: ObservableObject {

    // MARK: - Singleton

    static let shared = WidgetManager()

    // MARK: - Published Properties

    @Published var currentState: WidgetState = .idle
    @Published var isChatVisible: Bool = false
    @Published var widgetPosition: CGPoint = CGPoint(x: 100, y: 100)

    // MARK: - Private Properties

    private var widgetWindow: NSPanel?
    private var chatWindow: KeyablePanel?
    private var cancellables = Set<AnyCancellable>()

    // MARK: - UserDefaults Keys

    private let positionXKey = "widgetPositionX"
    private let positionYKey = "widgetPositionY"

    // MARK: - Constants

    let widgetSize: CGFloat = 72  // Increased from 60

    // MARK: - Initialization

    private init() {
        loadSavedPosition()
        setupStateObserver()
    }

    // MARK: - Window Management

    /// Show the floating widget
    func showWidget() {
        if widgetWindow == nil {
            createWidgetWindow()
        }
        widgetWindow?.orderFront(nil)
        print("[WidgetManager] Widget shown")
    }

    /// Hide the floating widget
    func hideWidget() {
        widgetWindow?.orderOut(nil)
        hideChatPanel()
        print("[WidgetManager] Widget hidden")
    }

    /// Create the widget window
    private func createWidgetWindow() {
        // Extra padding for pulse animation
        let windowSize = widgetSize + 30

        let contentView = WidgetView()
            .environmentObject(self)
            .environmentObject(MemoryService.shared)
            .environmentObject(AudioManager.shared)

        let hostingView = NSHostingView(rootView: contentView)
        hostingView.frame = NSRect(x: 0, y: 0, width: windowSize, height: windowSize)

        let panel = NSPanel(
            contentRect: NSRect(x: widgetPosition.x, y: widgetPosition.y, width: windowSize, height: windowSize),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        panel.contentView = hostingView
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isMovableByWindowBackground = true
        panel.hidesOnDeactivate = false
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true

        // Track window movement to save position
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(windowDidMove(_:)),
            name: NSWindow.didMoveNotification,
            object: panel
        )

        widgetWindow = panel
        print("[WidgetManager] Widget window created")
    }

    @objc private func windowDidMove(_ notification: Notification) {
        guard let window = notification.object as? NSWindow else { return }
        widgetPosition = CGPoint(x: window.frame.origin.x, y: window.frame.origin.y)
        savePosition()
    }

    // MARK: - Chat Panel Management

    /// Toggle chat panel visibility
    func toggleChatPanel() {
        if isChatVisible {
            hideChatPanel()
        } else {
            showChatPanel()
        }
    }

    /// Show the chat panel
    func showChatPanel() {
        if chatWindow == nil {
            createChatWindow()
        }

        // Position chat panel relative to widget
        positionChatPanel()

        // Animate in
        chatWindow?.alphaValue = 0
        chatWindow?.orderFront(nil)

        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.25
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            chatWindow?.animator().alphaValue = 1
        } completionHandler: { [weak self] in
            // Make key window AFTER animation for keyboard input
            self?.chatWindow?.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
        }

        isChatVisible = true
        print("[WidgetManager] Chat panel shown")
    }

    /// Hide the chat panel
    func hideChatPanel() {
        guard isChatVisible else { return }

        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.15
            context.timingFunction = CAMediaTimingFunction(name: .easeIn)
            chatWindow?.animator().alphaValue = 0
        } completionHandler: { [weak self] in
            self?.chatWindow?.orderOut(nil)
            self?.isChatVisible = false
        }
        print("[WidgetManager] Chat panel hidden")
    }

    /// Create the chat panel window
    private func createChatWindow() {
        let chatView = ChatPanelView()
            .environmentObject(self)
            .environmentObject(MemoryService.shared)
            .environmentObject(AudioManager.shared)
            .environment(\.managedObjectContext, PersistenceController.shared.viewContext)

        let hostingView = NSHostingView(rootView: chatView)

        let chatWidth: CGFloat = 380
        let chatHeight: CGFloat = 520

        // Use KeyablePanel that can become key window
        let panel = KeyablePanel(
            contentRect: NSRect(x: 0, y: 0, width: chatWidth, height: chatHeight),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )

        panel.contentView = hostingView
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.hidesOnDeactivate = false
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.isMovable = true
        panel.isMovableByWindowBackground = true

        chatWindow = panel
        print("[WidgetManager] Chat window created")
    }

    /// Position chat panel relative to widget
    private func positionChatPanel() {
        guard let chatWindow = chatWindow else { return }

        let chatWidth: CGFloat = 380
        let chatHeight: CGFloat = 520
        let padding: CGFloat = 16

        // Get screen bounds
        guard let screen = NSScreen.main else { return }
        let screenFrame = screen.visibleFrame

        // Calculate position (prefer to the left of widget)
        var chatX = widgetPosition.x - chatWidth - padding
        var chatY = widgetPosition.y + widgetSize / 2 - chatHeight / 2

        // Adjust if off-screen (left) - move to right side of widget
        if chatX < screenFrame.minX {
            chatX = widgetPosition.x + widgetSize + padding
        }

        // Adjust if off-screen (right)
        if chatX + chatWidth > screenFrame.maxX {
            chatX = screenFrame.maxX - chatWidth - padding
        }

        // Adjust if off-screen (bottom)
        if chatY < screenFrame.minY {
            chatY = screenFrame.minY + padding
        }

        // Adjust if off-screen (top)
        if chatY + chatHeight > screenFrame.maxY {
            chatY = screenFrame.maxY - chatHeight - padding
        }

        chatWindow.setFrameOrigin(NSPoint(x: chatX, y: chatY))
    }

    // MARK: - Position Persistence

    private func loadSavedPosition() {
        let defaults = UserDefaults.standard

        if defaults.object(forKey: positionXKey) != nil {
            let x = defaults.double(forKey: positionXKey)
            let y = defaults.double(forKey: positionYKey)
            widgetPosition = CGPoint(x: x, y: y)
        } else {
            // Default position: bottom-right corner
            if let screen = NSScreen.main {
                let screenFrame = screen.visibleFrame
                widgetPosition = CGPoint(
                    x: screenFrame.maxX - widgetSize - 30,
                    y: screenFrame.minY + 30
                )
            }
        }
        print("[WidgetManager] Loaded position: \(widgetPosition)")
    }

    private func savePosition() {
        let defaults = UserDefaults.standard
        defaults.set(widgetPosition.x, forKey: positionXKey)
        defaults.set(widgetPosition.y, forKey: positionYKey)
    }

    // MARK: - State Management

    private func setupStateObserver() {
        // Observe memory service for state changes
        MemoryService.shared.$overdueCount
            .combineLatest(MemoryService.shared.$pendingCount)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] overdue, pending in
                self?.updateState(overdue: overdue, pending: pending)
            }
            .store(in: &cancellables)
    }

    private func updateState(overdue: Int, pending: Int) {
        if overdue > 0 {
            currentState = .missed
        } else if pending > 0 {
            // Check if any are urgent (due within 1 hour)
            let urgentMemories = MemoryService.shared.fetchMemoriesDue(within: 1)
            if !urgentMemories.isEmpty {
                currentState = .urgent
            } else {
                currentState = .pending
            }
        } else {
            currentState = .idle
        }
    }

    /// Manually set state (for watching mode, etc.)
    func setState(_ state: WidgetState) {
        currentState = state
    }
}
