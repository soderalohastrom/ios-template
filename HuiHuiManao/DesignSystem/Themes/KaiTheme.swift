import UIKit

struct KaiTheme: Theme {
    let id = "kai"
    let displayName = "Kai"

    var background: UIColor {
        ThemeColor.dynamic(light: ThemeColor.hex(0xFEFEFF),
                           dark:  ThemeColor.hex(0x0A0F14))
    }

    var surface: UIColor {
        ThemeColor.dynamic(light: ThemeColor.hex(0xF4F8FB),
                           dark:  ThemeColor.hex(0x131A22))
    }

    var surfaceRaised: UIColor {
        ThemeColor.dynamic(light: ThemeColor.hex(0xEAF1F7),
                           dark:  ThemeColor.hex(0x1B2330))
    }

    var primary: UIColor {
        ThemeColor.dynamic(light: ThemeColor.hex(0x0E6BA8),
                           dark:  ThemeColor.hex(0x8FC8E2))
    }

    var accent: UIColor {
        ThemeColor.dynamic(light: ThemeColor.hex(0x8FC8E2),
                           dark:  ThemeColor.hex(0xFF6B4A))
    }

    var label: UIColor {
        ThemeColor.dynamic(light: ThemeColor.hex(0x0A0E14),
                           dark:  ThemeColor.hex(0xF3F6FA))
    }

    var labelSecondary: UIColor {
        ThemeColor.dynamic(light: ThemeColor.hex(0x6B7480),
                           dark:  ThemeColor.hex(0x8B95A5))
    }

    var separator: UIColor {
        ThemeColor.dynamic(light: ThemeColor.hex(0xDBE3EB),
                           dark:  ThemeColor.hex(0x283242))
    }
}
