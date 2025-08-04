import Foundation

struct Config {
    // MARK: - Convex Configuration
    
    /// Your Convex deployment URL
    /// This matches the deployment URL from the React Native 'Olelo Ki'i app
    /// for seamless integration with the Hui Hui Mana'o system
    static let convexDeploymentURL = "https://accomplished-sandpiper-754.convex.cloud"
    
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