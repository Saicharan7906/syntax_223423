//
//  OCRService.swift
//  ChiCha
//
//  Uses Vision framework to extract text from captured screens.
//  Optimized for detecting promises, commitments, dates, and reminders.
//

import Foundation
import AppKit
import Vision
import Combine

/// Represents extracted text with bounding box and confidence
struct ExtractedText {
    let text: String
    let confidence: Float
    let boundingBox: CGRect
}

/// OCR result from a captured frame
struct OCRResult {
    let frameId: UUID
    let timestamp: Date
    let extractedTexts: [ExtractedText]
    let fullText: String
    let processingTime: TimeInterval

    /// Combined text from all observations
    var combinedText: String {
        extractedTexts.map { $0.text }.joined(separator: " ")
    }

    /// High confidence text only (> 0.8)
    var highConfidenceText: String {
        extractedTexts
            .filter { $0.confidence > 0.8 }
            .map { $0.text }
            .joined(separator: " ")
    }
}

/// Service for extracting text from images using Vision framework
final class OCRService: ObservableObject {

    // MARK: - Singleton

    static let shared = OCRService()

    // MARK: - Published Properties

    @Published private(set) var isProcessing: Bool = false
    @Published private(set) var lastResult: OCRResult?
    @Published private(set) var processingQueue: Int = 0

    // MARK: - Configuration

    /// Minimum confidence threshold for text recognition (0.0 - 1.0)
    var minimumConfidence: Float = 0.5

    /// Recognition level (.fast or .accurate)
    var recognitionLevel: VNRequestTextRecognitionLevel = .accurate

    /// Enable language correction
    var usesLanguageCorrection: Bool = true

    /// Supported languages
    var recognitionLanguages: [String] = ["en-US"]

    // MARK: - Private Properties

    private let processingQueue_ = DispatchQueue(label: "com.chicha.ocr", qos: .userInitiated)

    // MARK: - Initialization

    private init() {}

    // MARK: - Public Methods

    /// Extract text from a captured frame
    /// - Parameter frame: The captured screen frame
    /// - Returns: OCR result with extracted text
    func extractText(from frame: CapturedFrame) async throws -> OCRResult {
        guard let cgImage = frame.image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            throw OCRError.invalidImage
        }

