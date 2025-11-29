//
//  EscalationEngine.swift
//  ChiCha
//
//  Calculates roast level escalation based on time, category, and user settings.
//  Generates appropriately sarcastic notification content.
//

import Foundation

/// Engine for calculating reminder escalation and generating content
final class EscalationEngine: ObservableObject {

    // MARK: - Singleton

    static let shared = EscalationEngine()

    // MARK: - Configuration

    /// Multiplier for girlfriend stuff escalation (default 1.5x faster)
    var girlfriendMultiplier: Double = 1.5

    /// Multiplier for work meetings (default 1.2x faster)
    var workMultiplier: Double = 1.2

    /// Base escalation interval in seconds (default 30 minutes)
    var baseEscalationInterval: TimeInterval = 1800

    /// Maximum number of escalation reminders after due date
    var maxEscalations: Int = 5

    // MARK: - Initialization

    private init() {
        loadSettings()
    }

    private func loadSettings() {
        if let saved = UserDefaults.standard.object(forKey: "chicha.escalation.girlfriendMultiplier") as? Double {
            girlfriendMultiplier = saved
        }
        if let saved = UserDefaults.standard.object(forKey: "chicha.escalation.workMultiplier") as? Double {
            workMultiplier = saved
        }
        if let saved = UserDefaults.standard.object(forKey: "chicha.escalation.baseInterval") as? Double {
            baseEscalationInterval = saved
        }
    }

    // MARK: - Escalation Calculation

    /// Calculate escalation intervals for reminders after due date
    /// - Parameters:
    ///   - category: Memory category (affects escalation speed)
    ///   - fromDueDate: The due date to calculate from
    /// - Returns: Array of time intervals (in seconds) after due date for escalation reminders
    func calculateEscalationIntervals(for category: MemoryCategory, fromDueDate: Date) -> [TimeInterval] {
        let multiplier = categoryMultiplier(for: category)
        var intervals: [TimeInterval] = []

        for i in 1...maxEscalations {
            // Exponential escalation: reminders get more frequent as time passes
            // 30min, 1h, 1.5h, 2h, 3h (default)
            // With multiplier, girlfriend stuff: 20min, 40min, 1h, 1.3h, 2h
            let factor = pow(1.5, Double(i - 1))
            let interval = (baseEscalationInterval * factor) / multiplier
            intervals.append(interval)
        }

        return intervals
    }

    /// Get the category multiplier (higher = faster escalation)
    func categoryMultiplier(for category: MemoryCategory) -> Double {
        switch category {
        case .girlfriendStuff:
            return girlfriendMultiplier
        case .workMeetings:
            return workMultiplier
        case .promises:
            return 1.1
        case .importantDates:
            return 1.2
        case .randomMisc:
            return 1.0
        }
    }

    /// Calculate current roast level based on time remaining and category
    func calculateRoastLevel(
        timeRemaining: TimeInterval,
        category: MemoryCategory,
        manualOverride: RoastLevel? = nil
    ) -> RoastLevel {
        // Manual override takes precedence
        if let override = manualOverride {
            return override
        }

        let multiplier = categoryMultiplier(for: category)
        let adjustedTime = timeRemaining * multiplier

        // Time thresholds (in seconds)
        // These are adjusted by the category multiplier
        if adjustedTime < 0 {
            return .brutal
        } else if adjustedTime < 3600 { // < 1 hour (adjusted)
            return .roast
        } else if adjustedTime < 21600 { // < 6 hours (adjusted)
            return .push
        } else if adjustedTime < 86400 { // < 24 hours (adjusted)
            return .nudge
        } else {
            return .whisper
        }
    }

    /// Calculate next escalation time from current level
    func nextEscalationTime(currentLevel: RoastLevel, category: MemoryCategory) -> TimeInterval? {
        guard currentLevel < .brutal else { return nil }

        let multiplier = categoryMultiplier(for: category)
        let baseInterval: TimeInterval

        switch currentLevel {
        case .whisper:
            baseInterval = 86400 // 24 hours until nudge
        case .nudge:
            baseInterval = 21600 // 6 hours until push
        case .push:
            baseInterval = 3600  // 1 hour until roast
        case .roast:
            baseInterval = 1800  // 30 min until brutal
        case .brutal:
            return nil
        }

        return baseInterval / multiplier
    }

    // MARK: - Content Generation

    /// Generate notification title based on roast level
    func generateTitle(for level: RoastLevel, category: MemoryCategory) -> String {
        switch level {
        case .whisper:
            return whisperTitles.randomElement() ?? "Hey, quick reminder..."
        case .nudge:
            return nudgeTitles.randomElement() ?? "Don't forget..."
        case .push:
            return pushTitles.randomElement() ?? "Seriously though..."
        case .roast:
            return roastTitles(for: category).randomElement() ?? "Are you kidding me?"
        case .brutal:
            return brutalTitles(for: category).randomElement() ?? "You've done it again..."
        }
    }

    /// Generate notification body with memory content
    func generateBody(for content: String, roastLevel: RoastLevel, category: MemoryCategory) -> String {
        let prefix = bodyPrefix(for: roastLevel, category: category)
        let suffix = bodySuffix(for: roastLevel, category: category)

        if roastLevel >= .roast {
            return "\(prefix)\n\"\(content)\"\n\(suffix)"
        } else {
            return "\(prefix) \(content)\(suffix.isEmpty ? "" : "\n\(suffix)")"
        }
    }

    // MARK: - Title Templates

