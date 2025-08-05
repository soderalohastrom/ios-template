import Foundation
import UIKit

@MainActor
class ConvexManager: ObservableObject {
    private let deploymentUrl: String
    private let session: URLSession
    
    // Temporary M1 session state (synthesized in manager)
    private let sessionStartMs: Int64
    private let synthesizedSessionId: String
    private var relativePosition: Int = 0
    
    @Published var isConnected = false
    @Published var lastError: String?
    
    init(deploymentUrl: String) {
        self.deploymentUrl = deploymentUrl
        self.session = URLSession.shared
        
        // Temporary M1 session state
        let nowMs = Int64(Date().timeIntervalSince1970 * 1000)
        self.sessionStartMs = nowMs
        self.synthesizedSessionId = "session-\(nowMs)"
        
        setupConnection()
    }
    
    private func setupConnection() {
        // Mark as connected for now - we'll validate on first API call
        self.isConnected = true
        print("ConvexManager initialized for: \(deploymentUrl)")
        print("M1 Session synthesized: id=\(synthesizedSessionId) startMs=\(sessionStartMs)")
    }
    
    // MARK: - M1: Thoughts API (Option A)
    
    /// Adds a thought using the roadmap Option A endpoint `thoughts:addThought`.
    /// Returns the created thoughtId (string).
    func addThought(with content: String,
                    wakeWord: String = "Pau",
                    location: String? = nil,
                    mood: String? = nil,
                    pauseBefore: Double? = nil,
                    referencesPrevious: Bool? = nil) async throws -> String {
        let endpoint = "\(deploymentUrl)/api/mutation"
        guard let url = URL(string: endpoint) else {
            throw ConvexError.invalidURL
        }
        
        // Build temporary M1 SessionContext, increment relativePosition per send
        relativePosition += 1
        let context = SessionContext(
            sessionId: synthesizedSessionId,
            sessionStart: sessionStartMs,
            relativePosition: relativePosition,
            location: location,
            mood: mood,
            wakeWord: wakeWord,
            isRealTime: true,
            batchGroup: nil
        )
        
        let args = AddThoughtRequest(
            content: content,
            sessionContext: context,
            pauseBefore: pauseBefore,
            referencesPrevious: referencesPrevious
        )
        
        let payload = ConvexMutationPayload(
            path: "thoughts:addThought",
            args: args,
            format: "json"
        )
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        
        do {
            request.httpBody = try JSONEncoder().encode(payload)
            
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                throw ConvexError.unknownError
            }
            guard http.statusCode == 200 else {
                throw ConvexError.serverError(http.statusCode)
            }
            
            // 1) Roadmap variant: { "result": "<id>" }
            if let decoded = try? JSONDecoder().decode(ConvexMutationStringResult.self, from: data) {
                let id = decoded.result
                print("🌺 Thought submitted (Option A): \(id)")
                self.lastError = nil
                return id
            }
            
            // 2) Generic variant: { "result": "<id>" }
            if let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let id = obj["result"] as? String {
                print("🌺 Thought submitted (Option A): \(id)")
                self.lastError = nil
                return id
            }
            
            // 3) Convex HTTP envelope: { "status": "success", "value": "<id>" }
            if let envelope = try? JSONDecoder().decode(ConvexMutationSuccessValue.self, from: data),
               envelope.status == "success" {
                let id = envelope.value
                print("🌺 Thought submitted (Option A): \(id)")
                self.lastError = nil
                return id
            }
            
            // If still not decodable, surface the raw for debugging
            let raw = String(data: data, encoding: .utf8) ?? "<non-utf8>"
            print("⚠️ Unexpected mutation response format: \(raw)")
            throw ConvexError.unexpectedResponse
        } catch {
            print("Failed to add thought (Option A): \(error)")
            self.lastError = "Failed to add thought: \(error.localizedDescription)"
            throw error
        }
    }
    
    /// Fetch recent thoughts using Option A endpoint `thoughts:getRecentThoughts`.
    func getRecentThoughts(limit: Int = 10, sessionId: String? = nil) async throws -> [ConvexThought] {
        let endpoint = "\(deploymentUrl)/api/query"
        guard let url = URL(string: endpoint) else {
            throw ConvexError.invalidURL
        }
        
        let args = GetRecentThoughtsRequest(sessionId: sessionId, limit: limit)
        let payload = ConvexQueryPayload(
            path: "thoughts:getRecentThoughts",
            args: args,
            format: "json"
        )
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        
        do {
            request.httpBody = try JSONEncoder().encode(payload)
            
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                throw ConvexError.unknownError
            }
            guard http.statusCode == 200 else {
                throw ConvexError.serverError(http.statusCode)
            }
            
            // 1) Convex HTTP envelope: { "status": "success", "value": [ ... ] }
            if let envelope = try? JSONDecoder().decode(ConvexQuerySuccessValue<[ConvexThought]>.self, from: data),
               envelope.status == "success" {
                return envelope.value
            }
            
            // 2) Fallback: raw array
            if let arr = try? JSONDecoder().decode([ConvexThought].self, from: data) {
                return arr
            }
            
            // If still not decodable, surface the raw for debugging
            let raw = String(data: data, encoding: .utf8) ?? "<non-utf8>"
            print("⚠️ Unexpected query response format: \(raw)")
            throw ConvexError.unexpectedResponse
        } catch {
            print("Failed to fetch recent thoughts (Option A): \(error)")
            throw error
        }
    }
    
    // MARK: - Utility
    
    /// Current synthesized session id used for M1.
    var currentSessionId: String {
        synthesizedSessionId
    }
}

