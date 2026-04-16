import UIKit

struct LehuaTheme: Theme {
    let id = "lehua"
    let displayName = "Lehua"

    var background: UIColor {
        ThemeColor.dynamic(light: ThemeColor.hex(0xFFFFFF),
                           dark:  ThemeColor.hex(0x000000))
    }

    var surface: UIColor {
        ThemeColor.dynamic(light: ThemeColor.hex(0xF5F5F7),
                           dark:  ThemeColor.hex(0x0E0E10))
    }

    var surfaceRaised: UIColor {
        ThemeColor.dynamic(light: ThemeColor.hex(0xEBEBEF),
                           dark:  ThemeColor.hex(0x161618))
    }

    var primary: UIColor {
        ThemeColor.dynamic(light: ThemeColor.hex(0x0A0A0A),
                           dark:  ThemeColor.hex(0xFFFFFF))
    }

    var accent: UIColor {
        ThemeColor.dynamic(light: ThemeColor.hex(0xE63946),
                           dark:  ThemeColor.hex(0xFF4D5A))
    }

    var label: UIColor {
        ThemeColor.dynamic(light: ThemeColor.hex(0x0A0A0A),
                           dark:  ThemeColor.hex(0xFFFFFF))
    }

    var labelSecondary: UIColor {
        ThemeColor.dynamic(light: ThemeColor.hex(0x6E6E73),
                           dark:  ThemeColor.hex(0x8E8E93))
    }

    var separator: UIColor {
        ThemeColor.dynamic(light: ThemeColor.hex(0xD2D2D7),
                           dark:  ThemeColor.hex(0x2C2C2E))
    }
}
