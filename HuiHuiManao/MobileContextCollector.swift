import Foundation
import UIKit
import CoreLocation
import AVFoundation
import Network
import Speech

/// Collects mobile device context for enhanced STT processing
class MobileContextCollector: NSObject, ObservableObject {
    
    // MARK: - Location Manager
    private let locationManager = CLLocationManager()
    private var currentLocation: CLLocation?
    
    // MARK: - Network Monitor
    private let networkMonitor = NWPathMonitor()
    private let networkQueue = DispatchQueue(label: "NetworkMonitor")
    private var currentNetworkType: String = "unknown"
    
    // MARK: - Audio Session Monitor
    private var audioSession = AVAudioSession.sharedInstance()
    
    // MARK: - Recording Metrics
    private var recordingStartTime: Date?
    private var interruptionCount: Int = 0
    private var lastAudioLevel: Float = 0.0
    private var backgroundNoiseLevel: Float = 0.0
    
    override init() {
        super.init()
        setupLocationManager()
        setupNetworkMonitoring()
        setupAudioSessionNotifications()
    }
    
    // MARK: - Location Setup
    private func setupLocationManager() {
        locationManager.delegate = self
        locationManager.desiredAccuracy = kCLLocationAccuracyHundredMeters // Balanced accuracy/privacy
        locationManager.distanceFilter = 100 // Only update if moved 100m
    }
    
    /// Request location permission (call when user enables location features)
    func requestLocationPermission() {
        locationManager.requestWhenInUseAuthorization()
    }
    
    // MARK: - Network Monitoring
    private func setupNetworkMonitoring() {
        networkMonitor.pathUpdateHandler = { [weak self] path in
            DispatchQueue.main.async {
                self?.updateNetworkType(from: path)
            }
        }
        networkMonitor.start(queue: networkQueue)
    }
    
    private func updateNetworkType(from path: NWPath) {
        if path.usesInterfaceType(.wifi) {
            currentNetworkType = "wifi"
        } else if path.usesInterfaceType(.cellular) {
            currentNetworkType = "cellular" // Could be enhanced to detect 5G/LTE
        } else if path.status == .unsatisfied {
            currentNetworkType = "offline"
        } else {
            currentNetworkType = "other"
        }
    }
    
    // MARK: - Audio Session Monitoring
    private func setupAudioSessionNotifications() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(audioSessionInterrupted(_:)),
            name: AVAudioSession.interruptionNotification,
            object: audioSession
        )
    }
    
    @objc private func audioSessionInterrupted(_ notification: Notification) {
        interruptionCount += 1
    }
    
    // MARK: - Recording Session Tracking
    func startRecordingSession() {
        recordingStartTime = Date()
        interruptionCount = 0
        lastAudioLevel = 0.0
        backgroundNoiseLevel = 0.0
    }
    
    func updateAudioLevel(_ level: Float) {
        guard level.isFinite else { return }
        lastAudioLevel = level
        
        // Simple noise floor estimation (more sophisticated algorithms could be used)
        if backgroundNoiseLevel == 0.0 {
            backgroundNoiseLevel = level
        } else {
            // Exponential moving average for noise floor
            backgroundNoiseLevel = backgroundNoiseLevel * 0.95 + level * 0.05
        }
    }
    
    func endRecordingSession() -> TimeInterval? {
        guard let startTime = recordingStartTime else { return nil }
        return Date().timeIntervalSince(startTime)
    }
    
    // MARK: - Context Collection
    func collectCurrentContext(speechConfidence: Float?) -> SessionContext {
        // Get current location if available
        var latitude: Double?
        var longitude: Double?
        var locationAccuracy: Double?
        
        if let location = currentLocation {
            latitude = location.coordinate.latitude
            longitude = location.coordinate.longitude
            locationAccuracy = location.horizontalAccuracy
        }
        
        return SessionContext(
            sessionId: getCurrentSessionId(),
            location: formatLocationString(),
            device: getDeviceString(),
            relativePosition: 1, // This would be managed by session logic
            
            // Activity context (will be set by the calling view controller)
            activity: nil,
            companionCount: nil,
            audioEnvironment: nil,
            emotionalTrigger: nil,
            
            // Mobile device context
            batteryLevel: getBatteryLevel(),
            networkType: currentNetworkType,
            audioInputSource: getAudioInputSource(),
            
            // Location context
            latitude: latitude,
            longitude: longitude,
            locationAccuracy: locationAccuracy,
            
            // Audio quality metrics
            speechConfidence: speechConfidence?.finiteOrNil,
            audioLevel: lastAudioLevel.nonZeroFiniteOrNil,
            backgroundNoiseLevel: backgroundNoiseLevel.nonZeroFiniteOrNil,
            recordingDuration: endRecordingSession(),
            interruptions: interruptionCount > 0 ? interruptionCount : nil
        )
    }
    
    // MARK: - Private Helpers
    private func getCurrentSessionId() -> String {
        // Simple session ID based on 30-minute windows
        let thirtyMinuteInterval = 30 * 60.0 // 30 minutes in seconds
        let currentTime = Date().timeIntervalSince1970
        let sessionWindow = floor(currentTime / thirtyMinuteInterval)
        return "session-\(Int(sessionWindow))"
    }
    
    private func formatLocationString() -> String? {
        guard let location = currentLocation else { return nil }
        return String(format: "%.4f,%.4f", location.coordinate.latitude, location.coordinate.longitude)
    }
    
    private func getDeviceString() -> String {
        return UIDevice.current.model + " " + UIDevice.current.systemVersion
    }
    
    private func getBatteryLevel() -> Float? {
        UIDevice.current.isBatteryMonitoringEnabled = true
        let batteryLevel = UIDevice.current.batteryLevel
        return batteryLevel >= 0 ? batteryLevel : nil
    }
    
    private func getAudioInputSource() -> String? {
        do {
            let currentRoute = audioSession.currentRoute
            let input = currentRoute.inputs.first
            
            switch input?.portType {
            case .builtInMic:
                return "built-in"
            case .bluetoothLE, .bluetoothA2DP, .bluetoothHFP:
                return "bluetooth"
            case .headsetMic:
                return "wired"
            case .airPlay:
                return "airplay"
            default:
                return input?.portType.rawValue ?? "unknown"
            }
        } catch {
            return nil
        }
    }
    
    deinit {
        networkMonitor.cancel()
        NotificationCenter.default.removeObserver(self)
    }
}

private extension Float {
    var finiteOrNil: Float? {
        isFinite ? self : nil
    }

    var nonZeroFiniteOrNil: Float? {
        guard isFinite, self != 0 else { return nil }
        return self
    }
}

// MARK: - Location Manager Delegate
extension MobileContextCollector: CLLocationManagerDelegate {
    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        currentLocation = locations.last
    }
    
    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        print("Location error: \(error.localizedDescription)")
    }
    
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        switch manager.authorizationStatus {
        case .authorizedWhenInUse, .authorizedAlways:
            locationManager.startUpdatingLocation()
        case .denied, .restricted:
            currentLocation = nil
        case .notDetermined:
            break
        @unknown default:
            break
        }
    }
}