// MARK: - Option A: Models (embedded in this file for M1)

struct ConvexMutationPayload<Args: Codable>: Codable {
    let path: String
    let args: Args
    let format: String
}

struct ConvexQueryPayload<Args: Codable>: Codable {
    let path: String
    let args: Args
    let format: String
}

// Mutation response shapes
struct ConvexMutationStringResult: Codable {
    let result: String
}

struct ConvexMutationSuccessValue: Codable {
    let status: String
    let value: String
    let logLines: [String]?
}

// Query response envelope
struct ConvexQuerySuccessValue<T: Decodable>: Decodable {
    let status: String
    let value: T
    let logLines: [String]?
}

// Request models
struct AddThoughtRequest: Codable {
    let content: String
    let sessionContext: SessionContext
    let pauseBefore: Double?
    let referencesPrevious: Bool?
}

struct SessionContext: Codable {
    let sessionId: String
    let sessionStart: Int64
    let relativePosition: Int
    let location: String?
    let mood: String?
    let wakeWord: String
    let isRealTime: Bool
    let batchGroup: String?
}

struct GetRecentThoughtsRequest: Codable {
    let sessionId: String?
    let limit: Int?
}

// Response models
struct ConvexThought: Codable, Identifiable {
    // Core identifiers and timestamps
    let id: String
    let creationTime: Double
    let content: String
    let createdAt: String
    let receivedAt: Int64
    let processedAt: Int64
    
    // Session and classification
    let sessionContext: SessionContext
    let type: String
    let color: String
    let location: String
    let position: Position
    
    // Optional AI fields
    let emotionalContext: EmotionalContext?
    let hawaiianZone: String?
    let zoneConfidence: Double?
    let isActionable: Bool?
    let actionableConfidence: Double?
    let intentType: String?
    let entities: [Entity]?
    let pauseBefore: Double?
    let referencesPrevious: Bool?
    
    struct Position: Codable {
        let x: Int
        let y: Int
    }
    
    struct EmotionalContext: Codable {
        let statedEmotion: String?
        let actualEmotion: String?
        let authenticity: String?
        let intensity: String?
        let deflectionPattern: String?
        let socialAnxiety: String?
    }
    
    struct Entity: Codable {
        let text: String
        let type: String
        let startChar: Int
        let endChar: Int
        let confidence: Double
    }
    
    enum CodingKeys: String, CodingKey {
        case id = "_id"
        case creationTime = "_creationTime"
        case content
        case createdAt
        case receivedAt
        case processedAt
        case sessionContext
        case type
        case color
        case location
        case position
        case emotionalContext
        case hawaiianZone
        case zoneConfidence
        case isActionable
        case actionableConfidence
        case intentType
        case entities
        case pauseBefore
        case referencesPrevious
    }
}

// MARK: - Error Types

enum ConvexError: Error, LocalizedError {
    case invalidURL
    case serverError(Int)
    case unexpectedResponse
    case unknownError
    
    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "Invalid Convex URL"
        case .serverError(let code):
            return "Server error: \(code)"
        case .unexpectedResponse:
            return "Unexpected response from server"
        case .unknownError:
            return "Unknown error occurred"
        }
    }
}
