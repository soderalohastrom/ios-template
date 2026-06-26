import UIKit
import Speech
import AVFoundation

class ViewController: UIViewController, WakeWordManagerDelegate {
    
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
    
    private let handsFreeToggle: UISwitch = {
        let toggle = UISwitch()
        toggle.translatesAutoresizingMaskIntoConstraints = false
        toggle.isOn = false
        toggle.onTintColor = .systemOrange
        return toggle
    }()
    
    private let handsFreeLabel: UILabel = {
        let label = UILabel()
        label.translatesAutoresizingMaskIntoConstraints = false
        label.text = "Hands-Free Mode"
        label.font = UIFont.systemFont(ofSize: 14, weight: .medium)
        label.textColor = .label
        return label
    }()
    
    private let modeStatusLabel: UILabel = {
        let label = UILabel()
        label.translatesAutoresizingMaskIntoConstraints = false
        label.text = "Manual Mode"
        label.font = UIFont.systemFont(ofSize: 12, weight: .regular)
        label.textColor = .systemGray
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
    
    // MARK: - Dual-Mode System
    private var wakeWordManager: WakeWordManager?
    private var stopWordParser: StopWordParser?
    private var isHandsFreeMode: Bool = false
    
    private enum HandsFreeState {
        case standby        // Waiting for "Hui Hui"
        case listening      // Recording after "Hui Hui"
        case processing     // Processing "Pau" commands
    }
    
    private var handsFreeState: HandsFreeState = .standby
    
    // MARK: - Lifecycle
    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
        setupConvex()
        setupDualModeSystem()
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
            
            // Share configuration with Share Extension
            AppGroupManager.shareConvexConfig(
                deploymentURL: Config.convexDeploymentURL,
                accessKey: Config.picovoiceAccessKey
            )
            print("🌺 Configuration shared with Share Extension")
        } else {
            print("⚠️ Convex not initialized. Please update Config.convexDeploymentURL with your actual deployment URL.")
            print("Run 'npx convex dev' to get your deployment URL.")
        }
    }
    
    // MARK: - Dual-Mode System Setup
    private func setupDualModeSystem() {
        print("🎯 Setting up dual-mode system...")

        if Config.enableWakeWordDetection {
            wakeWordManager = WakeWordManager()
            wakeWordManager?.delegate = self
        } else {
            wakeWordManager = nil
            handsFreeToggle.isOn = false
            handsFreeToggle.isEnabled = false
            handsFreeToggle.alpha = 0.5
            handsFreeLabel.text = "Hands-Free Mode (disabled for testing)"
            modeStatusLabel.text = "Manual Mode"
        }

        // Initialize stop word parser
        stopWordParser = StopWordParser()
        
        print("✅ Dual-mode system initialized")
    }
    
    // MARK: - UI Setup
    private func setupUI() {
        view.backgroundColor = .systemBackground
        
        view.addSubview(statusBadge)
        view.addSubview(titleLabel)
        view.addSubview(instructionLabel)
        view.addSubview(handsFreeLabel)
        view.addSubview(handsFreeToggle)
        view.addSubview(modeStatusLabel)
        view.addSubview(recordButton)
        view.addSubview(statusLabel)
        view.addSubview(textView)
        view.addSubview(clearButton)
        
        recordButton.addTarget(self, action: #selector(recordButtonTapped), for: .touchUpInside)
        clearButton.addTarget(self, action: #selector(clearButtonTapped), for: .touchUpInside)
        handsFreeToggle.addTarget(self, action: #selector(handsFreeToggleTapped), for: .valueChanged)
        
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
            
            // Hands-Free Mode Controls
            handsFreeLabel.topAnchor.constraint(equalTo: instructionLabel.bottomAnchor, constant: 20),
            handsFreeLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            
            handsFreeToggle.centerYAnchor.constraint(equalTo: handsFreeLabel.centerYAnchor),
            handsFreeToggle.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            
            modeStatusLabel.topAnchor.constraint(equalTo: handsFreeLabel.bottomAnchor, constant: 4),
            modeStatusLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            modeStatusLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            
            // Record Button
            recordButton.topAnchor.constraint(equalTo: modeStatusLabel.bottomAnchor, constant: 30),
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
        convexManager?.beginManualSession()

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
        case handsFreeStandby
        case handsFreeListening
        case handsFreeProcessing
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
            
        case .handsFreeStandby:
            statusBadge.text = "Standby..."
            statusBadge.backgroundColor = .systemOrange.withAlphaComponent(0.2)
            statusBadge.textColor = .systemOrange
            
            // Update microphone button - inactive/waiting state
            recordButton.setTitle("👂", for: .normal)
            recordButton.backgroundColor = .systemOrange
            recordButton.layer.removeAllAnimations()
            
            statusLabel.text = "Say \"Hui Hui\" to start"
            statusLabel.textColor = .systemOrange
            
        case .handsFreeListening:
            statusBadge.text = "Listening..."
            statusBadge.backgroundColor = .systemGreen.withAlphaComponent(0.2)
            statusBadge.textColor = .systemGreen
            
            // Update microphone button - active listening
            recordButton.setTitle("🟢", for: .normal)
            recordButton.backgroundColor = .systemGreen
            recordButton.layer.removeAllAnimations()
            
            statusLabel.text = "Listening... Say \"Pau\" to send or \"Pau Hana\" to stop"
            statusLabel.textColor = .systemGreen
            
        case .handsFreeProcessing:
            statusBadge.text = "Processing..."
            statusBadge.backgroundColor = .systemPurple.withAlphaComponent(0.2)
            statusBadge.textColor = .systemPurple
            
            // Update microphone button - processing
            recordButton.setTitle("⚙️", for: .normal)
            recordButton.backgroundColor = .systemPurple
            addShimmerEffect(to: recordButton)
            
            statusLabel.text = "Processing stop word command..."
            statusLabel.textColor = .systemPurple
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
    
    @objc private func handsFreeToggleTapped() {
        guard Config.enableWakeWordDetection else {
            handsFreeToggle.setOn(false, animated: true)
            isHandsFreeMode = false
            modeStatusLabel.text = "Manual Mode"
            updateInstructionText()
            return
        }

        isHandsFreeMode = handsFreeToggle.isOn
        
        if isHandsFreeMode {
            // Switch to hands-free mode
            print("🎯 Switching to Hands-Free Mode")
            modeStatusLabel.text = "Hands-Free Mode - Standby"
            updateInstructionText()
            
            // Disable manual recording button in hands-free mode
            recordButton.isUserInteractionEnabled = false
            recordButton.alpha = 0.6
            
            // Start wake word detection
            wakeWordManager?.startListening()
            updateAppState(.handsFreeStandby)
            handsFreeState = .standby
            
        } else {
            // Switch to manual mode
            print("👆 Switching to Manual Mode")
            modeStatusLabel.text = "Manual Mode"
            updateInstructionText()
            
            // Re-enable manual recording button
            recordButton.isUserInteractionEnabled = true
            recordButton.alpha = 1.0
            
            // Stop wake word detection
            wakeWordManager?.stopListening()
            
            // Stop any ongoing recording if in hands-free mode
            if isRecording {
                stopRecording()
            }
            
            updateAppState(.waiting)
        }
    }
    
    private func updateInstructionText() {
        if Config.enableWakeWordDetection && isHandsFreeMode {
            instructionLabel.text = "Say \"Hui Hui\" to start, \"Pau\" to send, \"Pau Hana\" to stop"
        } else {
            instructionLabel.text = "Tap the microphone button and speak"
        }
    }
    
    // MARK: - Convex Integration Methods
    
    private func sendTranscriptionToConvex(_ text: String) {
        Task {
            _ = try? await sendTranscriptionToConvexAsync(text)
        }
    }

    @discardableResult
    private func sendTranscriptionToConvexAsync(_ text: String) async throws -> String? {
        print("📤 sendTranscriptionToConvex called with text: '\(text)'")
        print("🔍 ConvexManager exists: \(convexManager != nil)")
        
        guard let convexManager = convexManager, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            print("❌ ConvexManager not initialized or text is empty")
            print("   - ConvexManager: \(convexManager != nil)")
            print("   - Text empty: \(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)")
            return nil
        }
        
        // Show sending state immediately with shimmer
        print("✨ Setting sending state with shimmer")
        DispatchQueue.main.async {
            self.updateAppState(.sending)
        }
        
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
                self.updateAppState(.waiting)
                self.statusLabel.text = "✅ Text saved to database"
                DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                    if !self.isRecording {
                        self.statusLabel.text = "Ready to record"
                    }
                }
            }
            return thoughtId

        } catch {
            print("Failed to send transcription to Convex: \(error)")

            DispatchQueue.main.async {
                self.updateAppState(.waiting)
                self.statusLabel.text = "❌ Failed to save to database"
                self.statusLabel.textColor = .systemRed
                DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) {
                    self.statusLabel.textColor = .systemGray2
                    if !self.isRecording {
                        self.statusLabel.text = "Ready to record"
                    }
                }
            }
            throw error
        }
    }

    private func endCurrentSessionInConvex(triggerSource: String = "pau_hana") {
        guard let convexManager = convexManager else {
            print("❌ ConvexManager not initialized for endSession")
            return
        }

        Task {
            do {
                let closureId = try await convexManager.endSession(
                    sessionId: convexManager.currentSessionId,
                    triggerSource: triggerSource
                )
                print("🏁 Successfully ended Convex session: \(closureId)")
                convexManager.endManualSession()
            } catch {
                print("❌ Failed to end Convex session: \(error)")
            }
        }
    }
    
    // MARK: - WakeWordManagerDelegate
    
    func huiHuiDetected() {
        print("🎯 'Hui Hui' detected - starting hands-free recording")
        guard isHandsFreeMode && handsFreeState == .standby else {
            print("⚠️ Wake word detected but not in hands-free standby mode")
            return
        }
        
        // Transition to listening state
        handsFreeState = .listening
        modeStatusLabel.text = "Hands-Free Mode - Listening"
        updateAppState(.handsFreeListening)
        
        // Start recording
        startHandsFreeRecording()
    }
    
    func wakeWordManagerDidStart() {
        print("👂 Wake word detection started")
    }
    
    func wakeWordManagerDidStop() {
        print("⏹ Wake word detection stopped")
    }
    
    func wakeWordManagerError(_ error: Error) {
        print("❌ Wake word detection error: \(error)")
        // Could show error to user or fall back to manual mode
    }
    
    // MARK: - Hands-Free Recording Methods
    
    private func startHandsFreeRecording() {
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
        
        // Create recognition task with stop word detection
        recognitionTask = speechRecognizer?.recognitionTask(with: recognitionRequest) { [weak self] result, error in
            DispatchQueue.main.async {
                if let result = result {
                    let transcribedText = result.bestTranscription.formattedString
                    print("🎙️ Hands-free STT result: '\(transcribedText)' (isFinal: \(result.isFinal))")
                    self?.updateTextView(with: transcribedText)
                    
                    // Store the current transcription
                    self?.currentTranscriptionText = transcribedText
                    
                    // Check for stop words
                    if let parser = self?.stopWordParser {
                        let parseResult = parser.parseTranscription(transcribedText)
                        
                        if let stopWord = parseResult.stopWord {
                            print("🛑 Stop word detected: \(stopWord.displayName)")
                            self?.handleStopWord(stopWord, cleanedText: parseResult.cleanedText)
                            return
                        }
                    }
                }
                
                if let error = error {
                    print("❌ Hands-free STT error: \(error)")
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
        } catch {
            print("Audio engine start failed: \(error)")
        }
    }
    
    private func handleStopWord(_ stopWord: StopWord, cleanedText: String) {
        print("🔄 Processing stop word: \(stopWord.displayName)")
        updateAppState(.handsFreeProcessing)
        handsFreeState = .processing
        
        switch stopWord.action {
        case .sendChunk:
            // "Pau" - Send current text and continue listening
            print("📤 Pau detected - sending chunk and continuing")
            
            if !cleanedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                sendTranscriptionToConvex(cleanedText)
            }
            
            // Clear text view and continue listening
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                self.textView.text = "Your transcribed text will appear here..."
                self.textView.textColor = .placeholderText
                self.currentTranscriptionText = ""
                self.hasSubmittedToConvex = false
                
                // Return to listening state
                self.handsFreeState = .listening
                self.modeStatusLabel.text = "Hands-Free Mode - Listening"
                self.updateAppState(.handsFreeListening)
                
                // Continue recording
                self.startHandsFreeRecording()
            }
            
        case .endSession:
            // "Pau Hana" - Send final text and return to standby
            print("🏁 Pau Hana detected - ending session")
            
            // Stop current recording
            self.stopHandsFreeRecording()
            
            Task {
                if !cleanedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    do {
                        try await self.sendTranscriptionToConvexAsync(cleanedText)
                    } catch {
                        print("❌ Failed to send final Pau Hana chunk: \(error)")
                    }
                }
                self.endCurrentSessionInConvex()
            }
            
            // Return to standby after a brief delay
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                self.handsFreeState = .standby
                self.modeStatusLabel.text = "Hands-Free Mode - Standby"
                self.updateAppState(.handsFreeStandby)
                
                // Clear text view
                self.textView.text = "Your transcribed text will appear here..."
                self.textView.textColor = .placeholderText
                self.currentTranscriptionText = ""
                self.hasSubmittedToConvex = false
            }
        }
    }
    
    private func stopHandsFreeRecording() {
        audioEngine.stop()
        if audioEngine.inputNode.numberOfInputs > 0 {
            audioEngine.inputNode.removeTap(onBus: 0)
        }
        
        recognitionRequest?.endAudio()
        recognitionRequest = nil
        recognitionTask = nil
        
        isRecording = false
    }
}
