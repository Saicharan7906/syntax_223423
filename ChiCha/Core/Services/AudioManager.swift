//
//  AudioManager.swift
//  ChiCha
//
//  Manages audio playback for roast-level voice lines.
//  Handles loading, random selection, volume control, and queue management.
//

import Foundation
import AVFoundation
import Combine

final class AudioManager: NSObject, ObservableObject {

    // MARK: - Singleton

    static let shared = AudioManager()

    // MARK: - Published Properties

    @Published private(set) var isPlaying: Bool = false
    @Published private(set) var currentRoastLevel: RoastLevel?
    @Published var volume: Float = 0.8 {
        didSet {
            audioPlayer?.volume = effectiveVolume
        }
    }
    @Published var isMuted: Bool = false

    // MARK: - Private Properties

    private var audioPlayer: AVAudioPlayer?
    private var audioQueue: [(RoastLevel, URL)] = []
    private var isProcessingQueue: Bool = false

    /// Cached audio file URLs organized by roast level
    private var audioFiles: [RoastLevel: [URL]] = [:]

    /// Effective volume considering mute state and roast level multiplier
    private var effectiveVolume: Float {
        guard !isMuted else { return 0 }
        let levelMultiplier = currentRoastLevel?.volumeMultiplier ?? 1.0
        return volume * levelMultiplier
    }

    // MARK: - Initialization

    override init() {
        super.init()
        loadAudioCatalog()
    }

    // MARK: - Audio Catalog

    /// Load and catalog all audio files from Resources/Audio folders
    func loadAudioCatalog() {
        audioFiles.removeAll()

        for level in RoastLevel.allCases {
            audioFiles[level] = loadAudioFiles(for: level)
        }

        let totalFiles = audioFiles.values.reduce(0) { $0 + $1.count }
        print("[AudioManager] Loaded \(totalFiles) audio files across \(RoastLevel.allCases.count) levels")
    }

    /// Load audio files for a specific roast level
    private func loadAudioFiles(for level: RoastLevel) -> [URL] {
        let folderName = level.audioFolderName
        var audioURLs: [URL] = []

        // Method 1: Try to find files in subdirectory (if folder reference is used)
        for ext in ["m4a", "mp3", "wav", "aac", "aiff"] {
            if let urls = Bundle.main.urls(forResourcesWithExtension: ext, subdirectory: "Audio/\(folderName)") {
                audioURLs.append(contentsOf: urls)
            }
        }

        // Method 2: If no subdirectory, try finding by filename pattern in bundle root
        if audioURLs.isEmpty {
            let patterns = level.fileNamePatterns
            for ext in ["m4a", "mp3", "wav", "aac", "aiff"] {
                if let urls = Bundle.main.urls(forResourcesWithExtension: ext, subdirectory: nil) {
                    let matchingURLs = urls.filter { url in
                        let fileName = url.deletingPathExtension().lastPathComponent.lowercased()
                        return patterns.contains { pattern in
                            fileName.contains(pattern.lowercased())
                        }
                    }
                    audioURLs.append(contentsOf: matchingURLs)
                }
            }
        }

        // Method 3: Try direct path in bundle resources
        if audioURLs.isEmpty {
            if let resourcePath = Bundle.main.resourcePath {
                let audioPath = (resourcePath as NSString).appendingPathComponent("Audio/\(folderName)")
                let fileManager = FileManager.default

                var isDirectory: ObjCBool = false
                if fileManager.fileExists(atPath: audioPath, isDirectory: &isDirectory), isDirectory.boolValue {
                    do {
                        let files = try fileManager.contentsOfDirectory(atPath: audioPath)
                        audioURLs = files
                            .filter { isAudioFile($0) }
                            .map { URL(fileURLWithPath: (audioPath as NSString).appendingPathComponent($0)) }
                    } catch {
                        print("[AudioManager] Error reading directory: \(error)")
                    }
                }
            }
        }

        if audioURLs.isEmpty {
            print("[AudioManager] No audio files found for level: \(folderName)")
        } else {
            print("[AudioManager] Found \(audioURLs.count) files for \(folderName)")
        }

        return audioURLs
    }

    /// Check if a filename is a supported audio format
    private func isAudioFile(_ filename: String) -> Bool {
        let supportedExtensions = ["mp3", "m4a", "wav", "aac", "aiff"]
        let ext = (filename as NSString).pathExtension.lowercased()
        return supportedExtensions.contains(ext)
    }

    // MARK: - Playback

