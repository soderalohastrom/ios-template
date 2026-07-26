import UIKit
import Speech
import AVFoundation

private final class AudioClipFileWriter {
    private let lock = NSLock()
    private var audioFile: AVAudioFile?
    private var filename = ""
    private var startedAt: Date?

    func start(filename: String) {
        lock.lock()
        self.filename = filename
        startedAt = Date()
        audioFile = nil
        lock.unlock()
    }

    func append(_ buffer: AVAudioPCMBuffer) {
        lock.lock()
        defer { lock.unlock() }

        guard !filename.isEmpty else { return }

        do {
            if audioFile == nil {
                let fileURL = Self.documentsDirectory.appendingPathComponent(filename)
                audioFile = try AVAudioFile(forWriting: fileURL, settings: buffer.format.settings)
            }

            try audioFile?.write(from: buffer)
        } catch {
            print("AudioClip writer error: \(error)")
            audioFile = nil
            filename = ""
            startedAt = nil
        }
    }

    func stop() -> (filename: String, duration: TimeInterval)? {
        lock.lock()
        defer { lock.unlock() }

        let finalFilename = filename
        let duration = startedAt.map { Date().timeIntervalSince($0) } ?? 0
        audioFile = nil
        filename = ""
        startedAt = nil

        guard !finalFilename.isEmpty else { return nil }

        let fileURL = Self.documentsDirectory.appendingPathComponent(finalFilename)
        let fileSize = (((try? FileManager.default.attributesOfItem(atPath: fileURL.path)[.size]) as? NSNumber)?.int64Value) ?? 0
        guard fileSize >= Config.minimumLocalAudioClipBytes else {
            try? FileManager.default.removeItem(at: fileURL)
            print("AudioClip writer discarded invalid file: \(finalFilename) (\(fileSize) bytes)")
            return nil
        }

        return (finalFilename, duration)
    }

    private static var documentsDirectory: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }
}

