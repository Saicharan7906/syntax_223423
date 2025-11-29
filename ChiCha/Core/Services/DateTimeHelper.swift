//
//  DateTimeHelper.swift
//  ChiCha
//
//  Helper service for parsing natural language dates and times.
//  Converts user input like "tomorrow at 3pm" into proper Date objects.
//

import Foundation
import NaturalLanguage

/// Service for parsing and formatting dates/times from natural language
final class DateTimeHelper {

    // MARK: - Singleton

    static let shared = DateTimeHelper()

    // MARK: - Private Properties

    private let calendar = Calendar.current
    private let dateFormatter = DateFormatter()
    private let timeFormatter = DateFormatter()

    // MARK: - Initialization

    private init() {
        dateFormatter.dateStyle = .medium
        dateFormatter.timeStyle = .none

        timeFormatter.dateStyle = .none
        timeFormatter.timeStyle = .short
    }

    // MARK: - Parse Natural Language

    /// Parse a natural language string to extract date and time
    /// - Parameter text: The text to parse (e.g., "tomorrow at 3pm", "next Monday", "Dec 25")
    /// - Returns: Tuple of optional date and time
    func parseDateTime(from text: String) -> (date: Date?, time: Date?) {
        let lowercased = text.lowercased()
        var extractedDate: Date?
        var extractedTime: Date?

        // Try to extract time first
        extractedTime = extractTime(from: lowercased)

        // Then try to extract date
        extractedDate = extractDate(from: lowercased)

        // If we got a time but no date, assume today
        if extractedTime != nil && extractedDate == nil {
            extractedDate = calendar.startOfDay(for: Date())
        }

        return (extractedDate, extractedTime)
    }

    /// Extract time from text
    private func extractTime(from text: String) -> Date? {
        // Pattern: "at X", "by X", "X am/pm", "X:XX"
        let timePatterns: [(pattern: String, handler: (String) -> Date?)] = [
            // "at 3pm", "at 3:30pm", "at 15:00"
            ("at\\s+(\\d{1,2})(:(\\d{2}))?\\s*(am|pm)?", { self.parseTimeMatch($0) }),
            // "by 3pm"
            ("by\\s+(\\d{1,2})(:(\\d{2}))?\\s*(am|pm)?", { self.parseTimeMatch($0) }),
            // "3pm", "3:30pm" standalone
            ("\\b(\\d{1,2})(:(\\d{2}))?\\s*(am|pm)\\b", { self.parseTimeMatch($0) }),
            // "15:00", "3:30" (24-hour or ambiguous)
            ("\\b(\\d{1,2}):(\\d{2})\\b", { self.parseTimeMatch($0) }),
        ]

        for (pattern, handler) in timePatterns {
            if let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) {
                let range = NSRange(text.startIndex..., in: text)
                if let match = regex.firstMatch(in: text, options: [], range: range) {
                    let matchedString = String(text[Range(match.range, in: text)!])
                    if let time = handler(matchedString) {
                        return time
                    }
                }
            }
        }

