//
//  ContentAnalyzer.swift
//  ChiCha
//
//  Analyzes extracted screen text using Claude to detect
//  promises, commitments, deadlines, and other memorable content.
//

import Foundation
import Combine

/// Represents detected content from screen analysis
struct DetectedContent: Identifiable, Codable {
    let id: UUID
    let type: DetectedContentType
    let content: String
    let suggestedCategory: MemoryCategory
    let suggestedDueDate: Date?
    let suggestedDueTime: Date?
    let confidence: Double
    let sourceApp: String?
    let sourceContext: String?
    let detectedAt: Date

    init(
        id: UUID = UUID(),
        type: DetectedContentType,
        content: String,
        suggestedCategory: MemoryCategory,
        suggestedDueDate: Date? = nil,
        suggestedDueTime: Date? = nil,
        confidence: Double,
        sourceApp: String? = nil,
        sourceContext: String? = nil,
        detectedAt: Date = Date()
    ) {
        self.id = id
        self.type = type
        self.content = content
        self.suggestedCategory = suggestedCategory
        self.suggestedDueDate = suggestedDueDate
        self.suggestedDueTime = suggestedDueTime
        self.confidence = confidence
        self.sourceApp = sourceApp
        self.sourceContext = sourceContext
        self.detectedAt = detectedAt
    }
}

/// Types of content that can be detected
enum DetectedContentType: String, Codable, CaseIterable {
    case promise = "promise"
    case deadline = "deadline"
    case meeting = "meeting"
    case reminder = "reminder"
    case importantDate = "important_date"
    case task = "task"
    case commitment = "commitment"

    var displayName: String {
        switch self {
        case .promise: return "Promise"
        case .deadline: return "Deadline"
        case .meeting: return "Meeting"
        case .reminder: return "Reminder"
        case .importantDate: return "Important Date"
        case .task: return "Task"
        case .commitment: return "Commitment"
        }
    }

    var icon: String {
        switch self {
        case .promise: return "heart.text.square"
        case .deadline: return "exclamationmark.triangle"
        case .meeting: return "person.2"
        case .reminder: return "bell"
        case .importantDate: return "calendar.badge.exclamationmark"
        case .task: return "checklist"
        case .commitment: return "handshake"
        }
    }
}

/// Service for analyzing extracted text content
final class ContentAnalyzer: ObservableObject {

    // MARK: - Singleton

    static let shared = ContentAnalyzer()

    // MARK: - Published Properties

    @Published private(set) var isAnalyzing: Bool = false
    @Published private(set) var pendingDetections: [DetectedContent] = []
    @Published private(set) var lastAnalysis: Date?

    // MARK: - Configuration

    /// Minimum confidence to show detection to user (0.0 - 1.0)
    var minimumConfidence: Double = 0.6

    /// Enable Claude-powered analysis (uses API)
    var useClaudeAnalysis: Bool = true

    // MARK: - Private Properties

    private let claudeService = ClaudeService.shared
    private let ocrService = OCRService.shared
    private var cancellables = Set<AnyCancellable>()

    // MARK: - Initialization

    private init() {
        setupNotifications()
    }

    // MARK: - Setup

    private func setupNotifications() {
        NotificationCenter.default.publisher(for: .screenCaptured)
            .compactMap { $0.userInfo?["frame"] as? CapturedFrame }
            .sink { [weak self] frame in
                Task {
                    await self?.processFrame(frame)
                }
            }
            .store(in: &cancellables)
    }

    // MARK: - Analysis

