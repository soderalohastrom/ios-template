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
        let timelineVC = ModernRecordingViewController()
        timelineVC.tabBarItem = UITabBarItem(
            title: "Timeline",
            image: UIImage(systemName: "clock"),
            selectedImage: UIImage(systemName: "clock.fill")
        )
        
        let searchVC = SearchViewController()
        searchVC.tabBarItem = UITabBarItem(
            title: "Search",
            image: UIImage(systemName: "magnifyingglass"),
            selectedImage: UIImage(systemName: "magnifyingglass")
        )
        
        let todosVC = ToDosViewController()
        todosVC.tabBarItem = UITabBarItem(
            title: "ToDos",
            image: UIImage(systemName: "list.bullet"),
            selectedImage: UIImage(systemName: "list.bullet")
        )

        var tabs = [
            UINavigationController(rootViewController: timelineVC),
            UINavigationController(rootViewController: searchVC),
            UINavigationController(rootViewController: todosVC),
        ]

        if #available(iOS 17, *) {
            let clipsVC = AudioClipListViewController()
            clipsVC.tabBarItem = UITabBarItem(
                title: "Clips",
                image: UIImage(systemName: "waveform"),
                selectedImage: UIImage(systemName: "waveform.circle.fill")
            )
            tabs.append(UINavigationController(rootViewController: clipsVC))
        }

        viewControllers = tabs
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

// Placeholder ViewControllers
class SearchViewController: UIViewController {
    private let titleLabel = UILabel()

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Search"
        titleLabel.text = "Search"
        titleLabel.textAlignment = .center
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(titleLabel)
        NSLayoutConstraint.activate([
            titleLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            titleLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor)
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

class ToDosViewController: UIViewController {
    private let titleLabel = UILabel()

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "ToDos"
        titleLabel.text = "ToDos"
        titleLabel.textAlignment = .center
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(titleLabel)
        NSLayoutConstraint.activate([
            titleLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            titleLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor)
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