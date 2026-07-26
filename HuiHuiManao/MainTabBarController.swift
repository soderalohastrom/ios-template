import UIKit

class MainTabBarController: UITabBarController {

    override func viewDidLoad() {
        super.viewDidLoad()
        setupTabBar()
        setupViewControllers()
        applyTheme()
        NotificationCenter.default.addObserver(self, selector: #selector(themeDidChange), name: ThemeManager.themeDidChange, object: nil)
    }

    @objc private func themeDidChange() { applyTheme() }

    private func applyTheme() {
        let t = ThemeManager.shared.current
        tabBar.backgroundColor = t.background
        tabBar.tintColor = t.primary
        tabBar.unselectedItemTintColor = t.labelSecondary
        tabBar.layer.borderColor = t.separator.cgColor
        tabBar.layer.shadowColor = t.label.cgColor

        for vc in viewControllers ?? [] {
            if let nav = vc as? UINavigationController {
                let appearance = UINavigationBarAppearance()
                appearance.configureWithOpaqueBackground()
                appearance.backgroundColor = t.background
                appearance.titleTextAttributes = [.foregroundColor: t.label]
                appearance.largeTitleTextAttributes = [.foregroundColor: t.label]
                nav.navigationBar.standardAppearance = appearance
                nav.navigationBar.scrollEdgeAppearance = appearance
                nav.navigationBar.tintColor = t.primary
            }
        }
    }

    private func setupTabBar() {
        tabBar.layer.borderWidth = 0.5
        tabBar.shadowImage = UIImage()
        tabBar.backgroundImage = UIImage()
        tabBar.layer.shadowOpacity = 0.05
        tabBar.layer.shadowOffset = CGSize(width: 0, height: -1)
        tabBar.layer.shadowRadius = 4
    }

    private func setupViewControllers() {
        let contextVC = PlaceholderTabViewController(title: "Context")
        contextVC.tabBarItem = UITabBarItem(
            title: "Context",
            image: UIImage(systemName: "sparkles.rectangle.stack"),
            selectedImage: UIImage(systemName: "sparkles.rectangle.stack.fill")
        )

        let timelineVC = PlaceholderTabViewController(title: "Timeline")
        timelineVC.tabBarItem = UITabBarItem(
            title: "Timeline",
            image: UIImage(systemName: "clock"),
            selectedImage: UIImage(systemName: "clock.fill")
        )

        let speakVC = ModernRecordingViewController()
        speakVC.title = "Speak"
        speakVC.tabBarItem = makeSpeakTabBarItem()

        let clipsVC: UIViewController
        if #available(iOS 17, *) {
            clipsVC = AudioClipListViewController()
        } else {
            clipsVC = PlaceholderTabViewController(title: "Clips")
        }
        clipsVC.tabBarItem = UITabBarItem(
            title: "Clips",
            image: UIImage(systemName: "waveform"),
            selectedImage: UIImage(systemName: "waveform.circle.fill")
        )

        let settingsVC = PlaceholderTabViewController(title: "Settings")
        settingsVC.tabBarItem = UITabBarItem(
            title: "Settings",
            image: UIImage(systemName: "gearshape"),
            selectedImage: UIImage(systemName: "gearshape.fill")
        )

        viewControllers = [
            UINavigationController(rootViewController: contextVC),
            UINavigationController(rootViewController: timelineVC),
            UINavigationController(rootViewController: speakVC),
            UINavigationController(rootViewController: clipsVC),
            UINavigationController(rootViewController: settingsVC),
        ]
        selectedIndex = 2
    }

    private func makeSpeakTabBarItem() -> UITabBarItem {
        let normalConfiguration = UIImage.SymbolConfiguration(pointSize: 24, weight: .semibold)
        let selectedConfiguration = UIImage.SymbolConfiguration(pointSize: 27, weight: .bold)
        let item = UITabBarItem(
            title: "Speak",
            image: UIImage(systemName: "mic.circle", withConfiguration: normalConfiguration),
            selectedImage: UIImage(systemName: "mic.circle.fill", withConfiguration: selectedConfiguration)
        )
        item.imageInsets = UIEdgeInsets(top: -2, left: 0, bottom: 2, right: 0)
        return item
    }

#if DEBUG
    override var canBecomeFirstResponder: Bool { true }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        becomeFirstResponder()
    }

    override func motionEnded(_ motion: UIEvent.EventSubtype, with event: UIEvent?) {
        super.motionEnded(motion, with: event)
        guard motion == .motionShake else { return }
        let presenter = presentedViewController ?? self
        DebugThemePicker.present(from: presenter)
    }
#endif
}

private final class PlaceholderTabViewController: UIViewController {
    private let placeholderTitle: String
    private let titleLabel = UILabel()

    init(title: String) {
        placeholderTitle = title
        super.init(nibName: nil, bundle: nil)
        self.title = title
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        titleLabel.text = placeholderTitle
        titleLabel.textAlignment = .center
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(titleLabel)
        NSLayoutConstraint.activate([
            titleLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            titleLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor),
        ])
        applyTheme()
        NotificationCenter.default.addObserver(self, selector: #selector(themeDidChange), name: ThemeManager.themeDidChange, object: nil)
    }

    @objc private func themeDidChange() { applyTheme() }

    private func applyTheme() {
        let t = ThemeManager.shared.current
        view.backgroundColor = t.background
        titleLabel.font = t.titleFont
        titleLabel.textColor = t.label
    }
}
