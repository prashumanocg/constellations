import SwiftUI

enum Background: String, CaseIterable {
    case midnight = "Midnight", nebula = "Nebula", aurora = "Aurora"
    case cover = "Album cover", black = "Black", wallpaper = "My wallpaper"
}

enum StarColour: String, CaseIterable {
    case cover = "From album cover", gold = "Gold", ice = "Ice blue", rose = "Rose"
    case mint = "Mint", violet = "Violet", white = "White", rainbow = "Rainbow"

    var fixed: Color? {
        switch self {
        case .cover, .rainbow: return nil
        case .gold: return Color(hue: 0.11, saturation: 0.6, brightness: 1)
        case .ice: return Color(hue: 0.57, saturation: 0.55, brightness: 1)
        case .rose: return Color(hue: 0.94, saturation: 0.5, brightness: 1)
        case .mint: return Color(hue: 0.42, saturation: 0.55, brightness: 1)
        case .violet: return Color(hue: 0.74, saturation: 0.5, brightness: 1)
        case .white: return .white
        }
    }
}

enum LineStyle: String, CaseIterable {
    case mixed = "Surprise me", curved = "Curved", straight = "Straight", web = "Constellation web", none = "No lines"
}

/// Typefaces that ship with macOS. Scripts they lack fall back to a system font.
enum Typeface: String, CaseIterable {
    case serif = "Storybook", rounded = "Bubbly", mono = "Terminal", typewriter = "Typewriter", notebook = "Notebook"
    case chalk = "Chalk", marker = "Marker", love = "Love letter", poster = "Poster"

    func font(_ size: Double, heavy: Bool) -> Font {
        let weight: Font.Weight = heavy ? .heavy : .semibold
        func named(_ name: String) -> Font { .custom(name, fixedSize: size) }
        switch self {
        case .serif: return .system(size: size, weight: weight, design: .serif)
        case .rounded: return .system(size: size, weight: weight, design: .rounded)
        case .mono: return .system(size: size, weight: weight, design: .monospaced)
        case .typewriter: return named(heavy ? "AmericanTypewriter-Bold" : "AmericanTypewriter-Semibold")
        case .notebook: return named(heavy ? "Noteworthy-Bold" : "Noteworthy-Light")
        case .chalk: return named("Chalkduster")
        case .marker: return named(heavy ? "MarkerFelt-Wide" : "MarkerFelt-Thin")
        case .love: return named(heavy ? "SnellRoundhand-Black" : "SnellRoundhand-Bold")
        case .poster: return named(heavy ? "Futura-CondensedExtraBold" : "Futura-Medium")
        }
    }
}