    /// Process a captured frame for content
    func processFrame(_ frame: CapturedFrame) async {
        await MainActor.run { isAnalyzing = true }

        defer {
            Task { @MainActor in
                isAnalyzing = false
                lastAnalysis = Date()
            }
        }

        do {
            // Extract text from frame
            let ocrResult = try await ocrService.extractText(from: frame)

            // Skip if no meaningful text
            guard !ocrResult.fullText.isEmpty,
                  ocrResult.extractedTexts.count > 3 else { return }

            // Quick local pattern check first
            let hasDatePattern = ocrService.containsDatePattern(in: ocrResult.fullText)
            let hasCommitmentPattern = ocrService.containsCommitmentPattern(in: ocrResult.fullText)

            // Skip if no relevant patterns detected locally
            guard hasDatePattern || hasCommitmentPattern else { return }

            // Analyze with Claude if enabled
            if useClaudeAnalysis && KeychainService.shared.hasClaudeAPIKey {
                let detections = try await analyzeWithClaude(
                    text: ocrResult.fullText,
                    sourceApp: frame.activeAppName,
                    sourceContext: frame.activeWindowTitle
                )

                // Add high-confidence detections
                await MainActor.run {
                    for detection in detections where detection.confidence >= minimumConfidence {
                        // Avoid duplicates (same content within 5 minutes)
                        let isDuplicate = pendingDetections.contains { existing in
                            existing.content.lowercased() == detection.content.lowercased() &&
                            abs(existing.detectedAt.timeIntervalSince(detection.detectedAt)) < 300
                        }

                        if !isDuplicate {
                            pendingDetections.append(detection)
                            notifyDetection(detection)
                        }
                    }
                }
            } else {
                // Fallback to local analysis
                let detections = analyzeLocally(
                    text: ocrResult.fullText,
                    sourceApp: frame.activeAppName,
                    sourceContext: frame.activeWindowTitle
                )

                await MainActor.run {
                    for detection in detections where detection.confidence >= minimumConfidence {
                        let isDuplicate = pendingDetections.contains { existing in
                            existing.content.lowercased() == detection.content.lowercased()
                        }

                        if !isDuplicate {
                            pendingDetections.append(detection)
                            notifyDetection(detection)
                        }
                    }
                }
            }
        } catch {
            print("ContentAnalyzer: Error processing frame - \(error)")
        }
    }

    /// Analyze text using Claude
    private func analyzeWithClaude(
        text: String,
        sourceApp: String?,
        sourceContext: String?
    ) async throws -> [DetectedContent] {
        let systemPrompt = """
        You are analyzing screen content to detect promises, commitments, deadlines, and reminders.

        Extract any actionable items from the text. For each item found, provide:
        1. type: promise, deadline, meeting, reminder, important_date, task, or commitment
        2. content: A concise summary of what needs to be remembered (max 100 chars)
        3. category: girlfriend_stuff, work_meetings, promises, important_dates, or random_misc
        4. due_date: ISO 8601 date if mentioned (YYYY-MM-DD)
        5. due_time: Time if mentioned (HH:mm)
        6. confidence: 0.0 to 1.0 how confident you are this is a real commitment

        Only extract items that are clearly commitments, tasks, or things to remember.
        Ignore general text, UI elements, or menu items.

        Respond in JSON format:
        {
          "detections": [
            {
              "type": "meeting",
              "content": "Team standup with marketing",
              "category": "work_meetings",
              "due_date": "2024-12-15",
              "due_time": "10:00",
              "confidence": 0.85
            }
          ]
        }

        If no actionable items found, return: {"detections": []}
        """

        let userMessage = """
        Source App: \(sourceApp ?? "Unknown")
        Window: \(sourceContext ?? "Unknown")

        Screen Text:
        \(text.prefix(2000))
        """

        let response = try await claudeService.sendMessage(
            userMessage,
            systemPrompt: systemPrompt,
            conversationHistory: []
        )

        return parseClaudeResponse(response, sourceApp: sourceApp, sourceContext: sourceContext)
    }

    /// Parse Claude's JSON response
    private func parseClaudeResponse(
        _ response: String,
        sourceApp: String?,
        sourceContext: String?
    ) -> [DetectedContent] {
        // Extract JSON from response
        guard let jsonStart = response.firstIndex(of: "{"),
              let jsonEnd = response.lastIndex(of: "}") else {
            return []
        }

        let jsonString = String(response[jsonStart...jsonEnd])

        guard let data = jsonString.data(using: .utf8) else { return [] }

        do {
            let parsed = try JSONDecoder().decode(ClaudeDetectionResponse.self, from: data)

            return parsed.detections.compactMap { detection -> DetectedContent? in
                guard let type = DetectedContentType(rawValue: detection.type) else { return nil }

                let category = MemoryCategory.fromString(detection.category) ?? .randomMisc

                var dueDate: Date?
                if let dateStr = detection.due_date {
                    let formatter = ISO8601DateFormatter()
                    formatter.formatOptions = [.withFullDate]
                    dueDate = formatter.date(from: dateStr)
                }

                var dueTime: Date?
                if let timeStr = detection.due_time {
                    let formatter = DateFormatter()
                    formatter.dateFormat = "HH:mm"
                    dueTime = formatter.date(from: timeStr)
                }

                return DetectedContent(
                    type: type,
                    content: detection.content,
                    suggestedCategory: category,
                    suggestedDueDate: dueDate,
                    suggestedDueTime: dueTime,
                    confidence: detection.confidence,
                    sourceApp: sourceApp,
                    sourceContext: sourceContext
                )
            }
        } catch {
            print("ContentAnalyzer: Failed to parse Claude response - \(error)")
            return []
        }
    }

