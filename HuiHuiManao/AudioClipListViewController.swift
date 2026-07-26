import UIKit
import AVFoundation

@available(iOS 17, *)
class AudioClipListViewController: UIViewController {

    private let tableView = UITableView(frame: .zero, style: .insetGrouped)
    private let emptyStateLabel: UILabel = {
        let label = UILabel()
        label.text = "No local audio clips yet.\nRecord from Speak, then return here."
        label.textAlignment = .center
        label.textColor = .secondaryLabel
        label.font = .systemFont(ofSize: 16)
        label.numberOfLines = 0
        return label
    }()
    private var clips: [AudioClip] = []
    private var audioPlayer: AVAudioPlayer?

    private enum LocalAudioState {
        case playable(URL, Int64)
        case missing(URL)
        case empty(URL)
        case tooSmall(URL, Int64)

        var detailText: String {
            switch self {
            case .playable(_, let size):
                return ByteCountFormatter.string(fromByteCount: size, countStyle: .file)
            case .missing:
                return "missing local file"
            case .empty:
                return "empty local file"
            case .tooSmall(_, let size):
                return "invalid local file (\(ByteCountFormatter.string(fromByteCount: size, countStyle: .file)))"
            }
        }
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Audio Clips"
        view.backgroundColor = .systemBackground
        navigationItem.rightBarButtonItem = UIBarButtonItem(
            title: "Clean Up",
            style: .plain,
            target: self,
            action: #selector(cleanUpTapped)
        )

        tableView.delegate = self
        tableView.dataSource = self
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "ClipCell")
        view.addSubview(tableView)

        tableView.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            tableView.topAnchor.constraint(equalTo: view.topAnchor),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        loadClips()
    }

    private func loadClips() {
        let removedCount = AudioClipPersistenceManager.shared.cleanupInvalidLocalClips()
        if removedCount > 0 {
            print("🧹 Clips tab removed \(removedCount) invalid local clip(s)")
        }

        clips = AudioClipPersistenceManager.shared.fetchAllClips()
        tableView.backgroundView = clips.isEmpty ? emptyStateLabel : nil
        navigationItem.rightBarButtonItem?.isEnabled = !clips.isEmpty
        tableView.reloadData()
    }

    @objc private func cleanUpTapped() {
        let removedCount = AudioClipPersistenceManager.shared.cleanupInvalidLocalClips()
        loadClips()

        let message = removedCount == 1
            ? "Removed 1 invalid local clip."
            : "Removed \(removedCount) invalid local clips."
        let alert = UIAlertController(title: "Cleanup Complete", message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }

    private func syncIndicator(for clip: AudioClip) -> String {
        if clip.isExpiringSoon { return "⚠️" }
        return clip.cloudSynced ? "✓" : "○"
    }

    private func sourceChannelBadge(_ channel: String) -> String {
        switch channel {
        case "ios_app": return "🎙 ios"
        case "whatsapp": return "💬 wa"
        case "telegram": return "✈️ tg"
        case "sms_paste": return "📱 sms"
        case "sendto": return "📎 send"
        default: return "📌 \(channel)"
        }
    }

    private func fileURL(for clip: AudioClip) -> URL {
        let documentsPath = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return documentsPath.appendingPathComponent(clip.audioFilename)
    }

    private func localAudioState(for clip: AudioClip) -> LocalAudioState {
        let fileURL = fileURL(for: clip)
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            return .missing(fileURL)
        }

        let size = ((try? FileManager.default.attributesOfItem(atPath: fileURL.path)[.size]) as? NSNumber)?.int64Value ?? 0
        if size == 0 {
            return .empty(fileURL)
        }

        // A valid m4a header can be small, but real recorded clips should not be this small.
        if size < Config.minimumLocalAudioClipBytes {
            return .tooSmall(fileURL, size)
        }

        return .playable(fileURL, size)
    }

    private func playClip(_ clip: AudioClip) {
        let state = localAudioState(for: clip)
        guard case .playable(let fileURL, _) = state else {
            print("❌ Audio file unavailable: \(clip.audioFilename) — \(state.detailText)")
            showPlaybackAlert(title: "Clip Unavailable", message: "\(clip.audioFilename)\n\(state.detailText)")
            return
        }

        do {
            let audioSession = AVAudioSession.sharedInstance()
            try audioSession.setCategory(.playback, mode: .default, options: [.duckOthers])
            try audioSession.setActive(true)

            audioPlayer = try AVAudioPlayer(contentsOf: fileURL)
            audioPlayer?.prepareToPlay()
            audioPlayer?.play()
            print("▶️ Playing: \(fileURL.lastPathComponent)")
        } catch {
            let message = playbackErrorMessage(for: error, fileURL: fileURL)
            print("❌ Playback error: \(message)")
            showPlaybackAlert(title: "Playback Error", message: message)
        }
    }

    private func playbackErrorMessage(for error: Error, fileURL: URL) -> String {
        let nsError = error as NSError
        let codeDescription = osStatusDescription(nsError.code)
        let size = ((try? FileManager.default.attributesOfItem(atPath: fileURL.path)[.size]) as? NSNumber)?.int64Value ?? 0
        let sizeText = ByteCountFormatter.string(fromByteCount: size, countStyle: .file)
        return "\(fileURL.lastPathComponent)\n\(codeDescription)\nFile size: \(sizeText)"
    }

    private func osStatusDescription(_ code: Int) -> String {
        let scalar = UInt32(bitPattern: Int32(code))
        let bytes = [
            UInt8((scalar >> 24) & 0xFF),
            UInt8((scalar >> 16) & 0xFF),
            UInt8((scalar >> 8) & 0xFF),
            UInt8(scalar & 0xFF)
        ]
        let fourCC = String(bytes: bytes, encoding: .macOSRoman) ?? "\(code)"
        return "OSStatus \(code) (\(fourCC))"
    }

    private func showPlaybackAlert(title: String, message: String) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }
}

// MARK: - UITableViewDelegate & DataSource

@available(iOS 17, *)
extension AudioClipListViewController: UITableViewDelegate, UITableViewDataSource {
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        clips.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "ClipCell", for: indexPath)
        let clip = clips[indexPath.row]

        let formatter = DateFormatter()
        formatter.dateFormat = "MMM d, HH:mm"
        let dateStr = formatter.string(from: clip.capturedAt)

        var content = cell.defaultContentConfiguration()
        let localState = localAudioState(for: clip)
        content.text = "\(syncIndicator(for: clip)) \(dateStr)"
        content.secondaryText = "\(sourceChannelBadge(clip.sourceChannel)) · \(localState.detailText) · \(clip.audioFilename)"
        content.secondaryTextProperties.color = .secondaryLabel
        content.secondaryTextProperties.font = .systemFont(ofSize: 12)
        cell.contentConfiguration = content
        cell.accessoryType = {
            if case .playable = localState {
                return .disclosureIndicator
            }
            return .none
        }()

        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        playClip(clips[indexPath.row])
    }
}
