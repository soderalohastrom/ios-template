import UIKit
import Speech
import AVFoundation

class ModernRecordingViewController: UIViewController {
    
    // MARK: - UI Components
    
    private let menuButton: UIButton = {
        let button = UIButton(type: .system)
        button.translatesAutoresizingMaskIntoConstraints = false
        button.setImage(UIImage(systemName: "line.3.horizontal"), for: .normal)
        button.tintColor = .label
        button.imageView?.contentMode = .scaleAspectFit
        return button
    }()
    
    private let profileButton: UIButton = {
        let button = UIButton(type: .system)
        button.translatesAutoresizingMaskIntoConstraints = false
        button.setImage(UIImage(systemName: "person.circle.fill"), for: .normal)
        button.tintColor = .systemGray2
        button.imageView?.contentMode = .scaleAspectFit
        button.layer.cornerRadius = 20
        return button
    }()
    
    private let listeningPill: UIView = {
        let view = UIView()
        view.translatesAutoresizingMaskIntoConstraints = false
        view.backgroundColor = UIColor(red: 0.5, green: 0.8, blue: 0.6, alpha: 1.0)
        view.layer.cornerRadius = 20
        view.isHidden = true
        return view
    }()
    
    private let listeningLabel: UILabel = {
        let label = UILabel()
        label.translatesAutoresizingMaskIntoConstraints = false
        label.text = "Listening"
        label.font = .systemFont(ofSize: 18, weight: .medium)
        label.textColor = .white
        label.textAlignment = .center
        return label
    }()
    
    private let microphoneContainer: UIView = {
        let view = UIView()
        view.translatesAutoresizingMaskIntoConstraints = false
        view.backgroundColor = UIColor.systemGray6
        view.layer.cornerRadius = 75
        return view
    }()
    
    private let microphoneButton: UIButton = {
        let button = UIButton(type: .system)
        button.translatesAutoresizingMaskIntoConstraints = false
        let config = UIImage.SymbolConfiguration(pointSize: 40, weight: .medium)
        button.setImage(UIImage(systemName: "mic.fill", withConfiguration: config), for: .normal)
        button.tintColor = .systemGray
        return button
    }()
    
    private let transcriptContainer: UIView = {
        let view = UIView()
        view.translatesAutoresizingMaskIntoConstraints = false
        view.backgroundColor = UIColor.systemGray6
        view.layer.cornerRadius = 16
        view.isHidden = false
        return view
    }()
    
    private let transcriptTextView: UITextView = {
        let textView = UITextView()
        textView.translatesAutoresizingMaskIntoConstraints = false
        textView.font = .systemFont(ofSize: 16)
        textView.textColor = .label
        textView.backgroundColor = .clear
        textView.isEditable = false
        textView.isScrollEnabled = true
        textView.textContainerInset = UIEdgeInsets(top: 16, left: 16, bottom: 16, right: 16)
        textView.text = ""
        return textView
    }()
    
    private let activityModesStackView: UIStackView = {
        let stack = UIStackView()
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.axis = .vertical
        stack.spacing = 12
        stack.distribution = .fillEqually
        return stack
    }()
    
    // MARK: - Speech Recognition Properties
    private let speechRecognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private let audioEngine = AVAudioEngine()
    
    private var isRecording = false
    private var pulseAnimator: UIViewPropertyAnimator?
    
    // MARK: - Convex Integration
    private var convexManager: ConvexManager?
    private var currentTranscriptionText: String = ""
    private var hasSubmittedToConvex: Bool = false
    
    // MARK: - Mobile Context Collection
    private var mobileContextCollector = MobileContextCollector()
    private var speechConfidence: Float = 0.0
    
    // MARK: - Activity Mode Selection
    private var activityModeButtons: [UIButton] = []
    private var selectedActivityMode: ActivityMode? = nil
    
    enum ActivityMode: String, CaseIterable {
        case awaken = "Awaken"
        case shower = "Shower"
        case commute = "Commute"
        case walkWorkout = "Walk/Workout"
        case teaMartini = "Tea/Martini"
        case goodnight = "Goodnight"
        
        var subtitle: String? {
            switch self {
            case .shower: return "heavy noise ✗"
            case .commute: return "light noise ✗"
            case .walkWorkout: return "slight voice 🎯"
            case .teaMartini: return "more voice 🎯"
            default: return nil
            }
        }
        