        return nil
    }

    /// Parse a time string match into a Date
    private func parseTimeMatch(_ text: String) -> Date? {
        let cleaned = text.lowercased()
            .replacingOccurrences(of: "at ", with: "")
            .replacingOccurrences(of: "by ", with: "")
            .trimmingCharacters(in: .whitespaces)

        // Extract components
        var hour: Int?
        var minute: Int = 0
        var isPM = false
        var isAM = false

        if cleaned.contains("pm") {
            isPM = true
        }
        if cleaned.contains("am") {
            isAM = true
        }

        let numericPart = cleaned
            .replacingOccurrences(of: "am", with: "")
            .replacingOccurrences(of: "pm", with: "")
            .trimmingCharacters(in: .whitespaces)

        if numericPart.contains(":") {
            let parts = numericPart.split(separator: ":")
            hour = Int(parts[0])
            if parts.count > 1 {
                minute = Int(parts[1]) ?? 0
            }
        } else {
            hour = Int(numericPart)
        }

        guard var h = hour else { return nil }

        // Convert to 24-hour
        if isPM && h < 12 {
            h += 12
        } else if isAM && h == 12 {
            h = 0
        } else if !isPM && !isAM && h <= 6 {
            // Assume PM for ambiguous times like "3" (3pm more likely than 3am)
            h += 12
        }

        // Create date with time components
        var components = DateComponents()
        components.hour = h
        components.minute = minute

        return calendar.date(from: components)
    }

    /// Extract date from text
    private func extractDate(from text: String) -> Date? {
        let now = Date()
        let today = calendar.startOfDay(for: now)

        // Relative dates
        if text.contains("today") {
            return today
        }

        if text.contains("tomorrow") {
            return calendar.date(byAdding: .day, value: 1, to: today)
        }

        if text.contains("tonight") {
            return today
        }

        if text.contains("day after tomorrow") {
            return calendar.date(byAdding: .day, value: 2, to: today)
        }

        // "in X hours/minutes/days"
        if let inMatch = extractInDuration(from: text) {
            return inMatch
        }

        // "next Monday", "this Friday", etc.
        if let weekdayDate = extractWeekday(from: text) {
            return weekdayDate
        }

        // "next week"
        if text.contains("next week") {
            return calendar.date(byAdding: .weekOfYear, value: 1, to: today)
        }

        // "this weekend"
        if text.contains("weekend") || text.contains("saturday") || text.contains("sunday") {
            return getNextWeekend()
        }

        // Month-based dates: "Dec 25", "December 25th", "25th December"
        if let monthDate = extractMonthDate(from: text) {
            return monthDate
        }

        // Numeric dates: "12/25", "25/12"
        if let numericDate = extractNumericDate(from: text) {
            return numericDate
        }

        return nil
    }

    /// Extract "in X hours/minutes/days" patterns
    private func extractInDuration(from text: String) -> Date? {
        let pattern = "in\\s+(\\d+)\\s*(hour|hr|minute|min|day|week)s?"

        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else {
            return nil
        }

        let range = NSRange(text.startIndex..., in: text)
        guard let match = regex.firstMatch(in: text, options: [], range: range) else {
            return nil
        }

        guard let numberRange = Range(match.range(at: 1), in: text),
              let unitRange = Range(match.range(at: 2), in: text),
              let number = Int(text[numberRange]) else {
            return nil
        }

        let unit = String(text[unitRange]).lowercased()
        let now = Date()

        switch unit {
        case "hour", "hr":
            return calendar.date(byAdding: .hour, value: number, to: now)
        case "minute", "min":
            return calendar.date(byAdding: .minute, value: number, to: now)
        case "day":
            return calendar.date(byAdding: .day, value: number, to: now)
        case "week":
            return calendar.date(byAdding: .weekOfYear, value: number, to: now)
        default:
            return nil
        }
    }

    /// Extract weekday references
    private func extractWeekday(from text: String) -> Date? {
        let weekdays = [
            "sunday": 1, "monday": 2, "tuesday": 3, "wednesday": 4,
            "thursday": 5, "friday": 6, "saturday": 7
        ]

        let isNext = text.contains("next")

        for (name, weekdayNumber) in weekdays {
            if text.contains(name) {
                return getNextOccurrence(of: weekdayNumber, skipCurrent: isNext)
            }
        }

        return nil
    }

    /// Get next occurrence of a weekday
    private func getNextOccurrence(of weekday: Int, skipCurrent: Bool = false) -> Date? {
        let today = calendar.startOfDay(for: Date())
        let currentWeekday = calendar.component(.weekday, from: today)

        var daysToAdd = weekday - currentWeekday
        if daysToAdd <= 0 || (daysToAdd == 0 && skipCurrent) {
            daysToAdd += 7
        }
        if skipCurrent && daysToAdd <= 7 {
            daysToAdd += 7
        }

        return calendar.date(byAdding: .day, value: daysToAdd, to: today)
    }

    /// Get next weekend (Saturday)
    private func getNextWeekend() -> Date? {
        return getNextOccurrence(of: 7) // Saturday
    }

    /// Extract month-based dates like "Dec 25", "December 25th"
    private func extractMonthDate(from text: String) -> Date? {
        let months = [
            "jan": 1, "january": 1, "feb": 2, "february": 2, "mar": 3, "march": 3,
            "apr": 4, "april": 4, "may": 5, "jun": 6, "june": 6,
            "jul": 7, "july": 7, "aug": 8, "august": 8, "sep": 9, "september": 9,
            "oct": 10, "october": 10, "nov": 11, "november": 11, "dec": 12, "december": 12
        ]

        // Pattern: "Dec 25", "December 25th", "25 December", "25th of December"
        let patterns = [
            "(\\w+)\\s+(\\d{1,2})(st|nd|rd|th)?",  // Month Day
            "(\\d{1,2})(st|nd|rd|th)?\\s+(of\\s+)?(\\w+)"  // Day Month
        ]

        for (monthName, monthNumber) in months {
            if text.contains(monthName) {
                // Try to find the day
                let dayPattern = "(\\d{1,2})(st|nd|rd|th)?"
                if let regex = try? NSRegularExpression(pattern: dayPattern, options: []) {
                    let range = NSRange(text.startIndex..., in: text)
                    if let match = regex.firstMatch(in: text, options: [], range: range),
                       let dayRange = Range(match.range(at: 1), in: text),
                       let day = Int(text[dayRange]) {

                        var components = DateComponents()
                        components.month = monthNumber
                        components.day = day

                        // Determine year
                        let now = Date()
                        let currentYear = calendar.component(.year, from: now)
                        components.year = currentYear

                        if let date = calendar.date(from: components), date < now {
                            // If date is in the past, assume next year
                            components.year = currentYear + 1
                        }

                        return calendar.date(from: components)
                    }
                }
            }
        }

        return nil
    }

    /// Extract numeric dates like "12/25", "25/12"
    private func extractNumericDate(from text: String) -> Date? {
        let pattern = "(\\d{1,2})/(\\d{1,2})(?:/(\\d{2,4}))?"

        guard let regex = try? NSRegularExpression(pattern: pattern, options: []) else {
            return nil
        }

        let range = NSRange(text.startIndex..., in: text)
        guard let match = regex.firstMatch(in: text, options: [], range: range),
              let firstRange = Range(match.range(at: 1), in: text),
              let secondRange = Range(match.range(at: 2), in: text),
              let first = Int(text[firstRange]),
              let second = Int(text[secondRange]) else {
            return nil
        }

        // Assume US format (MM/DD) if first number is <= 12
        var month: Int
        var day: Int

        if first <= 12 {
            month = first
            day = second
        } else {
            day = first
            month = second
        }

        var year = calendar.component(.year, from: Date())

        if match.numberOfRanges > 3, let yearRange = Range(match.range(at: 3), in: text) {
            let yearStr = String(text[yearRange])
            if let y = Int(yearStr) {
                year = y < 100 ? 2000 + y : y
            }
        }

        var components = DateComponents()
        components.year = year
        components.month = month
        components.day = day

        return calendar.date(from: components)
    }

    // MARK: - Formatting

    /// Format a date for display in a memory
    func formatDateForDisplay(_ date: Date) -> String {
        let now = Date()

        if calendar.isDateInToday(date) {
            return "Today"
        } else if calendar.isDateInTomorrow(date) {
            return "Tomorrow"
        } else if calendar.isDate(date, equalTo: now, toGranularity: .weekOfYear) {
            let formatter = DateFormatter()
            formatter.dateFormat = "EEEE" // Day name
            return formatter.string(from: date)
        } else {
            let formatter = DateFormatter()
            formatter.dateStyle = .medium
            formatter.timeStyle = .none
            return formatter.string(from: date)
        }
    }

    /// Format a time for display
    func formatTimeForDisplay(_ time: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .none
        formatter.timeStyle = .short
        return formatter.string(from: time)
    }

    /// Format date and time together
    func formatDateTimeForDisplay(date: Date?, time: Date?) -> String {
        var parts: [String] = []

        if let date = date {
            parts.append(formatDateForDisplay(date))
        }

        if let time = time {
            parts.append("at \(formatTimeForDisplay(time))")
        }

        return parts.isEmpty ? "No due date" : parts.joined(separator: " ")
    }

    /// Combine date and time into a single Date
    func combineDateAndTime(date: Date, time: Date?) -> Date {
        guard let time = time else { return date }

        let timeComponents = calendar.dateComponents([.hour, .minute], from: time)
        var dateComponents = calendar.dateComponents([.year, .month, .day], from: date)
        dateComponents.hour = timeComponents.hour
        dateComponents.minute = timeComponents.minute

        return calendar.date(from: dateComponents) ?? date
    }

    // MARK: - Relative Time

    /// Get a human-readable relative time string
    func relativeTimeString(from date: Date) -> String {
        let now = Date()
        let interval = date.timeIntervalSince(now)

        if interval < 0 {
            // Past
            let absInterval = abs(interval)
            if absInterval < 60 {
                return "just now"
            } else if absInterval < 3600 {
                let mins = Int(absInterval / 60)
                return "\(mins) min\(mins == 1 ? "" : "s") ago"
            } else if absInterval < 86400 {
                let hours = Int(absInterval / 3600)
                return "\(hours) hour\(hours == 1 ? "" : "s") ago"
            } else {
                let days = Int(absInterval / 86400)
                return "\(days) day\(days == 1 ? "" : "s") ago"
            }
        } else {
            // Future
            if interval < 60 {
                return "in a moment"
            } else if interval < 3600 {
                let mins = Int(interval / 60)
                return "in \(mins) min\(mins == 1 ? "" : "s")"
            } else if interval < 86400 {
                let hours = Int(interval / 3600)
                return "in \(hours) hour\(hours == 1 ? "" : "s")"
            } else {
                let days = Int(interval / 86400)
                return "in \(days) day\(days == 1 ? "" : "s")"
            }
        }
    }

    /// Check if a date is overdue
    func isOverdue(_ date: Date) -> Bool {
        return date < Date()
    }

    /// Check if a date is due soon (within the next hour)
    func isDueSoon(_ date: Date) -> Bool {
        let interval = date.timeIntervalSince(Date())
        return interval > 0 && interval < 3600
    }
}
