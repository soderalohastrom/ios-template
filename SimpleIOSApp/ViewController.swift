import UIKit
import Speech
import AVFoundation

class ViewController: UIViewController {
    
    // MARK: - UI Components
    private let titleLabel: UILabel = {
        let label = UILabel()
        label.translatesAutoresizingMaskIntoConstraints = false
        label.text = "Voice to Text"
        label.font = UIFont.systemFont(ofSize: 28, weight: .bold)
        label.textAlignment = .center
        label.numberOfLines = 0
        return label
    }()
    
    private let instructionLabel: UILabel = {
        let label = UILabel()
        label.translatesAutoresizingMaskIntoConstraints = false
        label.text = "Tap the microphone button and speak"
        label.font = UIFont.systemFont(ofSize: 16, weight: .medium)
        label.textAlignment = .center
        label.textColor = .systemGray
        label.numberOfLines = 0
        return label
    }()
    
    private let recordButton: UIButton = {
        let button = UIButton(type: .system)
        button.translatesAutoresizingMaskIntoConstraints = false
        button.setTitle("🎤", for: .normal)
        button.titleLabel?.font = UIFont.systemFont(ofSize: 48)
        button.backgroundColor = .systemBlue
        button.setTitleColor(.white, for: .normal)
        button.layer.cornerRadius = 50
        button.layer.shadowColor = UIColor.black.cgColor
        button.layer.shadowOpacity = 0.2
        button.layer.shadowOffset = CGSize(width: 0, height: 4)
        button.layer.shadowRadius = 8
        return button
    }()
    
    private let statusLabel: UILabel = {
        let label = UILabel()
        label.translatesAutoresizingMaskIntoConstraints = false
        label.text = "Ready to record"
        label.font = UIFont.systemFont(ofSize: 14, weight: .medium)
        label.textAlignment = .center
        label.textColor = .systemGray2
        return label
    }()
    
    private let textView: UITextView = {
        let textView = UITextView()
        textView.translatesAutoresizingMaskIntoConstraints = false
        textView.font = UIFont.systemFont(ofSize: 16)
        textView.backgroundColor = .systemBackground
        textView.layer.borderColor = UIColor.systemGray4.cgColor
        textView.layer.borderWidth = 1
        textView.layer.cornerRadius = 12
        textView.text = "Your transcribed text will appear here..."
        textView.textColor = .placeholderText
        textView.isEditable = false
        textView.textContainerInset = UIEdgeInsets(top: 16, left: 16, bottom: 16, right: 16)
        return textView
    }()
    
    private let clearButton: UIButton = {
        let button = UIButton(type: .system)
        button.translatesAutoresizingMaskIntoConstraints = false
        button.setTitle("Clear Text", for: .normal)
        button.titleLabel?.font = UIFont.systemFont(ofSize: 16, weight: .medium)
        button.backgroundColor = .systemGray5
        button.setTitleColor(.label, for: .normal)
        button.layer.cornerRadius = 8
        return button
    }()
    
    private let statusBadge: UILabel = {
        let label = UILabel()
        label.translatesAutoresizingMaskIntoConstraints = false
        label.text = "Waiting..."
        label.font = UIFont.systemFont(ofSize: 12, weight: .medium)
        label.textAlignment = .center
        label.backgroundColor = .systemGray5
        label.textColor = .secondaryLabel
        label.layer.cornerRadius = 12
        label.clipsToBounds = true
        label.alpha = 0.8
        return label
    }()
    
    // MARK: - Speech Recognition Properties
    private let speechRecognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private let audioEngine = AVAudioEngine()
    
    private var isRecording = false
    
    // MARK: - Convex Integration
    private var convexManager: ConvexManager?
    private var currentTranscriptionText: String = ""
    private var hasSubmittedToConvex: Bool = false
    
