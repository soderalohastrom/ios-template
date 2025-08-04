import Foundation
import UIKit

@MainActor
class ConvexManager: ObservableObject {
    private let deploymentUrl: String
    private let session: URLSession
    private let deviceId: String
    private let sessionId: String
    
    @Published var isConnected = false
    @Published var lastError: String?
    
    init(deploymentUrl: String) {
        self.deploymentUrl = deploymentUrl
        self.session = URLSession.shared
        
        // Generate unique device ID
        self.deviceId = UIDevice.current.identifierForVendor?.uuidString ?? UUID().uuidString
        
        // Generate session ID for this app session
        self.sessionId = UUID().uuidString
        
        setupConnection()
    }
    
    private func setupConnection() {
        // Mark as connected for now - we'll validate on first API call
        self.isConnected = true
        print("ConvexManager initialized for: \(deploymentUrl)")
    }
    
    // MARK: - STT Text Operations (Hui Hui Mana'o Integration)
    
    /// Sends transcribed text to the Hui Hui Mana'o system via Convex
    /// This uses the correct Convex HTTP API format
    /// - Parameter text: The transcribed text from speech-to-text
    func sendSTTText(_ text: String) async throws {
        let endpoint = "\(deploymentUrl)/api/mutation"
        
        guard let url = URL(string: endpoint) else {
            throw ConvexError.invalidURL
        }
        
        // Create the mutation payload using correct Convex HTTP API format
        let payload = ConvexMutationPayload(
            path: "intake:submitThoughtDemo",
            args: ConvexThoughtArgs(
                content: text,
                source: "ios",
                metadata: ConvexMetadata(
                    timestamp: Int64(Date().timeIntervalSince1970 * 1000)
                )
            ),
            format: "json"
        )
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        
        do {
            let jsonData = try JSONEncoder().encode(payload)
            request.httpBody = jsonData
            
            let (data, response) = try await session.data(for: request)
            
            if let httpResponse = response as? HTTPURLResponse {
                if httpResponse.statusCode == 200 {
                    // Successfully submitted
                    if let responseData = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                       let thoughtId = responseData["result"] as? String {
                        print("🌺 Thought submitted to Hui Hui Mana'o: \(thoughtId)")
                    }
                    
                    DispatchQueue.main.async {
                        self.lastError = nil
                    }
                } else {
                    throw ConvexError.serverError(httpResponse.statusCode)
                }
            }
        } catch {
            print("Failed to send STT text to Convex: \(error)")
            
            DispatchQueue.main.async {
                self.lastError = "Failed to send text: \(error.localizedDescription)"
            }
            
            throw error
        }
    }
    
    /// Retrieves recent thoughts from the Hui Hui Mana'o system
    /// - Parameter limit: Maximum number of thoughts to retrieve
    /// - Returns: Array of recent thoughts
    func getRecentThoughts(limit: Int = 10) async throws -> [ConvexThought] {
        let endpoint = "\(deploymentUrl)/api/query"
        
        guard let url = URL(string: endpoint) else {
            throw ConvexError.invalidURL
        }
        
        let payload = ConvexQueryPayload(
            path: "intake:getThoughtsDemo",
            args: ConvexQueryArgs(limit: limit),
            format: "json"
        )
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        
        do {
            let jsonData = try JSONEncoder().encode(payload)
            request.httpBody = jsonData
            
            let (data, response) = try await session.data(for: request)
            
            if let httpResponse = response as? HTTPURLResponse {
                if httpResponse.statusCode == 200 {
                    let decoder = JSONDecoder()
                    let queryResponse = try decoder.decode(ConvexQueryResponse.self, from: data)
                    return queryResponse.result
                } else {
                    throw ConvexError.serverError(httpResponse.statusCode)
                }
            }
            
            throw ConvexError.unknownError
        } catch {
            print("Failed to fetch thoughts from Convex: \(error)")
            throw error
        }
    }
    
    // MARK: - Utility Methods
    
    /// Gets the current device ID
    var currentDeviceId: String {
        return deviceId
    }
    
    /// Gets the current session ID
    var currentSessionId: String {
        return sessionId
    }
}

// MARK: - Data Models (Hui Hui Mana'o Integration)

struct ConvexMutationPayload: Codable {
    let path: String
    let args: ConvexThoughtArgs
    let format: String
}

struct ConvexThoughtArgs: Codable {
    let content: String
    let source: String
    let metadata: ConvexMetadata
}

struct ConvexMetadata: Codable {
    let timestamp: Int64
}

struct ConvexQueryPayload: Codable {
    let path: String
    let args: ConvexQueryArgs
    let format: String
}

struct ConvexQueryArgs: Codable {
    let limit: Int
}

struct ConvexQueryResponse: Codable {
    let result: [ConvexThought]
}

struct ConvexThought: Codable, Identifiable {
    let id: String?
    let content: String
    let source: String
    let metadata: ConvexMetadata
    let createdAt: String?
    
    var thoughtId: String { id ?? UUID().uuidString }
    
    enum CodingKeys: String, CodingKey {
        case id = "_id"
        case content, source, metadata
        case createdAt = "_creationTime"
    }
    
    /// Converts timestamp to Date object
    var timestampDate: Date {
        Date(timeIntervalSince1970: TimeInterval(metadata.timestamp) / 1000)
    }
}

// MARK: - Error Types

enum ConvexError: Error, LocalizedError {
    case invalidURL
    case serverError(Int)
    case unknownError
    
    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "Invalid Convex URL"
        case .serverError(let code):
            return "Server error: \(code)"
        case .unknownError:
            return "Unknown error occurred"
        }
    }
}