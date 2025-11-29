//
//  ScreenCaptureService.swift
//  ChiCha
//
//  Handles periodic screen capture using ScreenCaptureKit.
//  Requires screen recording permission from the user.
//

import Foundation
import AppKit
import ScreenCaptureKit
import Combine
import CoreGraphics

/// Represents a captured screen frame with metadata
struct CapturedFrame {
    let id: UUID
    let image: NSImage
    let timestamp: Date
    let activeAppName: String?
    let activeWindowTitle: String?
}

/// Screen capture service for monitoring screen content
final class ScreenCaptureService: NSObject, ObservableObject {

    // MARK: - Singleton

    static let shared = ScreenCaptureService()

    // MARK: - Published Properties

    @Published private(set) var isCapturing: Bool = false
    @Published private(set) var hasPermission: Bool = false
    @Published private(set) var lastCaptureTime: Date?
    @Published private(set) var capturedFrames: [CapturedFrame] = []

    // MARK: - Configuration

    /// Capture interval in seconds (default: 30 seconds)
    var captureInterval: TimeInterval = 30.0

    /// Maximum frames to keep in memory
    var maxFrameBuffer: Int = 5

    /// Apps to exclude from capture
    @Published var blacklistedApps: Set<String> = []

    // MARK: - Private Properties

    private var captureTimer: Timer?
    private var cancellables = Set<AnyCancellable>()
    private var streamOutput: CaptureStreamOutput?
    private var captureStream: SCStream?
    private var availableContent: SCShareableContent?

    // MARK: - Initialization

    override private init() {
        super.init()
        loadBlacklistedApps()
        checkPermission()
    }

    // MARK: - Permission Handling

    /// Check if screen recording permission is granted
    func checkPermission() {
        // CGPreflightScreenCaptureAccess returns true if permission is granted
        hasPermission = CGPreflightScreenCaptureAccess()
    }

