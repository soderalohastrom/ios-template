// SFSpeechEngine.swift
// SFSpeechRecognizer-based engine (iOS 10+, enhanced with iOS 13-16 features)

import Foundation
import Speech
import AVFoundation

class SFSpeechEngine: NSObject, SpeechEngine, SFSpeechRecognizerDelegate {

    weak var delegate: SpeechEngineDelegate?
    private(set) var isRecording = false
    let engineName = "SFSpeechRecognizer"

    private let speechRecognizer: SFSpeechRecognizer
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private let audioEngine = AVAudioEngine()

    /// Prefer on-device recognition when available (iOS 13+)
    var prefersOnDevice: Bool = true

    init(locale: Locale = Locale(identifier: "en-US")) {
        guard let recognizer = SFSpeechRecognizer(locale: locale) ?? SFSpeechRecognizer() else {
            fatalError("SFSpeechRecognizer unavailable for locale \(locale.identifier) and default locale")
        }
        self.speechRecognizer = recognizer
        super.init()
        self.speechRecognizer.delegate = self
    }

    // MARK: - SpeechEngine

    func requestPermissions(completion: @escaping (Bool) -> Void) {
        SFSpeechRecognizer.requestAuthorization { [weak self] authStatus in
            guard authStatus == .authorized else {
                DispatchQueue.main.async { completion(false) }
                return
            }
            AVAudioSession.sharedInstance().requestRecordPermission { granted in
                DispatchQueue.main.async { completion(granted) }
            }
        }
    }

    func startRecording() {
        guard !isRecording else { return }

        // Cancel any in-flight task
        recognitionTask?.cancel()
        recognitionTask = nil

        do {
            let audioSession = AVAudioSession.sharedInstance()
            try audioSession.setCategory(.record, mode: .measurement, options: .duckOthers)
            try audioSession.setActive(true, options: .notifyOthersOnDeactivation)
        } catch {
            delegate?.speechEngine(self, didEncounterError: error)
            return
        }

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true

        // iOS 13+: prefer on-device when available
        if #available(iOS 13, *) {
            request.requiresOnDeviceRecognition = prefersOnDevice && speechRecognizer.supportsOnDeviceRecognition
        }

        // iOS 16+: automatic punctuation
        if #available(iOS 16, *) {
            request.addsPunctuation = true
        }

        // iOS 14+: task hint for dictation
        if #available(iOS 14, *) {
            request.taskHint = .dictation
        }

        self.recognitionRequest = request

        recognitionTask = speechRecognizer.recognitionTask(with: request) { [weak self] result, error in
            guard let self = self else { return }
            DispatchQueue.main.async {
                if let result = result {
                    let text = result.bestTranscription.formattedString
                    let confidence = result.bestTranscription.segments.last?.confidence ?? 0.0

                    self.delegate?.speechEngine(self, didUpdateTranscript: text, isFinal: result.isFinal)
                    self.delegate?.speechEngine(self, didUpdateConfidence: confidence)
                }

                if error != nil || result?.isFinal == true {
                    self.stopRecording()
                }
            }
        }

        // Install audio tap
        let inputNode = audioEngine.inputNode
        let recordingFormat = inputNode.outputFormat(forBus: 0)

        inputNode.installTap(onBus: 0, bufferSize: 1024, format: recordingFormat) { [weak self] buffer, _ in
            guard let self = self else { return }
            request.append(buffer)

            // Calculate audio level
            if let channelData = buffer.floatChannelData?[0] {
                let sample = abs(channelData.pointee)
                let level = sample > 0 ? 20.0 * log10(sample) : -160.0
                if level.isFinite {
                    DispatchQueue.main.async {
                        self.delegate?.speechEngine(self, didUpdateAudioLevel: level)
                    }
                }
            }
        }

        audioEngine.prepare()
        do {
            try audioEngine.start()
            isRecording = true
            delegate?.speechEngine(self, didChangeRecordingState: true)
        } catch {
            delegate?.speechEngine(self, didEncounterError: error)
        }
    }

    func stopRecording() {
        guard isRecording else { return }

        audioEngine.stop()
        audioEngine.inputNode.removeTap(onBus: 0)
        recognitionRequest?.endAudio()
        recognitionRequest = nil
        recognitionTask?.cancel()
        recognitionTask = nil

        isRecording = false
        delegate?.speechEngine(self, didChangeRecordingState: false)
    }

    // MARK: - SFSpeechRecognizerDelegate

    func speechRecognizer(_ speechRecognizer: SFSpeechRecognizer, availabilityDidChange available: Bool) {
        if !available && isRecording {
            stopRecording()
        }
    }
}