    private let whisperTitles = [
        "Hey, quick reminder...",
        "Just a heads up",
        "Friendly reminder",
        "When you get a chance...",
        "Don't mean to bug you, but..."
    ]

    private let nudgeTitles = [
        "Don't forget about this",
        "This is coming up soon",
        "Time's ticking...",
        "Remember this?",
        "Getting closer..."
    ]

    private let pushTitles = [
        "Seriously though...",
        "This is urgent now",
        "Time to act!",
        "Don't drop the ball",
        "Last chance territory"
    ]

    private func roastTitles(for category: MemoryCategory) -> [String] {
        switch category {
        case .girlfriendStuff:
            return [
                "Your relationship status is at risk",
                "Do you WANT to be single?",
                "The couch is calling your name",
                "Flowers won't fix this one",
                "Hope you like sleeping alone"
            ]
        case .workMeetings:
            return [
                "Your career thanks you for nothing",
                "Professional? Hardly.",
                "LinkedIn updating time?",
                "Your boss is watching...",
                "Promotion? What promotion?"
            ]
        case .promises:
            return [
                "Your word means nothing now",
                "Promise breaker alert",
                "Trust issues loading...",
                "Reliability? Never heard of it",
                "People are counting on you. Were."
            ]
        default:
            return [
                "Are you even trying?",
                "I've seen glaciers move faster",
                "Classic you",
                "Why do I even bother?",
                "At this point, I'm not surprised"
            ]
        }
    }

    private func brutalTitles(for category: MemoryCategory) -> [String] {
        switch category {
        case .girlfriendStuff:
            return [
                "CONGRATULATIONS, YOU'VE FAILED",
                "Single life here we come",
                "She deserves better honestly",
                "Relationship: DESTROYED",
                "The dog will miss you"
            ]
        case .workMeetings:
            return [
                "Update your resume immediately",
                "Fired. Just... fired.",
                "HR would like a word",
                "Your desk has been cleared",
                "Unemployment office this way →"
            ]
        case .promises:
            return [
                "Your reputation is in shambles",
                "No one will ever trust you again",
                "Promise? What promise?",
                "Congratulations on being unreliable",
                "Add this to your list of failures"
            ]
        default:
            return [
                "You've officially failed",
                "I give up on you",
                "New record for disappointment",
                "Outstanding incompetence",
                "This is a new low, even for you"
            ]
        }
    }

    // MARK: - Body Templates

    private func bodyPrefix(for level: RoastLevel, category: MemoryCategory) -> String {
        switch level {
        case .whisper:
            return "You have something coming up:"
        case .nudge:
            return "This needs your attention soon:"
        case .push:
            return "You need to handle this NOW:"
        case .roast:
            if category == .girlfriendStuff {
                return "She's waiting and you're forgetting:"
            }
            return "What is wrong with you? You're about to miss:"
        case .brutal:
            if category == .girlfriendStuff {
                return "You absolute disaster. You MISSED:"
            }
            return "You've done it. You actually missed:"
        }
    }

    private func bodySuffix(for level: RoastLevel, category: MemoryCategory) -> String {
        switch level {
        case .whisper:
            return ""
        case .nudge:
            return "Better get on that."
        case .push:
            return "Tick. Tock."
        case .roast:
            if category == .girlfriendStuff {
                return "Good luck with the fallout."
            }
            return "Don't say I didn't warn you."
        case .brutal:
            if category == .girlfriendStuff {
                return "Start shopping for apology gifts."
            }
            return "I hope the consequences were worth it."
        }
    }

    // MARK: - Progress Tracking

    /// Track how many times a memory has been escalated
    func recordEscalation(for memoryId: UUID, toLevel: RoastLevel) {
        let key = "chicha.escalation.\(memoryId.uuidString)"
        var history = getEscalationHistory(for: memoryId)
        history.append(EscalationRecord(level: toLevel, timestamp: Date()))

        if let encoded = try? JSONEncoder().encode(history) {
            UserDefaults.standard.set(encoded, forKey: key)
        }
    }

    /// Get escalation history for a memory
    func getEscalationHistory(for memoryId: UUID) -> [EscalationRecord] {
        let key = "chicha.escalation.\(memoryId.uuidString)"
        guard let data = UserDefaults.standard.data(forKey: key),
              let history = try? JSONDecoder().decode([EscalationRecord].self, from: data) else {
            return []
        }
        return history
    }

    /// Clear escalation history for a memory (when completed)
    func clearEscalationHistory(for memoryId: UUID) {
        let key = "chicha.escalation.\(memoryId.uuidString)"
        UserDefaults.standard.removeObject(forKey: key)
    }
}

// MARK: - Escalation Record

/// Record of a single escalation event
struct EscalationRecord: Codable {
    let level: RoastLevel
    let timestamp: Date
}

// MARK: - Level Override Support

extension EscalationEngine {

    /// Set a manual roast level override for a memory
    func setLevelOverride(_ level: RoastLevel?, for memoryId: UUID) {
        let key = "chicha.levelOverride.\(memoryId.uuidString)"
        if let level = level {
            UserDefaults.standard.set(level.rawValue, forKey: key)
        } else {
            UserDefaults.standard.removeObject(forKey: key)
        }
    }

    /// Get manual level override if set
    func getLevelOverride(for memoryId: UUID) -> RoastLevel? {
        let key = "chicha.levelOverride.\(memoryId.uuidString)"
        let rawValue = UserDefaults.standard.integer(forKey: key)
        guard rawValue > 0 else { return nil }
        return RoastLevel(rawValue: rawValue)
    }
}
