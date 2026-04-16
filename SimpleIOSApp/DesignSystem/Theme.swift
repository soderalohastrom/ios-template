import UIKit

protocol Theme {
    var id: String { get }
    var displayName: String { get }

    var background: UIColor { get }
    var surface: UIColor { get }
    var surfaceRaised: UIColor { get }
    var primary: UIColor { get }
    var accent: UIColor { get }
    var label: UIColor { get }
    var labelSecondary: UIColor { get }
    var separator: UIColor { get }

    var titleFont: UIFont { get }
    var headlineFont: UIFont { get }
    var bodyFont: UIFont { get }
    var monoFont: UIFont { get }

    var spacing: Spacing { get }
    var cornerRadius: CornerRadii { get }
}

struct Spacing {
    let xs: CGFloat
    let sm: CGFloat
    let md: CGFloat
    let lg: CGFloat
    let xl: CGFloat

    static let standard = Spacing(xs: 4, sm: 8, md: 16, lg: 24, xl: 32)
}

struct CornerRadii {
    let sm: CGFloat
    let md: CGFloat
    let lg: CGFloat
    let pill: CGFloat

    static let standard = CornerRadii(sm: 6, md: 10, lg: 16, pill: 999)
}

enum ThemeColor {
    static func dynamic(light: UIColor, dark: UIColor) -> UIColor {
        UIColor { trait in
            trait.userInterfaceStyle == .dark ? dark : light
        }
    }

    static func hex(_ rgb: UInt32, alpha: CGFloat = 1) -> UIColor {
        let r = CGFloat((rgb >> 16) & 0xFF) / 255.0
        let g = CGFloat((rgb >> 8) & 0xFF) / 255.0
        let b = CGFloat(rgb & 0xFF) / 255.0
        return UIColor(red: r, green: g, blue: b, alpha: alpha)
    }
}

extension Theme {
    var titleFont: UIFont { .systemFont(ofSize: 28, weight: .bold) }
    var headlineFont: UIFont { .systemFont(ofSize: 20, weight: .semibold) }
    var bodyFont: UIFont { .systemFont(ofSize: 16, weight: .regular) }
    var monoFont: UIFont { .monospacedSystemFont(ofSize: 14, weight: .regular) }

    var spacing: Spacing { .standard }
    var cornerRadius: CornerRadii { .standard }
}
