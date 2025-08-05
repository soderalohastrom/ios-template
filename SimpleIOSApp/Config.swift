import Foundation

struct Config {
    // MARK: - Convex Configuration
    
    /// Your Convex deployment URL (Roadmap confirmed Dev URL)
    static let convexDeploymentURL = "https://wooden-bobcat-565.convex.cloud"
    
    // MARK: - Development vs Production
    
    #if DEBUG
    /// Development configuration
    static let isDebugMode = true
    static let logLevel = LogLevel.verbose
    #else
    /// Production configuration
    static let isDebugMode = false
    static let logLevel = LogLevel.error
    #endif
}

enum LogLevel {
    case verbose
    case info
    case error
    case none
}