    // MARK: - Lifecycle
    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
        setupConvex()
        requestPermissions()
    }
    
    // MARK: - Convex Setup
    private func setupConvex() {
        print("🔧 Setting up Convex...")
        print("🔗 Config URL: '\(Config.convexDeploymentURL)'")
        
        // Initialize Convex manager with deployment URL from Config
        if Config.convexDeploymentURL != "https://your-deployment-url.convex.cloud" {
            convexManager = ConvexManager(deploymentUrl: Config.convexDeploymentURL)
            print("✅ Convex initialized successfully with URL: \(Config.convexDeploymentURL)")
            print("🆔 ConvexManager created: \(convexManager != nil)")
        } else {
            print("⚠️ Convex not initialized. Please update Config.convexDeploymentURL with your actual deployment URL.")
            print("Run 'npx convex dev' to get your deployment URL.")
        }
    }
    
    // MARK: - UI Setup
    private func setupUI() {
        view.backgroundColor = .systemBackground
        
        view.addSubview(statusBadge)
        view.addSubview(titleLabel)
        view.addSubview(instructionLabel)
        view.addSubview(recordButton)
        view.addSubview(statusLabel)
        view.addSubview(textView)
        view.addSubview(clearButton)
        
        recordButton.addTarget(self, action: #selector(recordButtonTapped), for: .touchUpInside)
        clearButton.addTarget(self, action: #selector(clearButtonTapped), for: .touchUpInside)
        
        NSLayoutConstraint.activate([
            // Status Badge (top center)
            statusBadge.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8),
            statusBadge.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            statusBadge.widthAnchor.constraint(equalToConstant: 100),
            statusBadge.heightAnchor.constraint(equalToConstant: 24),
            
            // Title
            titleLabel.topAnchor.constraint(equalTo: statusBadge.bottomAnchor, constant: 12),
            titleLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            titleLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            
            // Instruction
            instructionLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 8),
            instructionLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            instructionLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            
            // Record Button
            recordButton.topAnchor.constraint(equalTo: instructionLabel.bottomAnchor, constant: 40),
            recordButton.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            recordButton.widthAnchor.constraint(equalToConstant: 100),
            recordButton.heightAnchor.constraint(equalToConstant: 100),
            
            // Status Label
            statusLabel.topAnchor.constraint(equalTo: recordButton.bottomAnchor, constant: 16),
            statusLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            statusLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            
            // Text View
            textView.topAnchor.constraint(equalTo: statusLabel.bottomAnchor, constant: 30),
            textView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            textView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            textView.bottomAnchor.constraint(equalTo: clearButton.topAnchor, constant: -20),
            
            // Clear Button
            clearButton.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            clearButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            clearButton.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -20),
            clearButton.heightAnchor.constraint(equalToConstant: 50)
        ])
    }
    
    // MARK: - Permissions
    private func requestPermissions() {
        SFSpeechRecognizer.requestAuthorization { [weak self] authStatus in
            DispatchQueue.main.async {
                switch authStatus {
                case .authorized:
                    self?.requestMicrophonePermission()
                case .denied, .restricted, .notDetermined:
                    self?.showPermissionAlert(title: "Speech Recognition Permission", message: "Please enable speech recognition in Settings to use this feature.")
                @unknown default:
                    break
                }
            }
        }
    }
    
    private func requestMicrophonePermission() {
        AVAudioSession.sharedInstance().requestRecordPermission { [weak self] granted in
            DispatchQueue.main.async {
                if !granted {
                    self?.showPermissionAlert(title: "Microphone Permission", message: "Please enable microphone access in Settings to use voice input.")
                }
            }
        }
    }
    
    private func showPermissionAlert(title: String, message: String) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Settings", style: .default) { _ in
            if let settingsURL = URL(string: UIApplication.openSettingsURLString) {
                UIApplication.shared.open(settingsURL)
            }
        })
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        present(alert, animated: true)
    }
    
    // MARK: - Speech Recognition
    @objc private func recordButtonTapped() {
        if isRecording {
            stopRecording()
        } else {
            startRecording()
        }
    }
    
    private func startRecording() {
        // Reset submission flag for new recording
        hasSubmittedToConvex = false
        currentTranscriptionText = ""
        
        // Cancel any existing task
        recognitionTask?.cancel()
        recognitionTask = nil
        
        // Configure audio session
        let audioSession = AVAudioSession.sharedInstance()
        do {
            try audioSession.setCategory(.record, mode: .measurement, options: .duckOthers)
            try audioSession.setActive(true, options: .notifyOthersOnDeactivation)
        } catch {
            print("Audio session setup failed: \(error)")
            return
        }
        
        // Create recognition request
        recognitionRequest = SFSpeechAudioBufferRecognitionRequest()
        guard let recognitionRequest = recognitionRequest else {
            print("Unable to create recognition request")
            return
        }
        
        recognitionRequest.shouldReportPartialResults = true
        
        // Create recognition task
        recognitionTask = speechRecognizer?.recognitionTask(with: recognitionRequest) { [weak self] result, error in
            DispatchQueue.main.async {
                if let result = result {
                    let transcribedText = result.bestTranscription.formattedString
                    print("🎙️ STT result: '\(transcribedText)' (isFinal: \(result.isFinal))")
                    self?.updateTextView(with: transcribedText)
                    
                    // Store the current transcription for sending to Convex
                    self?.currentTranscriptionText = transcribedText
                    
                    // If it's a final result, send to Convex (only once)
                    if result.isFinal && self?.hasSubmittedToConvex == false {
                        print("🔚 Auto-final result - sending to Convex")
                        self?.sendTranscriptionToConvex(transcribedText)
                        self?.hasSubmittedToConvex = true
                    }
                }
                
                if let error = error {
                    print("❌ STT error: \(error)")
                }
                
                if error != nil || result?.isFinal == true {
                    print("🔄 Calling stopRecording from recognition callback")
                    self?.stopRecording()
                }
            }
        }
        
        // Start audio engine
        let inputNode = audioEngine.inputNode
        let recordingFormat = inputNode.outputFormat(forBus: 0)
        
        inputNode.installTap(onBus: 0, bufferSize: 1024, format: recordingFormat) { buffer, _ in
            recognitionRequest.append(buffer)
        }
        
        audioEngine.prepare()
        
        do {
            try audioEngine.start()
            isRecording = true
            updateUI(recording: true)
        } catch {
            print("Audio engine start failed: \(error)")
        }
    }
    
    private func stopRecording() {
        print("🛑 stopRecording() called")
        print("🔍 currentTranscriptionText: '\(currentTranscriptionText)'")
        print("🔍 hasSubmittedToConvex: \(hasSubmittedToConvex)")
        print("🔍 currentTranscriptionText.isEmpty: \(currentTranscriptionText.isEmpty)")
        
        audioEngine.stop()
        audioEngine.inputNode.removeTap(onBus: 0)
        
        recognitionRequest?.endAudio()
        recognitionRequest = nil
        recognitionTask = nil
        
        isRecording = false
        updateUI(recording: false)
        
        // Send final transcription to Convex if we have text and haven't sent yet
        if !currentTranscriptionText.isEmpty && !hasSubmittedToConvex {
            print("✅ Conditions met - calling sendTranscriptionToConvex")
            sendTranscriptionToConvex(currentTranscriptionText)
            hasSubmittedToConvex = true
        } else {
            print("❌ Convex send skipped - conditions not met:")
            print("   - Text empty: \(currentTranscriptionText.isEmpty)")
            print("   - Already submitted: \(hasSubmittedToConvex)")
        }
    }
    
    private func updateTextView(with text: String) {
        if textView.textColor == .placeholderText {
            textView.text = ""
            textView.textColor = .label
        }
        textView.text = text
    }
    
    private func updateUI(recording: Bool) {
        if recording {
            updateAppState(.recording)
        } else {
            updateAppState(.waiting)
        }
    }
    
    private enum AppState {
        case waiting
        case recording
        case sending
    }
    
    private func updateAppState(_ state: AppState) {
        // Update status badge
        switch state {
        case .waiting:
            statusBadge.text = "Waiting..."
            statusBadge.backgroundColor = .systemGray5
            statusBadge.textColor = .secondaryLabel
            
            // Update microphone button
            recordButton.setTitle("🎤", for: .normal)
            recordButton.backgroundColor = .systemBlue
            recordButton.layer.removeAllAnimations()
            
            statusLabel.text = "Ready to record"
            statusLabel.textColor = .systemGray2
            
        case .recording:
            statusBadge.text = "Recording..."
            statusBadge.backgroundColor = .systemRed.withAlphaComponent(0.2)
            statusBadge.textColor = .systemRed
            
            // Update microphone button
            recordButton.setTitle("⏹", for: .normal)
            recordButton.backgroundColor = .systemRed
            recordButton.layer.removeAllAnimations()
            
            statusLabel.text = "Recording... Tap to stop"
            statusLabel.textColor = .systemRed
            
        case .sending:
            statusBadge.text = "Sending..."
            statusBadge.backgroundColor = .systemBlue.withAlphaComponent(0.2)
            statusBadge.textColor = .systemBlue
            
            // Update microphone button with shimmer
            recordButton.setTitle("📤", for: .normal)
            recordButton.backgroundColor = .systemBlue
            addShimmerEffect(to: recordButton)
            
            statusLabel.text = "Syncing with Convex..."
            statusLabel.textColor = .systemBlue
        }
    }
    
    private func addShimmerEffect(to view: UIView) {
        let shimmer = CAGradientLayer()
        shimmer.colors = [
            UIColor.white.withAlphaComponent(0.0).cgColor,
            UIColor.white.withAlphaComponent(0.3).cgColor,
            UIColor.white.withAlphaComponent(0.0).cgColor
        ]
        shimmer.locations = [0, 0.5, 1]
        shimmer.startPoint = CGPoint(x: 0, y: 0.5)
        shimmer.endPoint = CGPoint(x: 1, y: 0.5)
        shimmer.frame = view.bounds
        
        let animation = CABasicAnimation(keyPath: "transform.translation.x")
        animation.duration = 1.5
        animation.repeatCount = .infinity
        animation.fromValue = -view.frame.width
        animation.toValue = view.frame.width
        
        shimmer.add(animation, forKey: "shimmer")
        view.layer.addSublayer(shimmer)
    }
    
    @objc private func clearButtonTapped() {
        textView.text = "Your transcribed text will appear here..."
        textView.textColor = .placeholderText
        currentTranscriptionText = ""
        hasSubmittedToConvex = false
    }
    
    // MARK: - Convex Integration Methods
    
    private func sendTranscriptionToConvex(_ text: String) {
        print("📤 sendTranscriptionToConvex called with text: '\(text)'")
        print("🔍 ConvexManager exists: \(convexManager != nil)")
        
        guard let convexManager = convexManager, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            print("❌ ConvexManager not initialized or text is empty")
            print("   - ConvexManager: \(convexManager != nil)")
            print("   - Text empty: \(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)")
            return
        }
        
        // Show sending state immediately with shimmer
        print("✨ Setting sending state with shimmer")
        DispatchQueue.main.async {
            self.updateAppState(.sending)
        }
        
        // Send to Convex asynchronously
        Task {
            do {
                let thoughtId = try await convexManager.addThought(with: text, rawTranscript: text)
                print("Successfully sent transcription to Convex. thoughtId=\(thoughtId). Text: \(text.prefix(50))...")
                
                // Optional verification: fetch and print processed thoughts (limit 10)
                do {
                    let thoughts = try await convexManager.getProcessedThoughts(limit: 10)
                    print("Recent processed thoughts (\(thoughts.count)):")
                    for t in thoughts.prefix(10) {
                        print("- [\(t.id)] \(t.content)")
                        if let zone = t.hawaiianZone {
                            print("  Zone: \(zone) (confidence: \(t.zoneConfidence ?? 0.0))")
                        }
                        if let isTodo = t.isTodo, isTodo {
                            let action = t.todoAction ?? "N/A"
                            let deadline = t.todoDeadline ?? "N/A"
                            print("  Todo: \(action) by \(deadline)")
                        }
                    }
                } catch {
                    print("Fetching processed thoughts failed: \(error)")
                }
                
                DispatchQueue.main.async {
                    // Show success indicator and return to waiting state
                    self.updateAppState(.waiting)
                    self.statusLabel.text = "✅ Text saved to database"
                    
                    // Reset status after 2 seconds
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                        if !self.isRecording {
                            self.statusLabel.text = "Ready to record"
                        }
                    }
                }
                
            } catch {
                print("Failed to send transcription to Convex: \(error)")
                
                DispatchQueue.main.async {
                    // Show error indicator and return to waiting state
                    self.updateAppState(.waiting)
                    self.statusLabel.text = "❌ Failed to save to database"
                    self.statusLabel.textColor = .systemRed
                    
                    // Reset status after 3 seconds
                    DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) {
                        self.statusLabel.textColor = .systemGray2
                        if !self.isRecording {
                            self.statusLabel.text = "Ready to record"
                        }
                    }
                }
            }
        }
    }
}
