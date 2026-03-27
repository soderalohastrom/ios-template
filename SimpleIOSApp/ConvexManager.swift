import Foundation
import UIKit

@MainActor
class ConvexManager: ObservableObject {
    private let deploymentUrl: String
    private let session: URLSession
    
    // Temporary M1 session state (synthesized in manager)
    private var sessionStartMs: Int64
    private var synthesizedSessionId: String
    private var relativePosition: Int = 0
    
    @Published var isConnected = false
    @Published var lastError: String?
    
    init(deploymentUrl: String) {
        self.deploymentUrl = deploymentUrl
        self.session = URLSession.shared
        
        // Temporary M1 session state
        let nowMs = Int64(Date().timeIntervalSince1970 * 1000)
        self.sessionStartMs = nowMs
        self.synthesizedSessionId = Self.makeManualSessionId(nowMs)
        
        setupConnection()
    }
    
    private func setupConnection() {
        // Mark as connected for now - we'll validate on first API call
        self.isConnected = true
        print("ConvexManager initialized for: \(deploymentUrl)")
        print("M1 Session synthesized: id=\(synthesizedSessionId) startMs=\(sessionStartMs)")
    }

    func beginManualSession() {
        sessionStartMs = Int64(Date().timeIntervalSince1970 * 1000)
        synthesizedSessionId = Self.makeManualSessionId(sessionStartMs)
        relativePosition = 0
        print("🆕 ConvexManager manual session started: \(synthesizedSessionId)")
    }

    func endManualSession() {
        relativePosition = 0
    }
    
    // MARK: - M1: Thoughts API (Option A)
    
    /// Adds a thought with complete session context.
    /// Returns the created thoughtId (string).
    func addThoughtWithContext(content: String,
                              rawTranscript: String? = nil,
                              sessionContext: SessionContext,
                              pauseBefore: Double? = nil,
                              referencesPrevious: Bool? = nil) async throws -> String {
        let endpoint = "\(deploymentUrl)/api/mutation"
        guard let url = URL(string: endpoint) else {
            throw ConvexError.invalidURL
        }
        
        let args = AddThoughtRequest(
            content: content,
            rawTranscript: rawTranscript ?? content,
            sessionContext: sessionContext,
            pauseBefore: pauseBefore,
            referencesPrevious: referencesPrevious
        )
        
        let payload = ConvexMutationPayload(
            path: "thoughtsCore:addThought",
            args: args,
            format: "json"
        )
        
        return try await executeThoughtMutation(payload: payload, url: url)
    }

    /// Signals that a Pau-delimited session has ended and should be batch-processed.
    func endSession(sessionId: String,
                    activity: String? = nil,
                    triggerSource: String? = "pau_hana") async throws -> String {
        let endpoint = "\(deploymentUrl)/api/mutation"
        guard let url = URL(string: endpoint) else {
            throw ConvexError.invalidURL
        }

        let payload = ConvexMutationPayload(
            path: "thoughtsCore:endSession",
            args: EndSessionRequest(
                sessionId: sessionId,
                activity: activity,
                triggerSource: triggerSource
            ),
            format: "json"
        )

        return try await executeMutation(payload: payload, url: url)
    }
    
    /// Legacy method for backwards compatibility
    /// Adds a thought using the `thoughtsCore.addThought` endpoint.
    /// Returns the created thoughtId (string).
    func addThought(with content: String,
                    rawTranscript: String? = nil,
                    wakeWord: String = "Pau",
                    location: String? = nil,
                    device: String? = "iPhone",
                    mood: String? = nil,
                    activity: String? = nil,
                    companionCount: Int? = nil,
                    audioEnvironment: String? = nil,
                    emotionalTrigger: String? = nil,
                    pauseBefore: Double? = nil,
                    referencesPrevious: Bool? = nil) async throws -> String {
        let endpoint = "\(deploymentUrl)/api/mutation"
        guard let url = URL(string: endpoint) else {
            throw ConvexError.invalidURL
        }
        
        // Build SessionContext with legacy fields, increment relativePosition per send
        relativePosition += 1
        let context = SessionContext(
            sessionId: synthesizedSessionId,
            location: location,
            device: device,
            relativePosition: relativePosition,
            activity: activity,
            companionCount: companionCount,
            audioEnvironment: audioEnvironment,
            emotionalTrigger: emotionalTrigger,
            // Default values for new mobile context fields (legacy compatibility)
            batteryLevel: nil,
            networkType: nil,
            audioInputSource: nil,
            latitude: nil,
            longitude: nil,
            locationAccuracy: nil,
            speechConfidence: nil,
            audioLevel: nil,
            backgroundNoiseLevel: nil,
            recordingDuration: nil,
            interruptions: nil
        )
        
        let args = AddThoughtRequest(
            content: content,
            rawTranscript: rawTranscript ?? content,
            sessionContext: context,
            pauseBefore: pauseBefore,
            referencesPrevious: referencesPrevious
        )
        
        let payload = ConvexMutationPayload(
            path: "thoughtsCore:addThought",
            args: args,
            format: "json"
        )
        
        return try await executeThoughtMutation(payload: payload, url: url)
    }
    
    // MARK: - Private Helper Methods
    private func executeThoughtMutation(payload: ConvexMutationPayload<AddThoughtRequest>, url: URL) async throws -> String {
        return try await executeMutation(payload: payload, url: url)
    }

