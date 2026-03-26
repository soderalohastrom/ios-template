// SpeechAnalyzerEngine.swift
// iOS 26+ SpeechAnalyzer/SpeechTranscriber engine
//
// SpeechAnalyzer APIs require iOS 26 SDK (Xcode 26 / Swift 6.2).
// This file compiles as empty on older toolchains.
// Remove the #if guard when Xcode 26 is the minimum supported toolchain.

import Foundation
import Speech
import AVFoundation

#if swift(>=6.2)

@available(iOS 26.0, *)
@MainActor
class SpeechAnalyzerEngine: NSObject, SpeechEngine {

    weak var delegate: SpeechEngineDelegate?
    private(set) var isRecording = false
    let engineName = "SpeechAnalyzer"

    private var analyzer: SpeechAnalyzer?
    private var transcriber: SpeechTranscriber?
    private var audioEngine: AVAudioEngine?
    private var inputContinuation: AsyncStream<AnalyzerInput>.Continuation?
    private var analysisTask: Task<Void, Never>?
    private var resultsTask: Task<Void, Never>?
    private var audioConverter: AVAudioConverter?
    private var targetFormat: AVAudioFormat?

    private let locale: Locale

    init(locale: Locale = Locale(identifier: "en-US")) {
        self.locale = locale
        super.init()
    }

    // MARK: - SpeechEngine

    func requestPermissions(completion: @escaping (Bool) -> Void) {
        Task {
            let speechOK = await SFSpeechRecognizer.hasAuthorizationToRecognize()
            let micOK = await AVAudioSession.sharedInstance().hasPermissionToRecord()
            completion(speechOK && micOK)
        }
    }

    func startRecording() {
        guard !isRecording else { return }
        isRecording = true // claim synchronously to prevent double-start

        Task {
            do {
                try startAudioSession()
                try await setupAnalyzerIfNeeded()
                try startAudioEngine()
                delegate?.speechEngine(self, didChangeRecordingState: true)
            } catch {
                isRecording = false // release on failure
                delegate?.speechEngine(self, didEncounterError: error)
            }
        }
    }

    func stopRecording() {
        guard isRecording else { return }

        isRecording = false

        if let audioEngine = audioEngine, audioEngine.isRunning {
            audioEngine.stop()
            audioEngine.inputNode.removeTap(onBus: 0)
        }

        inputContinuation?.finish()
        inputContinuation = nil
        analysisTask?.cancel()
        analysisTask = nil
        resultsTask?.cancel()
        resultsTask = nil
        analyzer = nil
        transcriber = nil

        delegate?.speechEngine(self, didChangeRecordingState: false)
    }

    // MARK: - Private

    private func setupAnalyzerIfNeeded() async throws {
        if analyzer != nil { return }

        guard SpeechTranscriber.isAvailable else {
            throw NSError(domain: "SpeechAnalyzerEngine", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "SpeechTranscriber unavailable on this device"])
        }

        guard let supportedLocale = await SpeechTranscriber.supportedLocale(equivalentTo: locale) else {
            throw NSError(domain: "SpeechAnalyzerEngine", code: 2,
                          userInfo: [NSLocalizedDescriptionKey: "Locale \(locale.identifier) not supported by SpeechTranscriber"])
        }

        let transcriber = SpeechTranscriber(locale: supportedLocale, preset: .progressiveTranscription)

        // Download assets if needed
        if let installRequest = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
            try await installRequest.downloadAndInstall()
        }

        let analyzer = SpeechAnalyzer(modules: [transcriber])
        self.transcriber = transcriber
        self.analyzer = analyzer

        let targetFormat = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber])
        self.targetFormat = targetFormat
        try await analyzer.prepareToAnalyze(in: targetFormat)

        let (inputStream, inputBuilder) = AsyncStream.makeStream(of: AnalyzerInput.self)
        inputContinuation = inputBuilder

        analysisTask = Task { [weak self] in
            do {
                let lastSampleTime = try await analyzer.analyzeSequence(inputStream)
                try await analyzer.finalize(through: lastSampleTime)
            } catch {
                guard let self = self else { return }
                self.delegate?.speechEngine(self, didEncounterError: error)
            }
        }

        resultsTask = Task { [weak self] in
            do {
                for try await result in transcriber.results {
                    guard let self = self else { return }
                    let text = result.text.description
                    self.delegate?.speechEngine(self, didUpdateTranscript: text, isFinal: false)
                }
            } catch {
                guard let self = self else { return }
                self.delegate?.speechEngine(self, didEncounterError: error)
            }
        }
    }

    private func startAudioSession() throws {
        let audioSession = AVAudioSession.sharedInstance()
        try audioSession.setCategory(.record, mode: .measurement, options: .duckOthers)
        try audioSession.setActive(true, options: .notifyOthersOnDeactivation)
    }

    private func startAudioEngine() throws {
        let audioEngine = AVAudioEngine()
        let inputNode = audioEngine.inputNode
        let inputFormat = inputNode.outputFormat(forBus: 0)

        // Convert audio format if needed for SpeechAnalyzer
        if let targetFormat = targetFormat {
            let needsConversion = inputFormat.sampleRate != targetFormat.sampleRate ||
                inputFormat.channelCount != targetFormat.channelCount ||
                inputFormat.commonFormat != targetFormat.commonFormat
            if needsConversion {
                audioConverter = AVAudioConverter(from: inputFormat, to: targetFormat)
            }
        }

        inputNode.installTap(onBus: 0, bufferSize: 1024, format: inputFormat) { [weak self] buffer, _ in
            guard let self = self else { return }

            // Audio level reporting
            if let channelData = buffer.floatChannelData?[0] {
                let level = 20.0 * log10(abs(channelData.pointee))
                DispatchQueue.main.async {
                    self.delegate?.speechEngine(self, didUpdateAudioLevel: level)
                }
            }

            // Convert format if needed, then feed to analyzer
            let inputBuffer: AVAudioPCMBuffer
            if let converter = self.audioConverter, let targetFormat = self.targetFormat,
               let converted = AVAudioPCMBuffer(pcmFormat: targetFormat, frameCapacity: buffer.frameCapacity) {
                var error: NSError?
                let inputBlock: AVAudioConverterInputBlock = { _, outStatus in
                    outStatus.pointee = .haveData
                    return buffer
                }
                converter.convert(to: converted, error: &error, withInputFrom: inputBlock)
                if error != nil { return }
                inputBuffer = converted
            } else {
                inputBuffer = buffer
            }

            let input = AnalyzerInput(buffer: inputBuffer)
            self.inputContinuation?.yield(input)
        }

        audioEngine.prepare()
        try audioEngine.start()
        self.audioEngine = audioEngine
    }
}

#endif // swift(>=6.2)
