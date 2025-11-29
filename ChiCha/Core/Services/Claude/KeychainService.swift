//
//  KeychainService.swift
//  ChiCha
//
//  Secure storage for API keys using macOS Keychain.
//

import Foundation
import Security

/// Service for securely storing and retrieving API keys from Keychain
final class KeychainService {

    // MARK: - Singleton

    static let shared = KeychainService()

    // MARK: - Constants

    private let serviceName = "com.chicha.apikeys"

    private enum KeychainKey: String {
        case claudeAPIKey = "claude_api_key"
    }

    // MARK: - Initialization

    private init() {}

    // MARK: - Claude API Key

    /// Store Claude API key securely
    func setClaudeAPIKey(_ apiKey: String) -> Bool {
        return save(key: .claudeAPIKey, value: apiKey)
    }

    /// Retrieve Claude API key
    func getClaudeAPIKey() -> String? {
        return retrieve(key: .claudeAPIKey)
    }

    /// Delete Claude API key
    func deleteClaudeAPIKey() -> Bool {
        return delete(key: .claudeAPIKey)
    }

    /// Check if Claude API key exists
    var hasClaudeAPIKey: Bool {
        return getClaudeAPIKey() != nil
    }

    // MARK: - Generic Keychain Operations

    private func save(key: KeychainKey, value: String) -> Bool {
        guard let data = value.data(using: .utf8) else { return false }

        // Delete existing item first
        _ = delete(key: key)

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: serviceName,
            kSecAttrAccount as String: key.rawValue,
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock
        ]

        let status = SecItemAdd(query as CFDictionary, nil)

        if status == errSecSuccess {
            print("[Keychain] Saved \(key.rawValue) successfully")
            return true
        } else {
            print("[Keychain] Failed to save \(key.rawValue): \(status)")
            return false
        }
    }

    private func retrieve(key: KeychainKey) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: serviceName,
            kSecAttrAccount as String: key.rawValue,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]

        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)

        if status == errSecSuccess, let data = result as? Data {
            return String(data: data, encoding: .utf8)
        }

        return nil
    }

    private func delete(key: KeychainKey) -> Bool {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: serviceName,
            kSecAttrAccount as String: key.rawValue
        ]

        let status = SecItemDelete(query as CFDictionary)
        return status == errSecSuccess || status == errSecItemNotFound
    }
}