    /// Play a random audio clip for the specified roast level
    /// - Parameters:
    ///   - level: The roast level to play audio for
    ///   - force: If true, stops current audio and plays immediately
    func play(for level: RoastLevel, force: Bool = false) {
        guard let files = audioFiles[level], !files.isEmpty else {
            print("[AudioManager] No audio files available for level: \(level.displayName)")
            return
        }

        // Select a random file
        let randomFile = files.randomElement()!

        if force {
            stopCurrentAudio()
            playAudio(url: randomFile, level: level)
        } else {
            // Add to queue if something is playing
            if isPlaying {
                audioQueue.append((level, randomFile))
            } else {
                playAudio(url: randomFile, level: level)
            }
        }
    }

    /// Play a specific audio file
    /// - Parameters:
    ///   - url: URL of the audio file
    ///   - level: Associated roast level for volume adjustment
    private func playAudio(url: URL, level: RoastLevel) {
        do {
            audioPlayer = try AVAudioPlayer(contentsOf: url)
            audioPlayer?.delegate = self
            audioPlayer?.volume = effectiveVolume
            currentRoastLevel = level

            audioPlayer?.prepareToPlay()
            audioPlayer?.play()

            isPlaying = true
            print("[AudioManager] Playing: \(url.lastPathComponent) at level \(level.displayName)")
        } catch {
            print("[AudioManager] Error playing audio: \(error)")
            processNextInQueue()
        }
    }

    /// Stop the currently playing audio
    func stopCurrentAudio() {
        audioPlayer?.stop()
        audioPlayer = nil
        isPlaying = false
        currentRoastLevel = nil
    }

    /// Clear the audio queue and stop playback
    func stopAllAudio() {
        audioQueue.removeAll()
        stopCurrentAudio()
    }

    /// Pause current playback
    func pause() {
        audioPlayer?.pause()
        isPlaying = false
    }

    /// Resume paused playback
    func resume() {
        audioPlayer?.play()
        isPlaying = audioPlayer?.isPlaying ?? false
    }

    // MARK: - Queue Management

    /// Process the next item in the queue
    private func processNextInQueue() {
        guard !audioQueue.isEmpty else {
            isProcessingQueue = false
            return
        }

        isProcessingQueue = true
        let (level, url) = audioQueue.removeFirst()
        playAudio(url: url, level: level)
    }

    /// Get the current queue size
    var queueCount: Int {
        audioQueue.count
    }

    /// Clear the queue without stopping current playback
    func clearQueue() {
        audioQueue.removeAll()
    }

    // MARK: - Volume Control

    /// Set volume (0.0 to 1.0)
    func setVolume(_ newVolume: Float) {
        volume = max(0, min(1, newVolume))
    }

    /// Toggle mute state
    func toggleMute() {
        isMuted.toggle()
        audioPlayer?.volume = effectiveVolume
    }

    // MARK: - Audio File Info

    /// Get the count of audio files for a specific level
    func fileCount(for level: RoastLevel) -> Int {
        audioFiles[level]?.count ?? 0
    }

    /// Check if audio is available for a level
    func hasAudioFiles(for level: RoastLevel) -> Bool {
        guard let files = audioFiles[level] else { return false }
        return !files.isEmpty
    }

    /// Get total audio file count
    var totalFileCount: Int {
        audioFiles.values.reduce(0) { $0 + $1.count }
    }
}

// MARK: - AVAudioPlayerDelegate

extension AudioManager: AVAudioPlayerDelegate {

    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        DispatchQueue.main.async { [weak self] in
            self?.isPlaying = false
            self?.currentRoastLevel = nil
            self?.processNextInQueue()
        }
    }

    func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
        print("[AudioManager] Decode error: \(error?.localizedDescription ?? "unknown")")
        DispatchQueue.main.async { [weak self] in
            self?.isPlaying = false
            self?.currentRoastLevel = nil
            self?.processNextInQueue()
        }
    }
}

// MARK: - Convenience Methods

extension AudioManager {

    /// Play gentle/whisper audio
    func playGentle(force: Bool = false) {
        play(for: .whisper, force: force)
    }

    /// Play nudge audio
    func playNudge(force: Bool = false) {
        play(for: .nudge, force: force)
    }

    /// Play aggressive/push audio
    func playAggressive(force: Bool = false) {
        play(for: .push, force: force)
    }

    /// Play roast audio
    func playRoast(force: Bool = false) {
        play(for: .roast, force: force)
    }

    /// Play brutal/missed audio
    func playBrutal(force: Bool = false) {
        play(for: .brutal, force: force)
    }
}
