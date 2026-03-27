import UIKit
import UniformTypeIdentifiers
import Social

class ShareViewController: UIViewController {
    
    // MARK: - UI Components
    private let containerView: UIView = {
        let view = UIView()
        view.translatesAutoresizingMaskIntoConstraints = false
        view.backgroundColor = UIColor.systemBackground
        view.layer.cornerRadius = 16
        view.layer.shadowColor = UIColor.black.cgColor
        view.layer.shadowOpacity = 0.1
        view.layer.shadowOffset = CGSize(width: 0, height: 2)
        view.layer.shadowRadius = 8
        return view
    }()
    
    private let headerView: UIView = {
        let view = UIView()
        view.translatesAutoresizingMaskIntoConstraints = false
        view.backgroundColor = UIColor.systemOrange.withAlphaComponent(0.1)
        view.layer.cornerRadius = 16
        view.layer.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
        return view
    }()
    
    private let titleLabel: UILabel = {
        let label = UILabel()
        label.translatesAutoresizingMaskIntoConstraints = false
        label.text = "🌺 HuiHui Board"
        label.font = UIFont.systemFont(ofSize: 20, weight: .bold)
        label.textColor = .systemOrange
        label.textAlignment = .center
        return label
    }()
    
    private let subtitleLabel: UILabel = {
        let label = UILabel()
        label.translatesAutoresizingMaskIntoConstraints = false
        label.text = "Save to your thought board"
        label.font = UIFont.systemFont(ofSize: 14, weight: .medium)
        label.textColor = .secondaryLabel
        label.textAlignment = .center
        return label
    }()
    
    private let contentPreviewView: UIView = {
        let view = UIView()
        view.translatesAutoresizingMaskIntoConstraints = false
        view.backgroundColor = UIColor.systemGray6
        view.layer.cornerRadius = 12
        view.isHidden = true
        return view
    }()
    
    private let urlLabel: UILabel = {
        let label = UILabel()
        label.translatesAutoresizingMaskIntoConstraints = false
        label.font = UIFont.systemFont(ofSize: 16, weight: .medium)
        label.textColor = .label
        label.numberOfLines = 2
        label.lineBreakMode = .byTruncatingTail
        return label
    }()
    
    private let descriptionLabel: UILabel = {
        let label = UILabel()
        label.translatesAutoresizingMaskIntoConstraints = false
        label.font = UIFont.systemFont(ofSize: 14)
        label.textColor = .secondaryLabel
        label.numberOfLines = 3
        return label
    }()
    
    private let thumbnailImageView: UIImageView = {
        let imageView = UIImageView()
        imageView.translatesAutoresizingMaskIntoConstraints = false
        imageView.contentMode = .scaleAspectFill
        imageView.layer.cornerRadius = 8
        imageView.clipsToBounds = true
        imageView.backgroundColor = UIColor.systemGray5
        return imageView
    }()
    
    private let actionButton: UIButton = {
        let button = UIButton(type: .system)
        button.translatesAutoresizingMaskIntoConstraints = false
        button.setTitle("🌺 Save to HuiHui Board", for: .normal)
        button.titleLabel?.font = UIFont.systemFont(ofSize: 16, weight: .semibold)
        button.backgroundColor = UIColor.systemOrange
        button.setTitleColor(.white, for: .normal)
        button.layer.cornerRadius = 12
        button.layer.shadowColor = UIColor.systemOrange.cgColor
        button.layer.shadowOpacity = 0.3
        button.layer.shadowOffset = CGSize(width: 0, height: 2)
        button.layer.shadowRadius = 4
        return button
    }()
    
    private let loadingIndicator: UIActivityIndicatorView = {
        let indicator = UIActivityIndicatorView(style: .medium)
        indicator.translatesAutoresizingMaskIntoConstraints = false
        indicator.color = .systemOrange
        indicator.hidesWhenStopped = true
        return indicator
    }()
    
    private let statusLabel: UILabel = {
        let label = UILabel()
        label.translatesAutoresizingMaskIntoConstraints = false
        label.font = UIFont.systemFont(ofSize: 14, weight: .medium)
        label.textAlignment = .center
        label.numberOfLines = 0
        return label
    }()
    
    // MARK: - Properties
    private var sharedURL: URL?
    private var urlMetadata: URLMetadata?
    private var convexManager: ConvexManager?
    private let metadataExtractor = URLMetadataExtractor()
    
