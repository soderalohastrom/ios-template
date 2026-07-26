// SpeechAnalyzerEngine.swift
// iOS 26+ SpeechAnalyzer/SpeechTranscriber engine
//
// SpeechAnalyzer APIs require iOS 26 SDK (Xcode 26 / Swift 6.2 compiler).
// Gated on the compiler version (not language mode) so it activates under the
// Xcode 27 / Swift 6.4 toolchain while the app stays in Swift 5 language mode.
// This file compiles as empty on older toolchains (Xcode < 26).

import Foundation
import Speech
import AVFoundation

#if compiler(>=6.2)

@available(iOS 26.0, *)
@MainActor
class SpeechAnalyzerEngine: NSObject, SpeechEngine {

    weak var delegate: SpeechEngineDelegate?
    var audioBufferHandler: ((AVAudioPCMBuffer, AVAudioTime) -> Void)?
    private(set) var isRecording = false
    let engineName = "SpeechAnalyzer"

    private var analyzer: SpeechAnalyzer?
    private var transcriber: SpeechTranscriber?
    private var audioEngine: AVAudioEngine?
    private var inputContinuation: AsyncStream<AnalyzerInput>.Continuation?
    private var analysisTask: Task<Void, Never>?
    private var resultsTask: Task<Void, Never>?
    private var targetFormat: AVAudioFormat?
    private var finalizedTranscript = ""
    private var lastFinalPhrase = ""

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
        finalizedTranscript = ""
        lastFinalPhrase = ""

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
                    // SpeechTranscriber sends per-phrase results: volatile ones refine in
                    // place, then a final result commits that range. Accumulate finalized
                    // phrases and append the current volatile tail so earlier phrases aren't lost.
                    let phrase = String(result.text.characters)
                    if result.isFinal {
                        let normalizedPhrase = Self.normalizedTranscript(phrase)
                        guard !normalizedPhrase.isEmpty, normalizedPhrase != self.lastFinalPhrase else {
                            continue
                        }

                        self.lastFinalPhrase = normalizedPhrase
                        self.finalizedTranscript = Self.appendingPhrase(normalizedPhrase, to: self.finalizedTranscript)
                        self.delegate?.speechEngine(self, didUpdateTranscript: self.finalizedTranscript, isFinal: true)
                    } else {
                        let transcript = Self.appendingPhrase(phrase, to: self.finalizedTranscript)
                        self.delegate?.speechEngine(self, didUpdateTranscript: transcript, isFinal: false)
                    }
                }
            } catch {
                guard let self = self else { return }
                self.delegate?.speechEngine(self, didEncounterError: error)
            }
        }
    }

    private static func appendingPhrase(_ phrase: String, to transcript: String) -> String {
        let trimmedPhrase = phrase.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedPhrase.isEmpty else { return transcript }
        guard !transcript.isEmpty else { return trimmedPhrase }

        let separator = transcript.last?.isWhitespace == true ? "" : " "
        return transcript + separator + trimmedPhrase
    }

    private static func normalizedTranscript(_ transcript: String) -> String {
        transcript
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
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

        guard let targetFormat else {
            throw NSError(domain: "SpeechAnalyzerEngine", code: 3,
                          userInfo: [NSLocalizedDescriptionKey: "SpeechAnalyzer audio format is unavailable"])
        }

        let continuation = inputContinuation
        let audioBufferHandler = audioBufferHandler

        if #available(iOS 27.0, *) {
            let inputConverter = AnalyzerInputConverter(analyzerFormat: targetFormat)

            inputNode.installTap(onBus: 0, bufferSize: 1024, format: inputFormat) { [weak self] buffer, time in
                audioBufferHandler?(buffer, time)
                self?.reportAudioLevel(from: buffer)

                do {
                    let inputs = try inputConverter.convert(buffer, at: nil)
                    for input in inputs {
                        continuation?.yield(input)
                    }
                } catch {
                    Task { @MainActor [weak self] in
                        guard let self = self else { return }
                        self.delegate?.speechEngine(self, didEncounterError: error)
                    }
                }
            }
        } else {
            let converter = Self.makeAudioConverter(from: inputFormat, to: targetFormat)

            inputNode.installTap(onBus: 0, bufferSize: 1024, format: inputFormat) { [weak self] buffer, time in
                audioBufferHandler?(buffer, time)
                self?.reportAudioLevel(from: buffer)

                let inputBuffer: AVAudioPCMBuffer
                if let converter,
                   let converted = Self.convert(buffer, with: converter, to: targetFormat) {
                    inputBuffer = converted
                } else {
                    inputBuffer = buffer
                }

                continuation?.yield(AnalyzerInput(buffer: inputBuffer))
            }
        }

        audioEngine.prepare()
        try audioEngine.start()
        self.audioEngine = audioEngine
    }

    private nonisolated func reportAudioLevel(from buffer: AVAudioPCMBuffer) {
        if let channelData = buffer.floatChannelData?[0] {
            let sample = abs(channelData.pointee)
            let level = sample > 0 ? 20.0 * log10(sample) : -160.0
            if level.isFinite {
                Task { @MainActor [weak self] in
                    guard let self = self else { return }
                    self.delegate?.speechEngine(self, didUpdateAudioLevel: level)
                }
            }
        }
    }

    private static func makeAudioConverter(from inputFormat: AVAudioFormat, to targetFormat: AVAudioFormat) -> AVAudioConverter? {
        let needsConversion = inputFormat.sampleRate != targetFormat.sampleRate ||
            inputFormat.channelCount != targetFormat.channelCount ||
            inputFormat.commonFormat != targetFormat.commonFormat

        guard needsConversion else {
            return nil
        }

        return AVAudioConverter(from: inputFormat, to: targetFormat)
    }

    private static func convert(
        _ buffer: AVAudioPCMBuffer,
        with converter: AVAudioConverter,
        to targetFormat: AVAudioFormat
    ) -> AVAudioPCMBuffer? {
        let ratio = targetFormat.sampleRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount((Double(buffer.frameLength) * ratio).rounded(.up)) + 1
        guard let converted = AVAudioPCMBuffer(pcmFormat: targetFormat, frameCapacity: capacity) else {
            return nil
        }

        var error: NSError?
        let inputBlock: AVAudioConverterInputBlock = { _, outStatus in
            outStatus.pointee = .haveData
            return buffer
        }
        converter.convert(to: converted, error: &error, withInputFrom: inputBlock)
        return error == nil ? converted : nil
    }
}

#endif // compiler(>=6.2)