    /// Request screen recording permission
    func requestPermission() {
        // CGRequestScreenCaptureAccess prompts the user and returns immediately
        // The actual result is async - user needs to grant in System Settings
        let _ = CGRequestScreenCaptureAccess()

        // Check again after a short delay
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
            self?.checkPermission()
        }
    }

    // MARK: - Capture Control

    /// Start periodic screen capture
    func startCapturing() {
        guard hasPermission else {
            print("ScreenCaptureService: No permission to capture")
            requestPermission()
            return
        }

        guard !isCapturing else { return }

        isCapturing = true

        // Initial capture
        captureScreen()

        // Start periodic timer
        captureTimer = Timer.scheduledTimer(withTimeInterval: captureInterval, repeats: true) { [weak self] _ in
            self?.captureScreen()
        }
    }

    /// Stop screen capture
    func stopCapturing() {
        captureTimer?.invalidate()
        captureTimer = nil
        isCapturing = false
    }

    /// Pause capture temporarily
    func pauseCapturing() {
        captureTimer?.invalidate()
        captureTimer = nil
        isCapturing = false
    }

    /// Resume capture
    func resumeCapturing() {
        guard hasPermission else { return }
        startCapturing()
    }

    // MARK: - Screen Capture

    /// Capture the current screen using ScreenCaptureKit
    private func captureScreen() {
        // Get the active application info
        let activeApp = NSWorkspace.shared.frontmostApplication
        let activeAppName = activeApp?.localizedName ?? "Unknown"

        // Check if app is blacklisted
        if blacklistedApps.contains(activeAppName) {
            print("ScreenCaptureService: Skipping blacklisted app: \(activeAppName)")
            return
        }

        // Get active window title using Accessibility API
        let windowTitle = getActiveWindowTitle()

        // Capture using ScreenCaptureKit
        Task {
            do {
                let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)

                guard let display = content.displays.first else {
                    print("ScreenCaptureService: No display found")
                    return
                }

                // Create filter for the main display
                let filter = SCContentFilter(display: display, excludingWindows: [])

                // Configure stream
                let configuration = SCStreamConfiguration()
                configuration.width = Int(display.width)
                configuration.height = Int(display.height)
                configuration.minimumFrameInterval = CMTime(value: 1, timescale: 1)
                configuration.queueDepth = 1

                // Take a single screenshot
                let cgImage = try await SCScreenshotManager.captureImage(
                    contentFilter: filter,
                    configuration: configuration
                )

                // Convert to NSImage
                let size = NSSize(width: CGFloat(cgImage.width), height: CGFloat(cgImage.height))
                let nsImage = NSImage(cgImage: cgImage, size: size)

                // Create captured frame
                let frame = CapturedFrame(
                    id: UUID(),
                    image: nsImage,
                    timestamp: Date(),
                    activeAppName: activeAppName,
                    activeWindowTitle: windowTitle
                )

                // Add to buffer (maintain max size)
                await MainActor.run { [weak self] in
                    guard let self = self else { return }

                    self.capturedFrames.append(frame)

                    // Remove oldest if exceeding buffer
                    while self.capturedFrames.count > self.maxFrameBuffer {
                        self.capturedFrames.removeFirst()
                    }

                    self.lastCaptureTime = frame.timestamp
                }

                // Notify observers
                NotificationCenter.default.post(
                    name: .screenCaptured,
                    object: nil,
                    userInfo: ["frame": frame]
                )

            } catch {
                print("ScreenCaptureService: Failed to capture screen - \(error)")
            }
        }
    }

    /// Get the title of the active window using Accessibility API
    private func getActiveWindowTitle() -> String? {
        guard let app = NSWorkspace.shared.frontmostApplication else { return nil }

        let appElement = AXUIElementCreateApplication(app.processIdentifier)

        var focusedWindow: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(
            appElement,
            kAXFocusedWindowAttribute as CFString,
            &focusedWindow
        )

        guard result == .success,
              let window = focusedWindow else { return nil }

        var title: CFTypeRef?
        let titleResult = AXUIElementCopyAttributeValue(
            window as! AXUIElement,
            kAXTitleAttribute as CFString,
            &title
        )

        guard titleResult == .success,
              let windowTitle = title as? String else { return nil }

        return windowTitle
    }

    // MARK: - Blacklist Management

    /// Add an app to the blacklist
    func blacklistApp(_ appName: String) {
        blacklistedApps.insert(appName)
        saveBlacklistedApps()
    }

    /// Remove an app from the blacklist
    func unblacklistApp(_ appName: String) {
        blacklistedApps.remove(appName)
        saveBlacklistedApps()
    }

    /// Check if an app is blacklisted
    func isBlacklisted(_ appName: String) -> Bool {
        blacklistedApps.contains(appName)
    }

    /// Get list of currently running applications
    func getRunningApps() -> [String] {
        NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular }
            .compactMap { $0.localizedName }
            .sorted()
    }

    // MARK: - Persistence

    private let blacklistKey = "chicha.screenCapture.blacklistedApps"

    private func loadBlacklistedApps() {
        if let saved = UserDefaults.standard.stringArray(forKey: blacklistKey) {
            blacklistedApps = Set(saved)
        } else {
            // Default blacklisted apps (privacy-sensitive)
            blacklistedApps = [
                "1Password",
                "Keychain Access",
                "System Preferences",
                "System Settings",
                "Terminal",
                "iTerm",
                "Passwords"
            ]
            saveBlacklistedApps()
        }
    }

    private func saveBlacklistedApps() {
        UserDefaults.standard.set(Array(blacklistedApps), forKey: blacklistKey)
    }

    // MARK: - Cleanup

    /// Clear all captured frames from memory
    func clearFrameBuffer() {
        capturedFrames.removeAll()
    }

    /// Get the most recent frame
    var latestFrame: CapturedFrame? {
        capturedFrames.last
    }
}

// MARK: - Capture Stream Output

private class CaptureStreamOutput: NSObject, SCStreamOutput {
    var capturedImage: CGImage?
    var continuation: CheckedContinuation<CGImage?, Never>?

    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .screen else { return }

        guard let imageBuffer = sampleBuffer.imageBuffer else { return }

        let ciImage = CIImage(cvPixelBuffer: imageBuffer)
        let context = CIContext()

        if let cgImage = context.createCGImage(ciImage, from: ciImage.extent) {
            capturedImage = cgImage
            continuation?.resume(returning: cgImage)
            continuation = nil
        }
    }
}

// MARK: - Notification Names

extension Notification.Name {
    static let screenCaptured = Notification.Name("com.chicha.screenCaptured")
    static let contentDetected = Notification.Name("com.chicha.contentDetected")
}
