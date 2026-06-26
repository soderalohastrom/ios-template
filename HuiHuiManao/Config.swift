import Foundation

struct Config {
    // MARK: - Convex Configuration
    
    /// Active Convex deployment URL for hui-hui-core session processing (thoughtsCore)
    static let convexDeploymentURL = "https://aware-lobster-780.convex.cloud"

    /// Audio Convex deployment URL for huihui-audio clip storage (audioClips)
    static let audioConvexDeploymentURL = "https://limitless-otter-155.convex.cloud"
    
    // MARK: - Picovoice Configuration
    
    /// Picovoice Access Key for wake word detection
    static let picovoiceAccessKey = "qFEWzS2aoHrPPDJzimJ4A3yysPsDgT5XPujtS4yQ9iO4ELFaEpzVNg=="
    
    /// Wake word sensitivity (0.0 - 1.0, higher = more sensitive)
    static let wakeWordSensitivity: Float = 0.5

    /// Enable Porcupine wake word detection. Keep this off for basic mic-driven testing.
    static let enableWakeWordDetection = false
    
    // MARK: - Stop Word Configuration
    
    /// Enable detection of "Pau" and "Pau Hana" in STT stream
    static let enableStopWordDetection = true
    
    /// Debounce time to prevent double detection
    static let stopWordDebounceTime: TimeInterval = 0.5

    // MARK: - Speech Engine Configuration

    /// Prefer on-device speech recognition (private, works offline, slightly less accurate)
    static let preferOnDeviceSpeech = true

    /// Locale for speech recognition
    static let speechLocale = Locale(identifier: "en-US")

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
