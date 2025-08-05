import Foundation

struct Config {
    // MARK: - Convex Configuration
    
    /// Your Convex deployment URL (Updated to flexible-cat-284 deployment)
    static let convexDeploymentURL = "https://flexible-cat-284.convex.cloud"
    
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
