import Foundation
import UIKit

/// Manages shared data between the main app and extensions using App Groups.
struct AppGroupManager {
    private static let defaultAppGroupIdentifier = "group.com.paumalu.huiHuiBoard"

    private enum Keys {
        static let convexDeploymentURL = "convexDeploymentURL"
        static let picovoiceAccessKey = "picovoiceAccessKey"
        static let lastSharedURL = "lastSharedURL"
        static let lastSharedTimestamp = "lastSharedTimestamp"
    }

    private static var appGroupIdentifier: String? {
        if let identifier = Bundle.main.object(forInfoDictionaryKey: "AppGroupIdentifier") as? String,
           !identifier.isEmpty {
            return identifier
        }

        return defaultAppGroupIdentifier
    }

    private static var sharedDefaults: UserDefaults {
        if let suiteName = appGroupIdentifier, let defaults = UserDefaults(suiteName: suiteName) {
            return defaults
        }

        return .standard
    }

    // MARK: - Configuration Sharing

    static func shareConvexConfig(deploymentURL: String, accessKey: String) {
        let defaults = sharedDefaults
        defaults.set(deploymentURL, forKey: Keys.convexDeploymentURL)
        defaults.set(accessKey, forKey: Keys.picovoiceAccessKey)
        defaults.synchronize()
    }

    static func getConvexConfig() -> (deploymentURL: String, accessKey: String)? {
        let defaults = sharedDefaults
        guard let deploymentURL = defaults.string(forKey: Keys.convexDeploymentURL),
              let accessKey = defaults.string(forKey: Keys.picovoiceAccessKey) else {
            return nil
        }

        return (deploymentURL: deploymentURL, accessKey: accessKey)
    }

    // MARK: - URL Sharing

    static func storeSharedURL(_ url: URL, metadata: URLMetadata? = nil) {
        let defaults = sharedDefaults
        defaults.set(url.absoluteString, forKey: Keys.lastSharedURL)
        defaults.set(Date().timeIntervalSince1970, forKey: Keys.lastSharedTimestamp)

        if let metadata = metadata {
            if let title = metadata.title {
                defaults.set(title, forKey: "\(Keys.lastSharedURL)_title")
            }
            if let description = metadata.description {
                defaults.set(description, forKey: "\(Keys.lastSharedURL)_description")
            }
        }

        defaults.synchronize()
    }

    static func getLastSharedURL() -> (url: URL, timestamp: Date, metadata: URLMetadata?)? {
        let defaults = sharedDefaults
        guard let urlString = defaults.string(forKey: Keys.lastSharedURL),
              let url = URL(string: urlString) else {
            return nil
        }

        let timestamp = defaults.double(forKey: Keys.lastSharedTimestamp)
        let date = Date(timeIntervalSince1970: timestamp)

        let metadata = URLMetadata(
            title: defaults.string(forKey: "\(Keys.lastSharedURL)_title"),
            description: defaults.string(forKey: "\(Keys.lastSharedURL)_description"),
            thumbnail: nil as UIImage?
        )

        return (url: url, timestamp: date, metadata: metadata)
    }

    static func clearLastSharedURL() {
        let defaults = sharedDefaults
        defaults.removeObject(forKey: Keys.lastSharedURL)
        defaults.removeObject(forKey: Keys.lastSharedTimestamp)
        defaults.removeObject(forKey: "\(Keys.lastSharedURL)_title")
        defaults.removeObject(forKey: "\(Keys.lastSharedURL)_description")
        defaults.synchronize()
    }

    // MARK: - Notification Center

    static func notifyURLShared(_ url: URL) {
        NotificationCenter.default.post(
            name: .urlShared,
            object: nil,
            userInfo: ["url": url]
        )
    }

    static func notifyURLProcessed(_ url: URL) {
        NotificationCenter.default.post(
            name: .urlProcessed,
            object: nil,
            userInfo: ["url": url]
        )
    }
}

extension Notification.Name {
    static let urlShared = Notification.Name("urlShared")
    static let urlProcessed = Notification.Name("urlProcessed")
}

struct URLMetadata {
    let title: String?
    let description: String?
    let thumbnail: UIImage?
}