    // MARK: - Lifecycle
    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
        setupConstraints()
        setupConvexManager()
        processSharedContent()
    }
    
    // MARK: - Convex Setup
    private func setupConvexManager() {
        if let config = AppGroupManager.getConvexConfig() {
            convexManager = ConvexManager(deploymentUrl: config.deploymentURL)
            print("🌺 Share Extension: Convex initialized with shared config")
        } else {
            print("⚠️ Share Extension: No shared Convex config found")
            showError("Convex configuration not available")
        }
    }
    
    // MARK: - UI Setup
    private func setupUI() {
        view.backgroundColor = UIColor.systemBackground.withAlphaComponent(0.95)
        
        view.addSubview(containerView)
        containerView.addSubview(headerView)
        containerView.addSubview(contentPreviewView)
        containerView.addSubview(actionButton)
        containerView.addSubview(loadingIndicator)
        containerView.addSubview(statusLabel)
        
        headerView.addSubview(titleLabel)
        headerView.addSubview(subtitleLabel)
        
        contentPreviewView.addSubview(thumbnailImageView)
        contentPreviewView.addSubview(urlLabel)
        contentPreviewView.addSubview(descriptionLabel)
        
        actionButton.addTarget(self, action: #selector(saveButtonTapped), for: .touchUpInside)
    }
    
    private func setupConstraints() {
        NSLayoutConstraint.activate([
            // Container view
            containerView.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            containerView.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            containerView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            containerView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            
            // Header view
            headerView.topAnchor.constraint(equalTo: containerView.topAnchor),
            headerView.leadingAnchor.constraint(equalTo: containerView.leadingAnchor),
            headerView.trailingAnchor.constraint(equalTo: containerView.trailingAnchor),
            headerView.heightAnchor.constraint(equalToConstant: 80),
            
            // Title label
            titleLabel.centerXAnchor.constraint(equalTo: headerView.centerXAnchor),
            titleLabel.topAnchor.constraint(equalTo: headerView.topAnchor, constant: 16),
            
            // Subtitle label
            subtitleLabel.centerXAnchor.constraint(equalTo: headerView.centerXAnchor),
            subtitleLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 4),
            
            // Content preview view
            contentPreviewView.topAnchor.constraint(equalTo: headerView.bottomAnchor, constant: 16),
            contentPreviewView.leadingAnchor.constraint(equalTo: containerView.leadingAnchor, constant: 16),
            contentPreviewView.trailingAnchor.constraint(equalTo: containerView.trailingAnchor, constant: -16),
            contentPreviewView.heightAnchor.constraint(equalToConstant: 120),
            
            // Thumbnail image view
            thumbnailImageView.leadingAnchor.constraint(equalTo: contentPreviewView.leadingAnchor, constant: 12),
            thumbnailImageView.centerYAnchor.constraint(equalTo: contentPreviewView.centerYAnchor),
            thumbnailImageView.widthAnchor.constraint(equalToConstant: 80),
            thumbnailImageView.heightAnchor.constraint(equalToConstant: 80),
            
            // URL label
            urlLabel.leadingAnchor.constraint(equalTo: thumbnailImageView.trailingAnchor, constant: 12),
            urlLabel.trailingAnchor.constraint(equalTo: contentPreviewView.trailingAnchor, constant: -12),
            urlLabel.topAnchor.constraint(equalTo: contentPreviewView.topAnchor, constant: 12),
            
            // Description label
            descriptionLabel.leadingAnchor.constraint(equalTo: urlLabel.leadingAnchor),
            descriptionLabel.trailingAnchor.constraint(equalTo: urlLabel.trailingAnchor),
            descriptionLabel.topAnchor.constraint(equalTo: urlLabel.bottomAnchor, constant: 4),
            descriptionLabel.bottomAnchor.constraint(lessThanOrEqualTo: contentPreviewView.bottomAnchor, constant: -12),
            
            // Action button
            actionButton.topAnchor.constraint(equalTo: contentPreviewView.bottomAnchor, constant: 20),
            actionButton.leadingAnchor.constraint(equalTo: containerView.leadingAnchor, constant: 20),
            actionButton.trailingAnchor.constraint(equalTo: containerView.trailingAnchor, constant: -20),
            actionButton.heightAnchor.constraint(equalToConstant: 50),
            
            // Loading indicator
            loadingIndicator.centerXAnchor.constraint(equalTo: actionButton.centerXAnchor),
            loadingIndicator.centerYAnchor.constraint(equalTo: actionButton.centerYAnchor),
            
            // Status label
            statusLabel.topAnchor.constraint(equalTo: actionButton.bottomAnchor, constant: 12),
            statusLabel.leadingAnchor.constraint(equalTo: containerView.leadingAnchor, constant: 20),
            statusLabel.trailingAnchor.constraint(equalTo: containerView.trailingAnchor, constant: -20),
            statusLabel.bottomAnchor.constraint(equalTo: containerView.bottomAnchor, constant: -20)
        ])
    }
    
    // MARK: - Content Processing
    private func processSharedContent() {
        guard let extensionItems = extensionContext?.inputItems as? [NSExtensionItem] else {
            showError("No content to process")
            return
        }
        
        Task {
            for extensionItem in extensionItems {
                guard let itemProviders = extensionItem.attachments else { continue }
                
                for itemProvider in itemProviders {
                    // Check for URL
                    if itemProvider.hasItemConformingToTypeIdentifier(UTType.url.identifier) {
                        do {
                            let item = try await itemProvider.loadItem(forTypeIdentifier: UTType.url.identifier)
                            if let url = item as? URL {
                                await handleURL(url)
                                return
                            }
                        } catch {
                            print("Failed to load URL: \(error)")
                        }
                    }
                    
                    // Check for text (might contain URLs)
                    if itemProvider.hasItemConformingToTypeIdentifier(UTType.text.identifier) {
                        do {
                            let item = try await itemProvider.loadItem(forTypeIdentifier: UTType.text.identifier)
                            if let text = item as? String {
                                await handleText(text)
                                return
                            }
                        } catch {
                            print("Failed to load text: \(error)")
                        }
                    }
                }
            }
            
            await showError("No URL found in shared content")
        }
    }
    
    @MainActor
    private func handleURL(_ url: URL) async {
        sharedURL = url
        urlLabel.text = url.absoluteString
        
        // Show content preview
        contentPreviewView.isHidden = false
        
        // Extract metadata
        loadingIndicator.startAnimating()
        actionButton.isEnabled = false
        
        do {
            urlMetadata = try await metadataExtractor.extractMetadata(from: url)
            await updateUIWithMetadata()
        } catch {
            print("Failed to extract metadata: \(error)")
            // Still allow saving with basic info
        }
        
        loadingIndicator.stopAnimating()
        actionButton.isEnabled = true
    }
    
    @MainActor
    private func handleText(_ text: String) async {
        // Look for URLs in the text
        let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
        let matches = detector?.matches(in: text, options: [], range: NSRange(location: 0, length: text.utf16.count))
        
        if let firstMatch = matches?.first, let url = firstMatch.url {
            await handleURL(url)
        } else {
            await showError("No URL found in shared text")
        }
    }
    
    @MainActor
    private func updateUIWithMetadata() {
        guard let metadata = urlMetadata else { return }
        
        if let title = metadata.title {
            urlLabel.text = title
        }
        
        if let description = metadata.description {
            descriptionLabel.text = description
        }
        
        if let image = metadata.thumbnail {
            thumbnailImageView.image = image
        }
    }
    
    // MARK: - Actions
    @objc private func saveButtonTapped() {
        guard let url = sharedURL else { return }
        
        actionButton.isEnabled = false
        loadingIndicator.startAnimating()
        statusLabel.text = "Saving to HuiHui Board..."
        statusLabel.textColor = .systemOrange
        
        Task {
            do {
                let thoughtId = try await saveURLToConvex(url)
                await showSuccess(thoughtId: thoughtId)
            } catch {
                await showError("Failed to save: \(error.localizedDescription)")
            }
        }
    }
    
    private func saveURLToConvex(_ url: URL) async throws -> String {
        guard let convexManager = convexManager else {
            throw NSError(domain: "ShareExtension", code: 1, userInfo: [NSLocalizedDescriptionKey: "Convex manager not initialized"])
        }
        
        // Create a thought with the URL as content
        let content = "🌐 \(url.absoluteString)"
        
        // Create session context for the share extension
        let sessionContext = SessionContext(
            sessionId: getCurrentSessionId(),
            location: nil,
            device: getDeviceString(),
            relativePosition: 1,
            activity: "Share Extension",
            companionCount: nil,
            audioEnvironment: nil,
            emotionalTrigger: nil,
            batteryLevel: getBatteryLevel(),
            networkType: "unknown", // Could be enhanced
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
        
        return try await convexManager.addThoughtWithContext(
            content: content,
            rawTranscript: url.absoluteString,
            sessionContext: sessionContext
        )
    }
    
    @MainActor
    private func showSuccess(thoughtId: String) {
        loadingIndicator.stopAnimating()
        statusLabel.text = "✅ Saved to HuiHui Board!\nThought ID: \(thoughtId.prefix(8))..."
        statusLabel.textColor = .systemGreen
        
        actionButton.setTitle("🌺 Saved!", for: .normal)
        actionButton.backgroundColor = .systemGreen
        
        // Auto-dismiss after 2 seconds
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
            self.extensionContext?.completeRequest(returningItems: nil)
        }
    }
    
    @MainActor
    private func showError(_ message: String) {
        loadingIndicator.stopAnimating()
        statusLabel.text = "❌ \(message)"
        statusLabel.textColor = .systemRed
        
        actionButton.setTitle("🌺 Try Again", for: .normal)
        actionButton.backgroundColor = .systemRed
        actionButton.isEnabled = true
    }
    
    // MARK: - Helper Methods
    private func getCurrentSessionId() -> String {
        let thirtyMinuteInterval = 30 * 60.0
        let currentTime = Date().timeIntervalSince1970
        let sessionWindow = floor(currentTime / thirtyMinuteInterval)
        return "session-\(Int(sessionWindow))"
    }
    
    private func getDeviceString() -> String {
        return UIDevice.current.model + " " + UIDevice.current.systemVersion
    }
    
    private func getBatteryLevel() -> Float? {
        UIDevice.current.isBatteryMonitoringEnabled = true
        let batteryLevel = UIDevice.current.batteryLevel
        return batteryLevel >= 0 ? batteryLevel : nil
    }
}

// MARK: - URL Metadata Structure
struct URLMetadata {
    let title: String?
    let description: String?
    let thumbnail: UIImage?
}
