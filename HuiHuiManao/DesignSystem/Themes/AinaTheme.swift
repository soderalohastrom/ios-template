import UIKit

struct AinaTheme: Theme {
    let id = "aina"
    let displayName = "ʻĀina"

    var background: UIColor {
        ThemeColor.dynamic(light: ThemeColor.hex(0xF7F2E8),
                           dark:  ThemeColor.hex(0x1A130C))
    }

    var surface: UIColor {
        ThemeColor.dynamic(light: ThemeColor.hex(0xEFE8D8),
                           dark:  ThemeColor.hex(0x241C14))
    }

    var surfaceRaised: UIColor {
        ThemeColor.dynamic(light: ThemeColor.hex(0xE6DCC8),
                           dark:  ThemeColor.hex(0x2E251B))
    }

    var primary: UIColor {
        ThemeColor.dynamic(light: ThemeColor.hex(0x3A5F3A),
                           dark:  ThemeColor.hex(0x6A9A6A))
    }

    var accent: UIColor {
        ThemeColor.dynamic(light: ThemeColor.hex(0xC87A4F),
                           dark:  ThemeColor.hex(0xE5A472))
    }

    var label: UIColor {
        ThemeColor.dynamic(light: ThemeColor.hex(0x2A1F14),
                           dark:  ThemeColor.hex(0xF0E6D4))
    }

    var labelSecondary: UIColor {
        ThemeColor.dynamic(light: ThemeColor.hex(0x6A5A44),
                           dark:  ThemeColor.hex(0x9C8C74))
    }

    var separator: UIColor {
        ThemeColor.dynamic(light: ThemeColor.hex(0xD6CBB4),
                           dark:  ThemeColor.hex(0x3B2F22))
    }
}