        return try await extractText(from: cgImage, frameId: frame.id)
    }

    /// Extract text from an NSImage
    /// - Parameter image: The image to process
    /// - Returns: OCR result with extracted text
    func extractText(from image: NSImage) async throws -> OCRResult {
        guard let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            throw OCRError.invalidImage
        }

        return try await extractText(from: cgImage, frameId: UUID())
    }

    /// Extract text from a CGImage
    /// - Parameters:
    ///   - image: The CGImage to process
    ///   - frameId: Optional frame ID for tracking
    /// - Returns: OCR result with extracted text
    func extractText(from image: CGImage, frameId: UUID = UUID()) async throws -> OCRResult {
        let startTime = Date()

        await MainActor.run {
            isProcessing = true
            processingQueue += 1
        }

        defer {
            Task { @MainActor in
                processingQueue -= 1
                if processingQueue == 0 {
                    isProcessing = false
                }
            }
        }

        return try await withCheckedThrowingContinuation { continuation in
            processingQueue_.async { [weak self] in
                guard let self = self else {
                    continuation.resume(throwing: OCRError.serviceUnavailable)
                    return
                }

                // Create text recognition request
                let request = VNRecognizeTextRequest { request, error in
                    if let error = error {
                        continuation.resume(throwing: OCRError.recognitionFailed(error.localizedDescription))
                        return
                    }

                    guard let observations = request.results as? [VNRecognizedTextObservation] else {
                        continuation.resume(throwing: OCRError.noTextFound)
                        return
                    }

                    // Process observations
                    var extractedTexts: [ExtractedText] = []
                    var fullTextLines: [String] = []

                    for observation in observations {
                        guard let topCandidate = observation.topCandidates(1).first else { continue }

                        // Filter by confidence
                        if topCandidate.confidence >= self.minimumConfidence {
                            let extracted = ExtractedText(
                                text: topCandidate.string,
                                confidence: topCandidate.confidence,
                                boundingBox: observation.boundingBox
                            )
                            extractedTexts.append(extracted)
                            fullTextLines.append(topCandidate.string)
                        }
                    }

                    let processingTime = Date().timeIntervalSince(startTime)

                    let result = OCRResult(
                        frameId: frameId,
                        timestamp: Date(),
                        extractedTexts: extractedTexts,
                        fullText: fullTextLines.joined(separator: "\n"),
                        processingTime: processingTime
                    )

                    Task { @MainActor in
                        self.lastResult = result
                    }

                    continuation.resume(returning: result)
                }

                // Configure request
                request.recognitionLevel = self.recognitionLevel
                request.usesLanguageCorrection = self.usesLanguageCorrection
                request.recognitionLanguages = self.recognitionLanguages

                // Create handler and perform request
                let handler = VNImageRequestHandler(cgImage: image, options: [:])

                do {
                    try handler.perform([request])
                } catch {
                    continuation.resume(throwing: OCRError.recognitionFailed(error.localizedDescription))
                }
            }
        }
    }

    /// Extract text from a specific region of an image
    /// - Parameters:
    ///   - image: The image to process
    ///   - region: The region to focus on (normalized coordinates 0-1)
    /// - Returns: OCR result for the specified region
    func extractText(from image: CGImage, region: CGRect) async throws -> OCRResult {
        // Crop image to region
        let width = CGFloat(image.width)
        let height = CGFloat(image.height)

        let cropRect = CGRect(
            x: region.origin.x * width,
            y: (1 - region.origin.y - region.height) * height, // Vision uses bottom-left origin
            width: region.width * width,
            height: region.height * height
        )

        guard let croppedImage = image.cropping(to: cropRect) else {
            throw OCRError.invalidImage
        }

        return try await extractText(from: croppedImage)
    }

    /// Quick check if image contains any recognizable text
    /// - Parameter image: The image to check
    /// - Returns: True if text was detected
    func containsText(_ image: CGImage) async -> Bool {
        do {
            let result = try await extractText(from: image)
            return !result.extractedTexts.isEmpty
        } catch {
            return false
        }
    }

    // MARK: - Text Pattern Detection

    /// Detect if extracted text contains date/time patterns
    func containsDatePattern(in text: String) -> Bool {
        let datePatterns = [
            // ISO dates
            "\\d{4}-\\d{2}-\\d{2}",
            // US dates
            "\\d{1,2}/\\d{1,2}/\\d{2,4}",
            // Natural dates
            "(monday|tuesday|wednesday|thursday|friday|saturday|sunday)",
            "(january|february|march|april|may|june|july|august|september|october|november|december)",
            "\\d{1,2}(st|nd|rd|th)?\\s+(of\\s+)?(jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)",
            // Relative dates
            "(today|tomorrow|tonight|next\\s+week|this\\s+weekend)",
            // Times
            "\\d{1,2}:\\d{2}(\\s*(am|pm))?",
            "(at|by|before|after)\\s+\\d{1,2}(:\\d{2})?(\\s*(am|pm))?"
        ]

        let lowercased = text.lowercased()

        for pattern in datePatterns {
            if lowercased.range(of: pattern, options: .regularExpression) != nil {
                return true
            }
        }

        return false
    }

    /// Detect if extracted text contains commitment/promise patterns
    func containsCommitmentPattern(in text: String) -> Bool {
        let commitmentPatterns = [
            // Direct promises
            "i('ll|\\s+will)\\s+",
            "i('m going|\\s+am\\s+going)\\s+to",
            "i\\s+promise",
            "i\\s+swear",
            // Meeting patterns
            "meet(ing)?\\s+(at|on|with)",
            "call\\s+(at|with)",
            "appointment",
            // Deadlines
            "deadline",
            "due\\s+(by|on|date)",
            "submit\\s+(by|before)",
            // Reminders
            "remind\\s+me",
            "don't\\s+forget",
            "remember\\s+to",
            // Tasks
            "need\\s+to",
            "have\\s+to",
            "must\\s+",
            "should\\s+"
        ]

        let lowercased = text.lowercased()

        for pattern in commitmentPatterns {
            if lowercased.range(of: pattern, options: .regularExpression) != nil {
                return true
            }
        }

        return false
    }

    /// Get all date-like strings from text
    func extractDateStrings(from text: String) -> [String] {
        var results: [String] = []

        let patterns = [
            "\\d{4}-\\d{2}-\\d{2}",
            "\\d{1,2}/\\d{1,2}/\\d{2,4}",
            "(today|tomorrow|tonight)",
            "next\\s+(monday|tuesday|wednesday|thursday|friday|saturday|sunday|week|month)",
            "this\\s+(monday|tuesday|wednesday|thursday|friday|saturday|sunday|weekend)",
            "\\d{1,2}(st|nd|rd|th)?\\s+(of\\s+)?(january|february|march|april|may|june|july|august|september|october|november|december)",
            "(at|by)\\s+\\d{1,2}(:\\d{2})?(\\s*(am|pm))?"
        ]

        let lowercased = text.lowercased()

        for pattern in patterns {
            if let regex = try? NSRegularExpression(pattern: pattern, options: []) {
                let range = NSRange(lowercased.startIndex..., in: lowercased)
                let matches = regex.matches(in: lowercased, options: [], range: range)

                for match in matches {
                    if let range = Range(match.range, in: lowercased) {
                        results.append(String(lowercased[range]))
                    }
                }
            }
        }

        return results
    }
}

// MARK: - Errors

enum OCRError: LocalizedError {
    case invalidImage
    case noTextFound
    case recognitionFailed(String)
    case serviceUnavailable

    var errorDescription: String? {
        switch self {
        case .invalidImage:
            return "The image could not be processed"
        case .noTextFound:
            return "No text was detected in the image"
        case .recognitionFailed(let message):
            return "Text recognition failed: \(message)"
        case .serviceUnavailable:
            return "OCR service is not available"
        }
    }
}
