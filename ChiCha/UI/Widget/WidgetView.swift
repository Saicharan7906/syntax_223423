//
//  WidgetView.swift
//  ChiCha
//
//  The floating widget that's always visible.
//  Displays current state, handles clicks, and provides context menu.
//

import SwiftUI

/// Consistent corner radius used across the app
let appCornerRadius: CGFloat = 20

struct WidgetView: View {

    @EnvironmentObject var widgetManager: WidgetManager
    @EnvironmentObject var memoryService: MemoryService
    @ObservedObject private var contentAnalyzer = ContentAnalyzer.shared
    @ObservedObject private var screenCaptureService = ScreenCaptureService.shared

    @State private var isHovering = false
    @State private var isPulsing = false
    @State private var isPressed = false

    var body: some View {
        ZStack {
            // Main rounded square - solid color
            RoundedRectangle(cornerRadius: appCornerRadius)
                .fill(widgetManager.currentState.color)
                .shadow(color: widgetManager.currentState.color.opacity(0.4), radius: isPulsing ? 12 : 6, x: 0, y: 2)

            // Pulse ring for animated states
            if widgetManager.currentState.shouldPulse {
                RoundedRectangle(cornerRadius: appCornerRadius + 4)
                    .stroke(widgetManager.currentState.color.opacity(0.6), lineWidth: 2)
                    .scaleEffect(isPulsing ? 1.3 : 1.0)
                    .opacity(isPulsing ? 0 : 0.8)
            }

            // Screen watching indicator
            if screenCaptureService.isCapturing {
                RoundedRectangle(cornerRadius: appCornerRadius + 6)
                    .stroke(Color.green.opacity(0.4), lineWidth: 1)
                    .scaleEffect(1.1)
            }

            // Icon
            Image(systemName: widgetManager.currentState.iconName)
                .font(.system(size: 26, weight: .semibold))
                .foregroundColor(.white)
                .scaleEffect(isPressed ? 0.85 : (isHovering ? 1.05 : 1.0))

            // Badge for pending count
            if memoryService.pendingCount > 0 {
                BadgeView(count: memoryService.pendingCount)
                    .offset(x: 26, y: -26)
            }

            // Detection badge
            if contentAnalyzer.pendingDetections.count > 0 {
                DetectionIndicator(count: contentAnalyzer.pendingDetections.count)
                    .offset(x: -26, y: -26)
            }
        }
        .frame(width: widgetManager.widgetSize, height: widgetManager.widgetSize)
        .scaleEffect(isPressed ? 0.92 : 1.0)
        .animation(.spring(response: 0.3, dampingFraction: 0.6), value: isPressed)
        .animation(.spring(response: 0.3, dampingFraction: 0.7), value: isHovering)
        .onHover { hovering in
            isHovering = hovering
        }
        .simultaneousGesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    if !isPressed {
                        isPressed = true
                    }
                }
                .onEnded { _ in
                    isPressed = false
                    widgetManager.toggleChatPanel()
                }
        )
        .contextMenu {
            WidgetContextMenu()
        }
        .accessibilityLabel(widgetManager.currentState.accessibilityLabel)
        .onAppear {
            startPulseAnimation()
        }
        .onChange(of: widgetManager.currentState) { _, newState in
            startPulseAnimation()
        }
    }

    private func startPulseAnimation() {
        guard widgetManager.currentState.shouldPulse else {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                isPulsing = false
            }
            return
        }

        withAnimation(
            .easeInOut(duration: widgetManager.currentState.pulseSpeed)
            .repeatForever(autoreverses: true)
        ) {
            isPulsing = true
        }
    }
}

// MARK: - Badge View

struct BadgeView: View {
    let count: Int

    var body: some View {
        Text(count > 99 ? "99+" : "\(count)")
            .font(.system(size: 11, weight: .bold, design: .rounded))
            .foregroundColor(.white)
            .frame(minWidth: 18, minHeight: 18)
            .padding(.horizontal, 4)
            .background(Color.red)
            .clipShape(Capsule())
    }
}

// MARK: - Detection Indicator

struct DetectionIndicator: View {
    let count: Int
    @State private var isAnimating = false

    var body: some View {
        ZStack {
            // Pulsing background
            Circle()
                .fill(Color.orange.opacity(0.3))
                .frame(width: 24, height: 24)
                .scaleEffect(isAnimating ? 1.3 : 1.0)
                .opacity(isAnimating ? 0 : 0.6)

            // Main circle
            Circle()
                .fill(Color.orange)
                .frame(width: 18, height: 18)

            // Count
            Image(systemName: "eye.fill")
                .font(.system(size: 9, weight: .bold))
                .foregroundColor(.white)
        }
        .shadow(color: Color.orange.opacity(0.4), radius: 4, x: 0, y: 2)
        .onAppear {
            withAnimation(.easeInOut(duration: 1.0).repeatForever(autoreverses: true)) {
                isAnimating = true
            }
        }
    }
}

// MARK: - Context Menu

struct WidgetContextMenu: View {

    @EnvironmentObject var widgetManager: WidgetManager
    @ObservedObject private var screenCaptureService = ScreenCaptureService.shared

    var body: some View {
        Group {
            Button {
                widgetManager.showChatPanel()
            } label: {
                Label("Open Chat", systemImage: "message.fill")
            }

            Divider()

            // Screen Watch toggle
            Button {
                if screenCaptureService.isCapturing {
                    screenCaptureService.stopCapturing()
                } else {
                    screenCaptureService.startCapturing()
                }
            } label: {
                Label(
                    screenCaptureService.isCapturing ? "Stop Screen Watch" : "Start Screen Watch",
                    systemImage: screenCaptureService.isCapturing ? "eye.slash" : "eye"
                )
            }

            Divider()

            Button {
                NotificationCenter.default.post(name: .openMainWindow, object: nil)
            } label: {
                Label("Open Full App", systemImage: "macwindow")
            }

            SettingsLink {
                Label("Settings", systemImage: "gear")
            }
            .keyboardShortcut(",", modifiers: .command)

            Divider()

            Menu {
                ForEach(WidgetState.allCases, id: \.self) { state in
                    Button {
                        widgetManager.setState(state)
                    } label: {
                        Label(state.rawValue.capitalized, systemImage: state.iconName)
                    }
                }
            } label: {
                Label("Debug: Set State", systemImage: "ant.fill")
            }

            Divider()

            Button {
                NSApplication.shared.terminate(nil)
            } label: {
                Label("Quit ChiCha", systemImage: "power")
            }
            .keyboardShortcut("q", modifiers: .command)
        }
    }
}

// MARK: - Notification Extension

extension Notification.Name {
    static let openMainWindow = Notification.Name("openMainWindow")
    static let openSettingsWindow = Notification.Name("openSettingsWindow")
}

// MARK: - Preview

#Preview {
    WidgetView()
        .environmentObject(WidgetManager.shared)
        .environmentObject(MemoryService.shared)
        .frame(width: 80, height: 80)
        .padding()
}
