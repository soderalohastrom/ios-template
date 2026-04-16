import UIKit

class MainTabBarController: UITabBarController {
    
    override func viewDidLoad() {
        super.viewDidLoad()
        setupTabBar()
        setupViewControllers()
    }
    
    private func setupTabBar() {
        tabBar.backgroundColor = .systemBackground
        tabBar.tintColor = .label
        tabBar.unselectedItemTintColor = .secondaryLabel
        tabBar.layer.borderWidth = 0.5
        tabBar.layer.borderColor = UIColor.separator.cgColor
        
        // Remove the default shadow
        tabBar.shadowImage = UIImage()
        tabBar.backgroundImage = UIImage()
        
        // Add custom shadow
        tabBar.layer.shadowColor = UIColor.black.cgColor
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
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        title = "Search"
        
        let label = UILabel()
        label.text = "Search"
        label.font = .systemFont(ofSize: 24, weight: .bold)
        label.textAlignment = .center
        label.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(label)
        
        NSLayoutConstraint.activate([
            label.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            label.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])
    }
}

class ToDosViewController: UIViewController {
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        title = "ToDos"
        
        let label = UILabel()
        label.text = "ToDos"
        label.font = .systemFont(ofSize: 24, weight: .bold)
        label.textAlignment = .center
        label.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(label)
        
        NSLayoutConstraint.activate([
            label.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            label.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])
    }
}