    /// Local analysis without Claude (pattern-based)
    private func analyzeLocally(
        text: String,
        sourceApp: String?,
        sourceContext: String?
    ) -> [DetectedContent] {
        var detections: [DetectedContent] = []

        let lines = text.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { $0.count > 10 && $0.count < 200 }

        for line in lines {
            let lowercased = line.lowercased()

            // Check for meeting patterns
            if lowercased.contains("meeting") || lowercased.contains("call with") {
                if ocrService.containsDatePattern(in: line) {
                    detections.append(DetectedContent(
                        type: .meeting,
                        content: line.prefix(100).description,
                        suggestedCategory: .workMeetings,
                        confidence: 0.7,
                        sourceApp: sourceApp,
                        sourceContext: sourceContext
                    ))
                }
            }

            // Check for deadline patterns
            if lowercased.contains("deadline") || lowercased.contains("due by") || lowercased.contains("due date") {
                detections.append(DetectedContent(
                    type: .deadline,
                    content: line.prefix(100).description,
                    suggestedCategory: .workMeetings,
                    confidence: 0.75,
                    sourceApp: sourceApp,
                    sourceContext: sourceContext
                ))
            }

            // Check for promise patterns
            if lowercased.contains("i'll") || lowercased.contains("i will") || lowercased.contains("i promise") {
                detections.append(DetectedContent(
                    type: .promise,
                    content: line.prefix(100).description,
                    suggestedCategory: .promises,
                    confidence: 0.65,
                    sourceApp: sourceApp,
                    sourceContext: sourceContext
                ))
            }

            // Check for reminder patterns
            if lowercased.contains("remind me") || lowercased.contains("don't forget") || lowercased.contains("remember to") {
                detections.append(DetectedContent(
                    type: .reminder,
                    content: line.prefix(100).description,
                    suggestedCategory: .randomMisc,
                    confidence: 0.7,
                    sourceApp: sourceApp,
                    sourceContext: sourceContext
                ))
            }
        }

        return detections
    }

    // MARK: - Detection Management

    /// Confirm a detection and create a memory
    func confirmDetection(_ detection: DetectedContent) {
        let memoryService = MemoryService.shared

        memoryService.createMemory(
            content: detection.content,
            category: detection.suggestedCategory,
            source: .screenCapture,
            dueDate: detection.suggestedDueDate,
            dueTime: detection.suggestedDueTime,
            additionalContext: "Detected from \(detection.sourceApp ?? "screen") - \(detection.sourceContext ?? "")"
        )

        // Remove from pending
        pendingDetections.removeAll { $0.id == detection.id }
    }

    /// Dismiss a detection without saving
    func dismissDetection(_ detection: DetectedContent) {
        pendingDetections.removeAll { $0.id == detection.id }
    }

    /// Clear all pending detections
    func clearPendingDetections() {
        pendingDetections.removeAll()
    }

    // MARK: - Notifications

    private func notifyDetection(_ detection: DetectedContent) {
        NotificationCenter.default.post(
            name: .contentDetected,
            object: nil,
            userInfo: ["detection": detection]
        )
    }
}

// MARK: - Claude Response Models

private struct ClaudeDetectionResponse: Codable {
    let detections: [ClaudeDetection]
}

private struct ClaudeDetection: Codable {
    let type: String
    let content: String
    let category: String
    let due_date: String?
    let due_time: String?
    let confidence: Double
}