class ModernRecordingViewController: UIViewController, WakeWordManagerDelegate {
    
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
        stack.distribution = .fill
        return stack
    }()
    
    // MARK: - Speech Engine (protocol-based, supports future SpeechAnalyzer)
    private var speechEngine: (any SpeechEngine)!
    private var hasRetriedWithFallbackSpeechEngine = false
    private var lastAcceptedTranscript = ""
    
    private var isRecording = false
    private var pulseAnimator: UIViewPropertyAnimator?
    
    // MARK: - Convex Integration
    private var convexManager: ConvexManager?
    private var currentTranscriptionText: String = ""
    private var hasSubmittedToConvex: Bool = false
    private var pendingSessionClosureTrigger: String?
    
    // MARK: - Mobile Context Collection
    private var mobileContextCollector = MobileContextCollector()
    private var speechConfidence: Float = 0.0

    // Audio file writing fed by the active STT audio stream.
    private let audioClipFileWriter = AudioClipFileWriter()
    private var currentAudioFilename: String = ""
    
    // MARK: - Wake Word Integration
    private var wakeWordManager = WakeWordManager()
    private var sessionManager = SessionManager()
    private var stopWordParser = StopWordParser()
    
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
    
    /// Creates the best available speech engine with runtime fallback
    private static func createSpeechEngine() -> any SpeechEngine {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            if SpeechTranscriber.isAvailable {
                print("Using SpeechAnalyzer engine (iOS 26+)")
                return SpeechAnalyzerEngine(locale: Config.speechLocale)
            }
        }
        #endif
        return createFallbackSpeechEngine()
    }

    private static func createFallbackSpeechEngine() -> SFSpeechEngine {
        let engine = SFSpeechEngine(locale: Config.speechLocale)
        engine.prefersOnDevice = Config.preferOnDeviceSpeech
        print("Using SFSpeechRecognizer engine (enhanced)")
        return engine
    }

    // MARK: - Lifecycle
    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
        setupConvex()
        setupMobileContext()
        if Config.enableWakeWordDetection {
            setupWakeWordDetection()
        } else {
            print("ℹ️ Wake word detection disabled in Config; manual mic control is active")
        }
        setupSpeechEngine()
        setupNavigationBar()
        applyTheme()
        NotificationCenter.default.addObserver(self, selector: #selector(themeDidChange), name: ThemeManager.themeDidChange, object: nil)
    }

    @objc private func themeDidChange() { applyTheme() }

    private func applyTheme() {
        let t = ThemeManager.shared.current
        view.backgroundColor = t.background
        menuButton.tintColor = t.label
        profileButton.tintColor = t.labelSecondary
        microphoneContainer.backgroundColor = isRecording ? t.primary.withAlphaComponent(0.2) : t.surface
        if !isRecording {
            microphoneButton.tintColor = t.labelSecondary
        }
        listeningPill.backgroundColor = t.primary
        transcriptContainer.backgroundColor = t.surface
        transcriptTextView.textColor = t.label
        updateActivityModeSelection()
    }
    
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        if Config.enableWakeWordDetection {
            startWakeWordListening()
        }
    }
    
    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if Config.enableWakeWordDetection {
            stopWakeWordListening()
        }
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
            activityModesStackView.bottomAnchor.constraint(lessThanOrEqualTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -16)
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

        rowStack.heightAnchor.constraint(equalToConstant: 80).isActive = true
        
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
                let t = ThemeManager.shared.current
                button.backgroundColor = t.surface
                button.layer.borderColor = UIColor.clear.cgColor
                button.layer.borderWidth = 0

                if let labelStack = button.subviews.first as? UIStackView {
                    (labelStack.arrangedSubviews[0] as? UILabel)?.textColor = t.labelSecondary
                    (labelStack.arrangedSubviews[1] as? UILabel)?.textColor = t.labelSecondary.withAlphaComponent(0.6)
                }
            }
        }
    }
    
    // MARK: - Actions
    @objc private func microphoneTapped() {
        if speechEngine.isRecording {
            // Stop audio file recording first, capture result before STT stops
            let audioResult = stopAudioFileRecording()
            pendingSessionClosureTrigger = "manual_stop"
            speechEngine.stopRecording()

            // Persist AudioClip to SwiftData, then sync immediately
            if let result = audioResult {
                if #available(iOS 17, *) {
                    Task { @MainActor in
                        AudioClipPersistenceManager.shared.saveClip(
                            filename: result.filename,
                            duration: result.duration,
                            transcript: currentTranscriptionText.isEmpty ? nil : currentTranscriptionText
                        )
                        await AudioSyncManager.shared.syncPendingClips()
                    }
                }
            }
        } else {
            let _ = sessionManager.startSession(
                activityMode: selectedActivityMode?.rawValue,
                mode: .manual
            )
            hasSubmittedToConvex = false
            pendingSessionClosureTrigger = nil
            currentTranscriptionText = ""
            speechConfidence = 0.0
            hasRetriedWithFallbackSpeechEngine = false
            lastAcceptedTranscript = ""
            transcriptTextView.text = ""
            mobileContextCollector.startRecordingSession()
            speechEngine.startRecording()
            startAudioFileRecording()
        }
    }
    
    // MARK: - Audio File Recording (parallel to STT)

    private func startAudioFileRecording() {
        guard Config.enableAudioClipRecording else {
            currentAudioFilename = ""
            return
        }

        currentAudioFilename = generateAudioFilename()
        audioClipFileWriter.start(filename: currentAudioFilename)
        print("Audio clip writing started from STT stream: \(currentAudioFilename)")
    }

    private func stopAudioFileRecording() -> (filename: String, duration: TimeInterval)? {
        guard Config.enableAudioClipRecording else {
            currentAudioFilename = ""
            return nil
        }

        guard let result = audioClipFileWriter.stop() else {
            print("Audio clip writer did not produce a valid local file")
            return nil
        }

        print("Audio clip writing stopped: \(result.filename) (\(String(format: "%.1f", result.duration))s)")
        currentAudioFilename = ""
        return result
    }

    private func generateAudioFilename() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd_HH-mm-ss"
        let timestamp = formatter.string(from: Date())
        return "\(timestamp)_ios_app.caf"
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
    private func setupSpeechEngine() {
        speechEngine = Self.createSpeechEngine()
        configureSpeechEngine(speechEngine)
        speechEngine.requestPermissions { [weak self] granted in
            if !granted {
                self?.showPermissionAlert(
                    title: "Speech Permissions",
                    message: "Please enable microphone and speech recognition in Settings."
                )
            }
        }
    }

    private func configureSpeechEngine(_ engine: any SpeechEngine) {
        engine.delegate = self
        let audioClipFileWriter = audioClipFileWriter
        engine.audioBufferHandler = { buffer, _ in
            audioClipFileWriter.append(buffer)
        }
    }

    private func retryWithFallbackSpeechEngine(after error: Error, from failedEngine: any SpeechEngine) -> Bool {
        guard failedEngine.engineName == SpeechEngineType.speechAnalyzer.rawValue,
              (speechEngine as AnyObject) === (failedEngine as AnyObject),
              !hasRetriedWithFallbackSpeechEngine,
              isRecording || failedEngine.isRecording else {
            return false
        }

        hasRetriedWithFallbackSpeechEngine = true
        failedEngine.stopRecording()

        let fallbackEngine = Self.createFallbackSpeechEngine()
        configureSpeechEngine(fallbackEngine)
        speechEngine = fallbackEngine

        print("Retrying with SFSpeechRecognizer after SpeechAnalyzer error: \(error.localizedDescription)")
        fallbackEngine.startRecording()
        return true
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
    
    private func updateTranscriptDisplay(_ text: String) {
        transcriptTextView.text = text
        transcriptContainer.isHidden = text.isEmpty
    }

    private func clearTranscriptDisplay() {
        currentTranscriptionText = ""
        speechConfidence = 0.0
        updateTranscriptDisplay("")
    }
    
    private func updateRecordingUI(recording: Bool) {
        let t = ThemeManager.shared.current
        if recording {
            listeningPill.isHidden = false
            microphoneButton.tintColor = t.primary
            startPulseAnimation()
        } else {
            listeningPill.isHidden = true
            microphoneButton.tintColor = t.labelSecondary
            stopPulseAnimation()
        }
    }
    
    private func startPulseAnimation() {
        let t = ThemeManager.shared.current
        pulseAnimator = UIViewPropertyAnimator(duration: 1.0, curve: .easeInOut) { [weak self] in
            self?.microphoneContainer.transform = CGAffineTransform(scaleX: 1.1, y: 1.1)
            self?.microphoneContainer.backgroundColor = t.primary.withAlphaComponent(0.2)
        }

        pulseAnimator?.addCompletion { [weak self] _ in
            let t = ThemeManager.shared.current
            UIViewPropertyAnimator(duration: 1.0, curve: .easeInOut) {
                self?.microphoneContainer.transform = .identity
                self?.microphoneContainer.backgroundColor = t.surface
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
        let t = ThemeManager.shared.current
        pulseAnimator?.stopAnimation(true)
        UIView.animate(withDuration: 0.3) { [weak self] in
            self?.microphoneContainer.transform = .identity
            self?.microphoneContainer.backgroundColor = t.surface
        }
    }
    
    // MARK: - Convex Integration
    private func sendTranscriptionToConvex(_ text: String, wakeWord: String = "Pau") {
        Task {
            _ = try? await sendTranscriptionToConvexAsync(text, wakeWord: wakeWord)
        }
    }

    @discardableResult
    private func sendTranscriptionToConvexAsync(_ text: String, wakeWord: String = "Pau") async throws -> String? {
        guard let convexManager = convexManager, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            print("ConvexManager not initialized or text is empty")
            return nil
        }

        // Collect comprehensive mobile context while preserving the session-managed id/order.
        let mobileContext = mobileContextCollector.collectCurrentContext(speechConfidence: speechConfidence)
        let wakeContext = sessionManager.createSessionContext(wakeWord: wakeWord)
        let sessionContext = SessionContext(
            sessionId: wakeContext.sessionId,
            location: mobileContext.location ?? wakeContext.location,
            device: mobileContext.device ?? wakeContext.device,
            relativePosition: wakeContext.relativePosition,
            activity: selectedActivityMode?.rawValue,
            companionCount: mobileContext.companionCount,
            audioEnvironment: mobileContext.audioEnvironment,
            emotionalTrigger: mobileContext.emotionalTrigger,
            batteryLevel: mobileContext.batteryLevel ?? wakeContext.batteryLevel,
            networkType: mobileContext.networkType,
            audioInputSource: mobileContext.audioInputSource ?? wakeContext.audioInputSource,
            latitude: mobileContext.latitude,
            longitude: mobileContext.longitude,
            locationAccuracy: mobileContext.locationAccuracy,
            speechConfidence: mobileContext.speechConfidence ?? wakeContext.speechConfidence,
            audioLevel: mobileContext.audioLevel ?? wakeContext.audioLevel,
            backgroundNoiseLevel: mobileContext.backgroundNoiseLevel,
            recordingDuration: mobileContext.recordingDuration ?? wakeContext.recordingDuration,
            interruptions: mobileContext.interruptions ?? wakeContext.interruptions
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
        return thoughtId
    }

    private func endSessionInConvex(triggerSource: String = "pau_hana") {
        guard let convexManager = convexManager else {
            print("ConvexManager not initialized for endSession")
            return
        }
        let sessionId = sessionManager.getSessionAnalytics()?.sessionId ?? mobileContextCollector.collectCurrentContext(speechConfidence: nil).sessionId

        Task {
            do {
                let closureId = try await convexManager.endSession(
                    sessionId: sessionId,
                    activity: selectedActivityMode?.rawValue,
                    triggerSource: triggerSource
                )
                print("🏁 Successfully ended Convex session: \(closureId) for \(sessionId)")
                self.clearTranscriptDisplay()
            } catch {
                print("Failed to end Convex session: \(error)")
            }
        }
    }
    
    // MARK: - Wake Word Detection Setup
    
    private func setupWakeWordDetection() {
        guard Config.enableWakeWordDetection else { return }
        wakeWordManager.delegate = self
        wakeWordManager.enableSmartActivation()
    }
    
    private func startWakeWordListening() {
        guard Config.enableWakeWordDetection else { return }
        wakeWordManager.startListening()
        print("🎯 Wake word detection started")
    }
    
    private func stopWakeWordListening() {
        guard Config.enableWakeWordDetection else { return }
        wakeWordManager.stopListening()
        print("⏹ Wake word detection stopped")
    }
    
    private func processTranscriptionForStopWords(_ transcription: String) {
        let normalizedTranscript = normalizeTranscript(transcription)
        guard !normalizedTranscript.isEmpty, normalizedTranscript != lastAcceptedTranscript else {
            return
        }

        lastAcceptedTranscript = normalizedTranscript
        let result = stopWordParser.parseTranscription(transcription)
        
        if let stopWord = result.stopWord {
            switch stopWord.action {
            case .sendChunk:
                print("'Pau' detected - sending chunk and continuing")
                currentTranscriptionText = result.cleanedText
                updateTranscriptDisplay(result.cleanedText)
                sendTranscriptionToConvex(result.cleanedText, wakeWord: "Pau")
                sessionManager.addChunk(result.cleanedText, wakeWord: "Pau")
                // Mark submitted before stop to prevent double-send via delegate
                hasSubmittedToConvex = true
                pendingSessionClosureTrigger = nil
                speechEngine.stopRecording()
                // Reset for next chunk
                hasSubmittedToConvex = false
                currentTranscriptionText = ""
                speechConfidence = 0.0
                mobileContextCollector.startRecordingSession()
                speechEngine.startRecording()

            case .endSession:
                print("'Pau Hana' detected - ending session")
                currentTranscriptionText = result.cleanedText
                updateTranscriptDisplay(result.cleanedText)
                hasSubmittedToConvex = true
                pendingSessionClosureTrigger = nil
                Task {
                    if !result.cleanedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        do {
                            try await self.sendTranscriptionToConvexAsync(result.cleanedText, wakeWord: "Pau Hana")
                            self.sessionManager.addChunk(result.cleanedText, wakeWord: "Pau Hana")
                        } catch {
                            print("Failed to send final Pau Hana chunk: \(error)")
                        }
                    }
                    self.endSessionInConvex()
                    self.sessionManager.endSession()
                    self.speechEngine.stopRecording()
                }
            }
        } else {
            // No stop word detected, update display normally
            currentTranscriptionText = result.cleanedText
            updateTranscriptDisplay(result.cleanedText)
        }
    }

    private func normalizeTranscript(_ transcription: String) -> String {
        transcription
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
    }
}

// MARK: - SpeechEngineDelegate

extension ModernRecordingViewController: SpeechEngineDelegate {

    func speechEngine(_ engine: any SpeechEngine, didUpdateTranscript text: String, isFinal: Bool) {
        guard (speechEngine as AnyObject) === (engine as AnyObject) else {
            return
        }

        processTranscriptionForStopWords(text)
    }

    func speechEngine(_ engine: any SpeechEngine, didUpdateConfidence confidence: Float) {
        speechConfidence = confidence
    }

    func speechEngine(_ engine: any SpeechEngine, didUpdateAudioLevel level: Float) {
        mobileContextCollector.updateAudioLevel(level)
    }

    func speechEngine(_ engine: any SpeechEngine, didChangeRecordingState isRecording: Bool) {
        self.isRecording = isRecording
        updateRecordingUI(recording: isRecording)

        guard !isRecording else { return }

        if let triggerSource = pendingSessionClosureTrigger {
            let finalText = currentTranscriptionText
            pendingSessionClosureTrigger = nil

            Task {
                if !finalText.isEmpty && !self.hasSubmittedToConvex {
                    do {
                        try await self.sendTranscriptionToConvexAsync(finalText, wakeWord: "Manual")
                        self.sessionManager.addChunk(finalText, wakeWord: "Manual")
                        self.hasSubmittedToConvex = true
                    } catch {
                        print("Failed to send final manual chunk: \(error)")
                    }
                }

                self.endSessionInConvex(triggerSource: triggerSource)
                self.sessionManager.endSession()
            }
            return
        }

        // When recording stops without a pending close, submit any unsent manual chunk.
        if !currentTranscriptionText.isEmpty && !hasSubmittedToConvex {
            let finalText = currentTranscriptionText
            Task {
                do {
                    try await self.sendTranscriptionToConvexAsync(finalText, wakeWord: "Manual")
                    self.sessionManager.addChunk(finalText, wakeWord: "Manual")
                    self.hasSubmittedToConvex = true
                    self.clearTranscriptDisplay()
                } catch {
                    print("Failed to send final manual chunk without closure: \(error)")
                }
            }
        }
    }

    func speechEngine(_ engine: any SpeechEngine, didEncounterError error: Error) {
        print("Speech engine error (\(engine.engineName)): \(error)")

        if retryWithFallbackSpeechEngine(after: error, from: engine) {
            return
        }

        updateRecordingUI(recording: false)
        transcriptContainer.isHidden = false
        transcriptTextView.text = error.localizedDescription
    }
}

// MARK: - WakeWordManagerDelegate

extension ModernRecordingViewController {
    func huiHuiDetected() {
        guard Config.enableWakeWordDetection else { return }
        print("'Hui Hui' detected - starting recording session")
        let _ = sessionManager.startSession(
            activityMode: selectedActivityMode?.rawValue,
            mode: .handsFree
        )
        DispatchQueue.main.async { [weak self] in
            guard let self = self, !self.speechEngine.isRecording else { return }
            self.microphoneTapped()
        }
    }
    
    func wakeWordManagerDidStart() {
        print("✅ Wake word manager started successfully")
    }
    
    func wakeWordManagerDidStop() {
        print("⏹ Wake word manager stopped")
    }
    
    func wakeWordManagerError(_ error: Error) {
        guard Config.enableWakeWordDetection else {
            print("ℹ️ Ignoring wake word manager error while wake word testing is disabled: \(error)")
            return
        }
        print("❌ Wake word manager error: \(error)")
        
        DispatchQueue.main.async { [weak self] in
            // Show error to user
            let alert = UIAlertController(title: "Wake Word Error", 
                                        message: "There was an issue with wake word detection: \(error.localizedDescription)", 
                                        preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "OK", style: .default))
            self?.present(alert, animated: true)
        }
    }
}
