import Foundation
import UIKit

/// Extracts metadata from URLs including title, description, and thumbnails
class URLMetadataExtractor {
    
    // MARK: - Properties
    private let session = URLSession.shared
    private let timeout: TimeInterval = 10.0
    
    // MARK: - Public Methods
    
    /// Extract comprehensive metadata from a URL
    func extractMetadata(from url: URL) async throws -> URLMetadata {
        print("🔍 Extracting metadata for: \(url.absoluteString)")
        
        // Create request with timeout
        var request = URLRequest(url: url)
        request.timeoutInterval = timeout
        request.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 15_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/15.0 Mobile/15E148 Safari/604.1", forHTTPHeaderField: "User-Agent")
        
        do {
            let (data, response) = try await session.data(for: request)
            
            guard let httpResponse = response as? HTTPURLResponse,
                  httpResponse.statusCode == 200 else {
                throw URLError(.badServerResponse)
            }
            
            guard let html = String(data: data, encoding: .utf8) else {
                throw URLError(.cannotDecodeContentData)
            }
            
            return parseHTMLMetadata(html: html, baseURL: url)
            
        } catch {
            print("❌ Failed to fetch URL metadata: \(error)")
            // Return basic metadata as fallback
            return createBasicMetadata(from: url)
        }
    }
    
    // MARK: - Private Methods
    
    private func parseHTMLMetadata(html: String, baseURL: URL) -> URLMetadata {
        let title = extractTitle(from: html) ?? baseURL.host ?? "Unknown"
        let description = extractDescription(from: html)
        let thumbnailURL = extractThumbnailURL(from: html, baseURL: baseURL)
        
        return URLMetadata(
            title: title,
            description: description,
            thumbnail: nil // Will be loaded asynchronously if needed
        )
    }
    
    private func extractTitle(from html: String) -> String? {
        // Try Open Graph title first
        if let ogTitle = extractMetaContent(from: html, property: "og:title") {
            return ogTitle
        }
        
        // Try Twitter title
        if let twitterTitle = extractMetaContent(from: html, name: "twitter:title") {
            return twitterTitle
        }
        
        // Try HTML title tag
        if let title = extractTitleTag(from: html) {
            return title
        }
        
        return nil
    }
    
    private func extractDescription(from html: String) -> String? {
        // Try Open Graph description first
        if let ogDescription = extractMetaContent(from: html, property: "og:description") {
            return ogDescription
        }
        
        // Try Twitter description
        if let twitterDescription = extractMetaContent(from: html, name: "twitter:description") {
            return twitterDescription
        }
        
        // Try meta description
        if let metaDescription = extractMetaContent(from: html, name: "description") {
            return metaDescription
        }
        
        return nil
    }
    
    private func extractThumbnailURL(from html: String, baseURL: URL) -> URL? {
        // Try Open Graph image first
        if let ogImage = extractMetaContent(from: html, property: "og:image") {
            return resolveURL(ogImage, relativeTo: baseURL)
        }
        
        // Try Twitter image
        if let twitterImage = extractMetaContent(from: html, name: "twitter:image") {
            return resolveURL(twitterImage, relativeTo: baseURL)
        }
        
        // Try to find first img tag
        if let imgSrc = extractFirstImageSrc(from: html) {
            return resolveURL(imgSrc, relativeTo: baseURL)
        }
        
        return nil
    }
    
    private func extractMetaContent(from html: String, property: String) -> String? {
        let pattern = "<meta\\s+property=\"\(property)\"\\s+content=\"([^\"]+)\""
        return extractFirstMatch(from: html, pattern: pattern)
    }
    
    private func extractMetaContent(from html: String, name: String) -> String? {
        let pattern = "<meta\\s+name=\"\(name)\"\\s+content=\"([^\"]+)\""
        return extractFirstMatch(from: html, pattern: pattern)
    }
    
    private func extractTitleTag(from html: String) -> String? {
        let pattern = "<title>([^<]+)</title>"
        return extractFirstMatch(from: html, pattern: pattern)
    }
    
    private func extractFirstImageSrc(from html: String) -> String? {
        let pattern = "<img[^>]+src=\"([^\"]+)\""
        return extractFirstMatch(from: html, pattern: pattern)
    }
    
    private func extractFirstMatch(from html: String, pattern: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return nil
        }
        
        let range = NSRange(location: 0, length: html.utf16.count)
        guard let match = regex.firstMatch(in: html, options: [], range: range),
              let matchRange = Range(match.range(at: 1), in: html) else {
            return nil
        }
        
        return String(html[matchRange])
    }
    
    private func resolveURL(_ urlString: String, relativeTo baseURL: URL) -> URL? {
        if urlString.hasPrefix("http://") || urlString.hasPrefix("https://") {
            return URL(string: urlString)
        } else if urlString.hasPrefix("//") {
            return URL(string: "https:" + urlString)
        } else if urlString.hasPrefix("/") {
            return URL(string: baseURL.scheme! + "://" + baseURL.host! + urlString)
        } else {
            return URL(string: urlString, relativeTo: baseURL)
        }
    }
    
    private func createBasicMetadata(from url: URL) -> URLMetadata {
        return URLMetadata(
            title: url.host ?? "Unknown",
            description: "Shared from \(url.host ?? "unknown")",
            thumbnail: nil
        )
    }
}

// MARK: - Async Image Loading
extension URLMetadataExtractor {
    
    /// Load thumbnail image asynchronously
    func loadThumbnail(from url: URL) async -> UIImage? {
        do {
            let (data, _) = try await session.data(from: url)
            return UIImage(data: data)
        } catch {
            print("❌ Failed to load thumbnail: \(error)")
            return nil
        }
    }
}
