#if DEBUG
import UIKit

enum DebugThemePicker {
    static func present(from presenter: UIViewController) {
        let manager = ThemeManager.shared
        let alert = UIAlertController(
            title: "Theme",
            message: "Current: \(manager.current.displayName)",
            preferredStyle: .actionSheet
        )

        for theme in manager.allThemes {
            let isCurrent = theme.id == manager.current.id
            let title = isCurrent ? "✓ \(theme.displayName)" : theme.displayName
            alert.addAction(UIAlertAction(title: title, style: .default) { _ in
                manager.setTheme(theme)
            })
        }

        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))

        if let popover = alert.popoverPresentationController {
            popover.sourceView = presenter.view
            popover.sourceRect = CGRect(
                x: presenter.view.bounds.midX,
                y: presenter.view.bounds.midY,
                width: 0,
                height: 0
            )
            popover.permittedArrowDirections = []
        }

        presenter.present(alert, animated: true)
    }
}
#endif