    private func executeMutation<Args: Codable>(payload: ConvexMutationPayload<Args>, url: URL) async throws -> String {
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
            
            // Check for error response first
            if let errorResponse = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let status = errorResponse["status"] as? String,
               status == "error" {
                if let errorMessage = errorResponse["errorMessage"] as? String {
                    print("❌ Convex error: \(errorMessage)")
                    throw ConvexError.serverError(400)
                }
            }
            
            // According to API specs, addThought returns direct string (thoughtId)
            // Try direct string response first
            if let responseString = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) {
                // Remove quotes if present (JSON string)
                let cleanId = responseString.replacingOccurrences(of: "\"", with: "")
                if !cleanId.isEmpty && cleanId.count > 10 { // Convex IDs are typically longer
                    print("🌺 Thought submitted: \(cleanId)")
                    self.lastError = nil
                    return cleanId
                }
            }
            
            // Fallback: Try wrapped in result object
            if let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let id = obj["result"] as? String {
                print("🌺 Thought submitted: \(id)")
                self.lastError = nil
                return id
            }
            
            // Fallback: Convex HTTP envelope
            if let envelope = try? JSONDecoder().decode(ConvexMutationSuccessValue.self, from: data),
               envelope.status == "success" {
                let id = envelope.value
                print("🌺 Thought submitted: \(id)")
                self.lastError = nil
                return id
            }
            
            // If still not decodable, surface the raw for debugging
            let raw = String(data: data, encoding: .utf8) ?? "<non-utf8>"
            print("⚠️ Unexpected mutation response format: \(raw)")
            throw ConvexError.unexpectedResponse
        } catch {
            print("Failed to add thought: \(error)")
            self.lastError = "Failed to add thought: \(error.localizedDescription)"
            throw error
        }
    }
    
    /// Fetch processed thoughts using `thoughtsCore.getProcessed`.
    func getProcessedThoughts(limit: Int = 10, sessionId: String? = nil, zone: String? = nil, isTodo: Bool? = nil) async throws -> [ConvexThought] {
        let endpoint = "\(deploymentUrl)/api/query"
        guard let url = URL(string: endpoint) else {
            throw ConvexError.invalidURL
        }
        
        let args = GetProcessedThoughtsRequest(sessionId: sessionId, zone: zone, isTodo: isTodo, limit: limit)
        let payload = ConvexQueryPayload(
            path: "thoughtsCore:getProcessed",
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

    private static func makeManualSessionId(_ nowMs: Int64) -> String {
        let suffix = String(UUID().uuidString.prefix(4)).lowercased()
        return "session-\(nowMs)-\(suffix)"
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
    let rawTranscript: String?
    let sessionContext: SessionContext
    let pauseBefore: Double?
    let referencesPrevious: Bool?
}

struct EndSessionRequest: Codable {
    let sessionId: String
    let activity: String?
    let triggerSource: String?
}

struct SessionContext: Codable {
    let sessionId: String
    let location: String?
    let device: String?
    let relativePosition: Int
    
    // Activity and social context
    let activity: String?
    let companionCount: Int?
    let audioEnvironment: String?
    let emotionalTrigger: String?
    
    // Mobile device context (iOS STT Enhancement)
    let batteryLevel: Float?                    // 0.0-1.0 battery percentage
    let networkType: String?                    // "wifi", "cellular-5G", "cellular-LTE", "offline"
    let audioInputSource: String?               // "built-in", "airpods", "bluetooth", "wired"
    
    // Location context (with permission)
    let latitude: Double?                       // GPS coordinates
    let longitude: Double?
    let locationAccuracy: Double?               // GPS accuracy in meters
    
    // Audio quality metrics
    let speechConfidence: Float?                // STT confidence score (0.0-1.0)
    let audioLevel: Float?                      // Input volume level (-160.0 to 0.0 dB)
    let backgroundNoiseLevel: Float?            // Detected noise floor
    let recordingDuration: TimeInterval?        // Actual recording time in seconds
    let interruptions: Int?                     // Times recording was interrupted
}

struct GetProcessedThoughtsRequest: Codable {
    let sessionId: String?
    let zone: String?        // "Mauka"|"Kula"|"Makai"|"Kapu"
    let isTodo: Bool?
    let limit: Int?
}

// Response models
struct ConvexThought: Codable, Identifiable {
    // Core identifiers and timestamps
    let id: String
    let creationTime: Double
    let content: String
    let createdAt: Double
    let receivedAt: Double
    let processedAt: Double
    let rawTranscript: String
    let updatedAt: Double?
    
    // Session context
    let sessionContext: SessionContext
    
    // Optional processing results (populated after AI processing)
    let hawaiianZone: String?
    let zoneConfidence: Double?
    let isTodo: Bool?
    let todoConfidence: Double?
    let todoAction: String?
    let todoDeadline: String?
    
    enum CodingKeys: String, CodingKey {
        case id = "_id"
        case creationTime = "_creationTime"
        case content, createdAt, receivedAt, processedAt
        case rawTranscript, updatedAt
        case sessionContext
        case hawaiianZone, zoneConfidence
        case isTodo, todoConfidence, todoAction, todoDeadline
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
