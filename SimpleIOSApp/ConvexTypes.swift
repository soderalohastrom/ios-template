import Foundation

// MARK: - Shared Convex HTTP API Types
// Used by both ConvexManager (thoughtsCore) and AudioSyncManager (audioClips)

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

// Generic mutation response for non-string values
struct ConvexMutationSuccessGeneric<T: Decodable>: Decodable {
    let status: String
    let value: T
    let logLines: [String]?
}

// Query response envelope
struct ConvexQuerySuccessValue<T: Decodable>: Decodable {
    let status: String
    let value: T
    let logLines: [String]?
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
