// WakeWordManager.swift
// Handles Porcupine wake word detection for "Hui Hui" only

import Foundation
import UIKit
#if CAN_BUILD_WAKE_WORD
import Porcupine
#endif
import AVFoundation

protocol WakeWordManagerDelegate: AnyObject {
    func huiHuiDetected()
    func wakeWordManagerDidStart()
    func wakeWordManagerDidStop()
    func wakeWordManagerError(_ error: Error)
}

class WakeWordManager: NSObject {
    // MARK: - Properties
    weak var delegate: WakeWordManagerDelegate?

    #if CAN_BUILD_WAKE_WORD
    private var porcupineManager: PorcupineManager?
    #endif
    private var isListening = false

    // Audio session for background support
    private let audioSession = AVAudioSession.sharedInstance()

    // MARK: - Audio Session Setup
    private func setupAudioSession() {
        do {
            try audioSession.setCategory(.playAndRecord,
                                        mode: .default,
                                        options: [.defaultToSpeaker, .allowBluetoothA2DP, .mixWithOthers])
            try audioSession.setActive(true)
            print("✅ Audio session setup successful for wake word detection")
        } catch {
            print("❌ Failed to setup audio session: \(error)")
        }
    }

    // MARK: - Public Methods
    func startListening() {
        guard !isListening else {
            print("⚠️ Wake word manager already listening")
            return
        }

        #if CAN_BUILD_WAKE_WORD
        do {
            setupAudioSession()

            // Get path to Hui Hui keyword file
            guard let keywordPath = Bundle.main.path(forResource: "Hui-Hui_en_ios_v3_0_0",
                                                    ofType: "ppn") else {
                let error = NSError(domain: "WakeWordManager",
                            code: 1,
                            userInfo: [NSLocalizedDescriptionKey: "Hui Hui keyword file not found in bundle"])
                print("❌ \(error.localizedDescription)")
                delegate?.wakeWordManagerError(error)
                return
            }

            print("✅ Found Hui Hui keyword file at: \(keywordPath)")

            // Get path to Porcupine model file
            guard let modelPath = Bundle.main.path(forResource: "porcupine_params",
                                                  ofType: "pv") else {
                let error = NSError(domain: "WakeWordManager",
                            code: 2,
                            userInfo: [NSLocalizedDescriptionKey: "Porcupine model file (porcupine_params.pv) not found in bundle"])
                print("❌ \(error.localizedDescription)")
                delegate?.wakeWordManagerError(error)
                return
            }

            print("✅ Found Porcupine model file at: \(modelPath)")

            // Create Porcupine manager for single wake word
            porcupineManager = try PorcupineManager(
                accessKey: Config.picovoiceAccessKey,
                keywordPaths: [keywordPath],
                modelPath: modelPath, // Use explicit model path
                sensitivities: [Config.wakeWordSensitivity],
                onDetection: { [weak self] keywordIndex in
                    print("🎯 Wake word detected at index: \(keywordIndex)")
                    self?.handleHuiHuiDetection()
                },
                errorCallback: { [weak self] error in
                    print("❌ Porcupine error: \(error)")
                    self?.delegate?.wakeWordManagerError(error)
                }
            )

            try porcupineManager?.start()
            isListening = true
            delegate?.wakeWordManagerDidStart()
            print("✅ Wake word detection started for 'Hui Hui' with sensitivity \(Config.wakeWordSensitivity)")

        } catch {
            print("❌ Failed to start wake word detection: \(error)")
            delegate?.wakeWordManagerError(error)
        }
        #else
        print("⚠️ Porcupine wake word disabled (CAN_BUILD_WAKE_WORD not set)")
        #endif
    }

    func stopListening() {
        guard isListening else {
            print("⚠️ Wake word manager not currently listening")
            return
        }

        #if CAN_BUILD_WAKE_WORD
        try? porcupineManager?.stop()
        porcupineManager = nil
        #endif
        isListening = false
        delegate?.wakeWordManagerDidStop()
        print("⏹ Wake word detection stopped")
    }

    func pauseListening() {
        #if CAN_BUILD_WAKE_WORD
        guard isListening, let manager = porcupineManager else { return }

        do {
            try manager.stop()
            print("⏸ Wake word detection paused")
        } catch {
            print("❌ Failed to pause wake word detection: \(error)")
        }
        #endif
    }

    func resumeListening() {
        #if CAN_BUILD_WAKE_WORD
        guard isListening, let manager = porcupineManager else { return }

        do {
            setupAudioSession()
            try manager.start()
            print("▶️ Wake word detection resumed")
        } catch {
            print("❌ Failed to resume wake word detection: \(error)")
        }
        #endif
    }

    // MARK: - Private Methods
    private func handleHuiHuiDetection() {
        print("🎯 'Hui Hui' wake word detected!")

        // Notify delegate on main thread
        DispatchQueue.main.async { [weak self] in
            self?.delegate?.huiHuiDetected()
        }
    }

    // MARK: - Properties
    var isCurrentlyListening: Bool {
        return isListening
    }
}

// MARK: - Battery Management Extension
extension WakeWordManager {

    func enableSmartActivation() {
        // Enable battery monitoring
        UIDevice.current.isBatteryMonitoringEnabled = true

        // Listen for battery state changes
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(batteryStateChanged),
            name: UIDevice.batteryStateDidChangeNotification,
            object: nil
        )

        // Listen for low power mode changes
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(powerModeChanged),
            name: .NSProcessInfoPowerStateDidChange,
            object: nil
        )

        // Initial check
        evaluateBatteryState()
    }

    @objc private func batteryStateChanged() {
        evaluateBatteryState()
    }

    @objc private func powerModeChanged() {
        evaluateBatteryState()
    }

    private func evaluateBatteryState() {
        let batteryLevel = UIDevice.current.batteryLevel
        let batteryState = UIDevice.current.batteryState
        let isLowPowerMode = ProcessInfo.processInfo.isLowPowerModeEnabled

        let shouldListen = batteryState == .charging ||
                          (batteryLevel > 0.2 && !isLowPowerMode)

        if shouldListen && !isListening {
            print("🔋 Battery conditions good - starting wake word detection")
            startListening()
        } else if !shouldListen && isListening {
            print("🔋 Battery conditions poor - stopping wake word detection")
            print("   Battery level: \(batteryLevel)")
            print("   Charging: \(batteryState == .charging)")
            print("   Low power mode: \(isLowPowerMode)")
            stopListening()
        }
    }
}
