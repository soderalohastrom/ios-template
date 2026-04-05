import UIKit
import AVFoundation

@available(iOS 17, *)
class AudioClipListViewController: UIViewController {

    private let tableView = UITableView(frame: .zero, style: .insetGrouped)
    private var clips: [AudioClip] = []
    private var audioPlayer: AVAudioPlayer?

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Audio Clips"
        view.backgroundColor = .systemBackground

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
        clips = AudioClipPersistenceManager.shared.fetchAllClips()
        tableView.reloadData()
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

    private func playClip(_ clip: AudioClip) {
        let documentsPath = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let fileURL = documentsPath.appendingPathComponent(clip.audioFilename)

        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            print("❌ Audio file not found: \(fileURL.lastPathComponent)")
            return
        }

        do {
            audioPlayer = try AVAudioPlayer(contentsOf: fileURL)
            audioPlayer?.play()
            print("▶️ Playing: \(fileURL.lastPathComponent)")
        } catch {
            print("❌ Playback error: \(error)")
        }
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
        content.text = "\(syncIndicator(for: clip)) \(dateStr)"
        content.secondaryText = "\(sourceChannelBadge(clip.sourceChannel)) · \(clip.audioFilename)"
        content.secondaryTextProperties.color = .secondaryLabel
        content.secondaryTextProperties.font = .systemFont(ofSize: 12)
        cell.contentConfiguration = content

        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        playClip(clips[indexPath.row])
    }
}
