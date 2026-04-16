import UIKit

final class ThemeManager {
    static let shared = ThemeManager()

    static let themeDidChange = Notification.Name("ThemeManager.themeDidChange")

    private static let defaultsKey = "ThemeManager.currentThemeID"

    let allThemes: [Theme] = [KaiTheme(), AinaTheme(), LehuaTheme()]

    private(set) var current: Theme

    private init() {
        let stored = UserDefaults.standard.string(forKey: Self.defaultsKey)
        current = allThemes.first { $0.id == stored } ?? KaiTheme()
    }

    func setTheme(_ theme: Theme) {
        current = theme
        UserDefaults.standard.set(theme.id, forKey: Self.defaultsKey)
        NotificationCenter.default.post(name: Self.themeDidChange, object: theme)
    }
}