        var activeColor: UIColor {
            switch self {
            case .awaken: return UIColor.systemOrange
            case .shower: return UIColor.systemBlue
            case .commute: return UIColor.systemPurple
            case .walkWorkout: return UIColor.systemGreen
            case .teaMartini: return UIColor.systemRed
            case .goodnight: return UIColor.systemIndigo
            }
        }
    }
    
    // MARK: - Lifecycle
    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
        setupConvex()
        setupMobileContext()
        requestPermissions()
        setupNavigationBar()
    }
    
    // MARK: - Mobile Context Setup
    private func setupMobileContext() {
        // Request location permission (optional, user can deny)
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
            self.mobileContextCollector.requestLocationPermission()
        }
    }
    
    // MARK: - Navigation Setup
    private func setupNavigationBar() {
        navigationController?.setNavigationBarHidden(true, animated: false)
    }
    
    // MARK: - Convex Setup
    private func setupConvex() {
        if Config.convexDeploymentURL != "https://your-deployment-url.convex.cloud" {
            convexManager = ConvexManager(deploymentUrl: Config.convexDeploymentURL)
            print("Convex initialized with URL: \(Config.convexDeploymentURL)")
        } else {
            print("⚠️ Convex not initialized. Please update Config.convexDeploymentURL")
        }
    }
    
    // MARK: - UI Setup
    private func setupUI() {
        view.backgroundColor = .systemBackground
        
        // Add listening pill
        view.addSubview(listeningPill)
        listeningPill.addSubview(listeningLabel)
        
        // Add header buttons
        view.addSubview(menuButton)
        view.addSubview(profileButton)
        
        // Add microphone
        view.addSubview(microphoneContainer)
        microphoneContainer.addSubview(microphoneButton)
        
        // Add transcript container
        view.addSubview(transcriptContainer)
        transcriptContainer.addSubview(transcriptTextView)
        
        // Add activity mode buttons
        view.addSubview(activityModesStackView)
        setupActivityModes()
        
        // Add button actions
        microphoneButton.addTarget(self, action: #selector(microphoneTapped), for: .touchUpInside)
        menuButton.addTarget(self, action: #selector(menuTapped), for: .touchUpInside)
        profileButton.addTarget(self, action: #selector(profileTapped), for: .touchUpInside)
        
        setupConstraints()
    }
    
    private func setupConstraints() {
        NSLayoutConstraint.activate([
            // Menu button
            menuButton.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 20),
            menuButton.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 10),
            menuButton.widthAnchor.constraint(equalToConstant: 30),
            menuButton.heightAnchor.constraint(equalToConstant: 30),
            
            // Profile button
            profileButton.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -20),
            profileButton.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 10),
            profileButton.widthAnchor.constraint(equalToConstant: 40),
            profileButton.heightAnchor.constraint(equalToConstant: 40),
            
            // Listening pill
            listeningPill.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            listeningPill.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 10),
            listeningPill.widthAnchor.constraint(equalToConstant: 140),
            listeningPill.heightAnchor.constraint(equalToConstant: 40),
            
            // Listening label inside pill
            listeningLabel.centerXAnchor.constraint(equalTo: listeningPill.centerXAnchor),
            listeningLabel.centerYAnchor.constraint(equalTo: listeningPill.centerYAnchor),
            
            // Microphone container
            microphoneContainer.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            microphoneContainer.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 80),
            microphoneContainer.widthAnchor.constraint(equalToConstant: 150),
            microphoneContainer.heightAnchor.constraint(equalToConstant: 150),
            
            // Microphone button inside container
            microphoneButton.centerXAnchor.constraint(equalTo: microphoneContainer.centerXAnchor),
            microphoneButton.centerYAnchor.constraint(equalTo: microphoneContainer.centerYAnchor),
            
            // Transcript container
            transcriptContainer.topAnchor.constraint(equalTo: microphoneContainer.bottomAnchor, constant: 30),
            transcriptContainer.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            transcriptContainer.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            transcriptContainer.heightAnchor.constraint(equalToConstant: 200),
            
            // Transcript text view
            transcriptTextView.topAnchor.constraint(equalTo: transcriptContainer.topAnchor),
            transcriptTextView.leadingAnchor.constraint(equalTo: transcriptContainer.leadingAnchor),
            transcriptTextView.trailingAnchor.constraint(equalTo: transcriptContainer.trailingAnchor),
            transcriptTextView.bottomAnchor.constraint(equalTo: transcriptContainer.bottomAnchor),
            
            // Activity modes stack
            activityModesStackView.topAnchor.constraint(equalTo: transcriptContainer.bottomAnchor, constant: 20),
            activityModesStackView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            activityModesStackView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            activityModesStackView.bottomAnchor.constraint(lessThanOrEqualTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -100)
        ])
    }
    
    private func setupActivityModes() {
        let modes = ActivityMode.allCases
        
        // Create two rows of three buttons each
        let firstRowModes = Array(modes.prefix(3))  // Awaken, Shower, Commute
        let secondRowModes = Array(modes.suffix(3)) // Walk/Workout, Tea/Martini, Goodnight
        
        let firstRowStack = createActivityModeRow(with: firstRowModes)
        let secondRowStack = createActivityModeRow(with: secondRowModes)
        
        activityModesStackView.addArrangedSubview(firstRowStack)
        activityModesStackView.addArrangedSubview(secondRowStack)
        
        // Select default mode (Awaken)
        updateActivityModeSelection()
    }
    
    private func createActivityModeRow(with modes: [ActivityMode]) -> UIStackView {
        let rowStack = UIStackView()
        rowStack.axis = .horizontal
        rowStack.spacing = 12
        rowStack.distribution = .fillEqually
        
        for mode in modes {
            let button = createActivityModeButton(for: mode)
            activityModeButtons.append(button)
            rowStack.addArrangedSubview(button)
        }
        
        return rowStack
    }
    
    private func createActivityModeButton(for mode: ActivityMode) -> UIButton {
        let button = UIButton(type: .system)
        button.translatesAutoresizingMaskIntoConstraints = false
        button.layer.cornerRadius = 12
        button.heightAnchor.constraint(equalToConstant: 80).isActive = true
        
        // Create main label
        let titleLabel = UILabel()
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.text = mode.rawValue
        titleLabel.font = .systemFont(ofSize: 16, weight: .medium)
        titleLabel.textAlignment = .center
        
        // Create subtitle label if needed
        let subtitleLabel = UILabel()
        subtitleLabel.translatesAutoresizingMaskIntoConstraints = false
        subtitleLabel.text = mode.subtitle ?? ""
        subtitleLabel.font = .systemFont(ofSize: 12)
        subtitleLabel.textAlignment = .center
        subtitleLabel.isHidden = mode.subtitle == nil
        
        // Stack labels vertically
        let labelStack = UIStackView(arrangedSubviews: [titleLabel, subtitleLabel])
        labelStack.translatesAutoresizingMaskIntoConstraints = false
        labelStack.axis = .vertical
        labelStack.spacing = 4
        labelStack.alignment = .center
        labelStack.isUserInteractionEnabled = false  // Prevent labels from blocking touches
        
        button.addSubview(labelStack)
        
        NSLayoutConstraint.activate([
            labelStack.centerXAnchor.constraint(equalTo: button.centerXAnchor),
            labelStack.centerYAnchor.constraint(equalTo: button.centerYAnchor)
        ])
        
        // Add target action
        button.tag = ActivityMode.allCases.firstIndex(of: mode) ?? 0
        button.addTarget(self, action: #selector(activityModeButtonTapped(_:)), for: .touchUpInside)
        
        return button
    }
    
    @objc private func activityModeButtonTapped(_ sender: UIButton) {
        let tappedMode = ActivityMode.allCases[sender.tag]
        
        // Toggle selection: deselect if already selected, select if different/none selected
        if selectedActivityMode == tappedMode {
            selectedActivityMode = nil  // Deselect
            print("Activity mode deselected")
        } else {
            selectedActivityMode = tappedMode  // Select new mode
            print("Selected activity mode: \(tappedMode.rawValue)")
        }
        
        updateActivityModeSelection()
    }
    
    private func updateActivityModeSelection() {
        for button in activityModeButtons {
            let mode = ActivityMode.allCases[button.tag]
            let isSelected = selectedActivityMode == mode
            
            if isSelected {
                button.backgroundColor = mode.activeColor.withAlphaComponent(0.2)
                button.layer.borderColor = mode.activeColor.cgColor
                button.layer.borderWidth = 2
                
                // Update text colors to be bright
                if let labelStack = button.subviews.first as? UIStackView {
                    (labelStack.arrangedSubviews[0] as? UILabel)?.textColor = mode.activeColor
                    (labelStack.arrangedSubviews[1] as? UILabel)?.textColor = mode.activeColor
                }
            } else {
                button.backgroundColor = UIColor.systemGray6
                button.layer.borderColor = UIColor.clear.cgColor
                button.layer.borderWidth = 0
                
                // Update text colors to be dimmed
                if let labelStack = button.subviews.first as? UIStackView {
                    (labelStack.arrangedSubviews[0] as? UILabel)?.textColor = .secondaryLabel
                    (labelStack.arrangedSubviews[1] as? UILabel)?.textColor = .tertiaryLabel
                }
            }
        }
    }
    
    // MARK: - Actions
    @objc private func microphoneTapped() {
        if isRecording {
            stopRecording()
        } else {
            startRecording()
        }
    }
    
    @objc private func menuTapped() {
        // Handle menu tap
        print("Menu tapped")
    }
    
    @objc private func profileTapped() {
        // Handle profile tap
        print("Profile tapped")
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
    private func startRecording() {
        hasSubmittedToConvex = false
        currentTranscriptionText = ""
        speechConfidence = 0.0
        transcriptTextView.text = ""
        
        // Start mobile context collection
        mobileContextCollector.startRecordingSession()
        
        recognitionTask?.cancel()
        recognitionTask = nil
        
        let audioSession = AVAudioSession.sharedInstance()
        do {
            try audioSession.setCategory(.record, mode: .measurement, options: .duckOthers)
            try audioSession.setActive(true, options: .notifyOthersOnDeactivation)
        } catch {
            print("Audio session setup failed: \(error)")
            return
        }
        
        recognitionRequest = SFSpeechAudioBufferRecognitionRequest()
        guard let recognitionRequest = recognitionRequest else {
            print("Unable to create recognition request")
            return
        }
        
        recognitionRequest.shouldReportPartialResults = true
        
        recognitionTask = speechRecognizer?.recognitionTask(with: recognitionRequest) { [weak self] result, error in
            DispatchQueue.main.async {
                if let result = result {
                    let transcribedText = result.bestTranscription.formattedString
                    self?.updateTranscript(with: transcribedText)
                    self?.currentTranscriptionText = transcribedText
                    
                    // Store speech confidence from the recognition result
                    self?.speechConfidence = result.bestTranscription.segments.last?.confidence ?? 0.0
                    
                    if result.isFinal && self?.hasSubmittedToConvex == false {
                        self?.sendTranscriptionToConvex(transcribedText)
                        self?.hasSubmittedToConvex = true
                    }
                }
                
                if error != nil || result?.isFinal == true {
                    self?.stopRecording()
                }
            }
        }
        
        let inputNode = audioEngine.inputNode
        let recordingFormat = inputNode.outputFormat(forBus: 0)
        
        inputNode.installTap(onBus: 0, bufferSize: 1024, format: recordingFormat) { [weak self] buffer, _ in
            recognitionRequest.append(buffer)
            
            // Calculate audio level for context collection
            let channelData = buffer.floatChannelData?[0]
            let channelDataValue = channelData?.pointee ?? 0.0
            let audioLevel = 20.0 * log10(abs(channelDataValue))
            
            DispatchQueue.main.async {
                self?.mobileContextCollector.updateAudioLevel(audioLevel)
            }
        }
        
        audioEngine.prepare()
        
        do {
            try audioEngine.start()
            isRecording = true
            updateRecordingUI(recording: true)
        } catch {
            print("Audio engine start failed: \(error)")
        }
    }
    
    private func stopRecording() {
        audioEngine.stop()
        audioEngine.inputNode.removeTap(onBus: 0)
        
        recognitionRequest?.endAudio()
        recognitionRequest = nil
        recognitionTask = nil
        
        isRecording = false
        updateRecordingUI(recording: false)
        
        if !currentTranscriptionText.isEmpty && !hasSubmittedToConvex {
            sendTranscriptionToConvex(currentTranscriptionText)
            hasSubmittedToConvex = true
        }
    }
    
    private func updateTranscript(with text: String) {
        transcriptTextView.text = text
        transcriptContainer.isHidden = text.isEmpty
    }
    
    private func updateRecordingUI(recording: Bool) {
        if recording {
            listeningPill.isHidden = false
            microphoneButton.tintColor = UIColor(red: 0.5, green: 0.8, blue: 0.6, alpha: 1.0)
            startPulseAnimation()
        } else {
            listeningPill.isHidden = true
            microphoneButton.tintColor = .systemGray
            stopPulseAnimation()
        }
    }
    
    private func startPulseAnimation() {
        pulseAnimator = UIViewPropertyAnimator(duration: 1.0, curve: .easeInOut) { [weak self] in
            self?.microphoneContainer.transform = CGAffineTransform(scaleX: 1.1, y: 1.1)
            self?.microphoneContainer.backgroundColor = UIColor(red: 0.5, green: 0.8, blue: 0.6, alpha: 0.2)
        }
        
        pulseAnimator?.addCompletion { [weak self] _ in
            UIViewPropertyAnimator(duration: 1.0, curve: .easeInOut) {
                self?.microphoneContainer.transform = .identity
                self?.microphoneContainer.backgroundColor = UIColor.systemGray6
            }.startAnimation()
            
            if self?.isRecording == true {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    self?.startPulseAnimation()
                }
            }
        }
        
        pulseAnimator?.startAnimation()
    }
    
    private func stopPulseAnimation() {
        pulseAnimator?.stopAnimation(true)
        UIView.animate(withDuration: 0.3) { [weak self] in
            self?.microphoneContainer.transform = .identity
            self?.microphoneContainer.backgroundColor = UIColor.systemGray6
        }
    }
    
    // MARK: - Convex Integration
    private func sendTranscriptionToConvex(_ text: String) {
        guard let convexManager = convexManager, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            print("ConvexManager not initialized or text is empty")
            return
        }
        
        Task {
            do {
                // Collect comprehensive mobile context
                var sessionContext = mobileContextCollector.collectCurrentContext(speechConfidence: speechConfidence)
                
                // Add activity mode to the context (nil if none selected)
                sessionContext = SessionContext(
                    sessionId: sessionContext.sessionId,
                    location: sessionContext.location,
                    device: sessionContext.device,
                    relativePosition: sessionContext.relativePosition,
                    activity: selectedActivityMode?.rawValue,
                    companionCount: sessionContext.companionCount,
                    audioEnvironment: sessionContext.audioEnvironment,
                    emotionalTrigger: sessionContext.emotionalTrigger,
                    batteryLevel: sessionContext.batteryLevel,
                    networkType: sessionContext.networkType,
                    audioInputSource: sessionContext.audioInputSource,
                    latitude: sessionContext.latitude,
                    longitude: sessionContext.longitude,
                    locationAccuracy: sessionContext.locationAccuracy,
                    speechConfidence: sessionContext.speechConfidence,
                    audioLevel: sessionContext.audioLevel,
                    backgroundNoiseLevel: sessionContext.backgroundNoiseLevel,
                    recordingDuration: sessionContext.recordingDuration,
                    interruptions: sessionContext.interruptions
                )
                
                let thoughtId = try await convexManager.addThoughtWithContext(
                    content: text,
                    rawTranscript: text,
                    sessionContext: sessionContext
                )
                
                print("🌺 Successfully sent to Convex:")
                print("   thoughtId: \(thoughtId)")
                print("   activity: \(selectedActivityMode?.rawValue ?? "none")")
                print("   battery: \(sessionContext.batteryLevel ?? -1)")
                print("   network: \(sessionContext.networkType ?? "unknown")")
                print("   audioSource: \(sessionContext.audioInputSource ?? "unknown")")
                print("   confidence: \(sessionContext.speechConfidence ?? 0.0)")
                if let lat = sessionContext.latitude, let lng = sessionContext.longitude {
                    print("   location: \(lat), \(lng)")
                }
                
            } catch {
                print("Failed to send to Convex: \(error)")
            }
        }
    }
}