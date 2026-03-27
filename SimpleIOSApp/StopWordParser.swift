// StopWordParser.swift
// Parses STT stream for "Pau" and "Pau Hana" stop words

import Foundation

enum StopWord: String, CaseIterable {
    case pau = "pau"
    case pauHana = "pau hana"
    
    var action: SessionAction {
        switch self {
        case .pau: return .sendChunk
        case .pauHana: return .endSession
        }
    }
    
    var displayName: String {
        switch self {
        case .pau: return "Pau"
        case .pauHana: return "Pau Hana"
        }
    }
}

enum SessionAction {
    case sendChunk      // Send current buffer and continue listening
    case endSession     // Send final buffer and end session
}

class StopWordParser {
    // MARK: - Properties
    
    // Order matters: Check longer patterns first to avoid partial matches
    private let stopWordPatterns: [(pattern: String, word: StopWord)] = [
        // Match "pau hana" first (longer pattern) - more flexible matching
        ("\\b(pau\\s+hana|pauhana|pau-hana)\\b", .pauHana),
        // Then match "pau" alone - but not when part of "pau hana"
        ("\\bpau\\b(?!\\s*hana)", .pau)
    ]
    
    // Debounce tracking to prevent double detection
    private var lastDetectionTime: Date?
    private let debounceInterval: TimeInterval
    
    // MARK: - Initialization
    init() {
        self.debounceInterval = Config.stopWordDebounceTime
    }
    
    // MARK: - Public Methods
    
    /// Detects stop words in transcription and returns cleaned text
    /// - Parameter transcription: Raw transcription from STT
    /// - Returns: Tuple of (cleaned text, detected stop word if any)
    func parseTranscription(_ transcription: String) -> (cleanedText: String, stopWord: StopWord?) {
        guard Config.enableStopWordDetection else {
            return (transcription, nil)
        }
        
        let lowercased = transcription.lowercased()
        print("🔍 Parsing transcription: '\(transcription)'")
        
        // Check debounce
        if let lastTime = lastDetectionTime,
           Date().timeIntervalSince(lastTime) < debounceInterval {
            print("⏱ Debounce active - ignoring potential stop word")
            return (transcription, nil)
        }
        
        // Check for stop words
        for (pattern, stopWord) in stopWordPatterns {
            if let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) {
                let range = NSRange(location: 0, length: lowercased.utf16.count)
                
                if let match = regex.firstMatch(in: lowercased, options: [], range: range) {
                    print("✅ Stop word '\(stopWord.displayName)' detected with pattern: \(pattern)")
                    
                    // Update debounce tracking
                    lastDetectionTime = Date()
                    
                    // Found stop word - remove it from text
                    let cleanedText = removeStopWordFromText(lowercased, match: match, originalText: transcription)
                    
                    return (cleanedText, stopWord)
                }
            } else {
                print("⚠️ Invalid regex pattern: \(pattern)")
            }
        }
        
        // No stop word found
        return (transcription, nil)
    }
    
    /// Detects if text references previous thoughts using contextual clues
    func detectReferencesPrevious(_ text: String) -> Bool {
        let referencePatterns = [
            // Direct references to previous statements
            "\\bas\\s+i\\s+(mentioned|said|told|explained|discussed)",
            "\\breferring\\s+to\\s+(my\\s+)?previous",
            "\\blike\\s+i\\s+was\\s+saying",
            "\\bgoing\\s+back\\s+to",
            "\\bthe\\s+thing\\s+i\\s+mentioned",
            "\\bwhat\\s+i\\s+meant\\s+(was|earlier)",
            "\\bto\\s+(clarify|expand\\s+on)",
            "\\bin\\s+other\\s+words",
            
            // Continuation indicators at start
            "^(also|additionally|furthermore|moreover|similarly|likewise)\\b",
            "^(and|but|however|though|although)\\b",
            
            // Elaboration phrases
            "\\bfor\\s+example",
            "\\bsuch\\s+as",
            "\\bin\\s+particular",
            "\\bspecifically",
            
            // Memory/recall phrases
            "\\bi\\s+remember",
            "\\bthat\\s+reminds\\s+me",
            "\\bspeaking\\s+of"
        ]
        
        let lowercased = text.lowercased()
        
        for pattern in referencePatterns {
            if let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) {
                let range = NSRange(location: 0, length: lowercased.utf16.count)
                if regex.firstMatch(in: lowercased, options: [], range: range) != nil {
                    print("🔗 Reference to previous detected: pattern '\(pattern)' in '\(text.prefix(50))...'")
                    return true
                }
            }
        }
        
        return false
    }
    
    /// Analyzes the quality and completeness of a thought
    func analyzeThoughtQuality(_ text: String) -> ThoughtQuality {
        let wordCount = text.components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }.count
        
        let hasCompleteThought = text.contains(".") || text.contains("!") || text.contains("?")
        let hasPersonalPronouns = text.lowercased().contains("i ") || 
                                  text.lowercased().contains("my ") ||
                                  text.lowercased().contains("me ")
        
        if wordCount < 3 {
            return .fragment
        } else if wordCount < 8 && !hasCompleteThought {
            return .incomplete
        } else if hasPersonalPronouns && hasCompleteThought && wordCount >= 8 {
            return .complete
        } else {
            return .partial
        }
    }
    
    // MARK: - Private Methods
    
    private func removeStopWordFromText(_ processedText: String, match: NSTextCheckingResult, originalText: String) -> String {
        let nsString = processedText as NSString
        let matchRange = match.range
        
        // Get text before and after the stop word
        let beforeText = nsString.substring(to: matchRange.location)
        let afterText = nsString.substring(from: matchRange.location + matchRange.length)
        
        // Combine and clean up spacing
        let combined = (beforeText + " " + afterText)
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "  +", with: " ", options: .regularExpression)
        
        // If cleaning resulted in empty string, return original
        if combined.isEmpty {
            return originalText
        }
        
        // Try to preserve original casing where possible
        let result = combined.isEmpty ? originalText : combined
        print("🧹 Cleaned text: '\(originalText)' → '\(result)'")
        
        return result
    }
}

// MARK: - Supporting Types

enum ThoughtQuality {
    case fragment       // Very short, incomplete
    case incomplete     // Some content but not a complete thought
    case partial        // Good content but missing elements
    case complete       // Well-formed thought
    
    var description: String {
        switch self {
        case .fragment: return "Fragment"
        case .incomplete: return "Incomplete"
        case .partial: return "Partial"
        case .complete: return "Complete"
        }
    }
}

// MARK: - Debug Extensions

extension StopWordParser {
    /// Test the parser with sample inputs (for debugging)
    func runTests() {
        let testCases = [
            "I think this is great pau",
            "Hello world pau hana",
            "This is pau something else",
            "pau hana let's end this",
            "As I mentioned earlier, this is important",
            "Also, I wanted to add something",
            "Just a regular sentence"
        ]
        
        print("\n🧪 Running StopWordParser tests:")
        for testCase in testCases {
            let result = parseTranscription(testCase)
            let reference = detectReferencesPrevious(testCase)
            let quality = analyzeThoughtQuality(testCase)
            
            print("📝 Input: '\(testCase)'")
            print("   → Cleaned: '\(result.cleanedText)'")
            print("   → Stop word: \(result.stopWord?.displayName ?? "none")")
            print("   → References previous: \(reference)")
            print("   → Quality: \(quality.description)")
            print("")
        }
    }
}