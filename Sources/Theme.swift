import SwiftUI
import UIKit
import CoreText

// MARK: - Palette

struct RecallPalette {
    let bg: Color
    let surface: Color
    let surfaceSubtle: Color
    let surfaceHigh: Color
    let ink: Color
    let muted: Color
    let outline: Color

    let violet: Color
    let violetBright: Color
    let violetSoft: Color
    let onVioletSoft: Color
    let deepInk: Color

    let lime: Color
    let limeContainer: Color
    let onLimeContainer: Color

    let coral: Color
    let coralContainer: Color
    let onCoralContainer: Color

    let skyContainer: Color
    let onSkyContainer: Color

    let heroStart: Color
    let heroEnd: Color
    let heroOrb: Color

    let isTrueBlack: Bool
    let isDark: Bool

    static let light = RecallPalette(
        bg: Color(hex: 0xF8F6F1),
        surface: Color(hex: 0xFFFFFF),
        surfaceSubtle: Color(hex: 0xEFEDE6),
        surfaceHigh: Color(hex: 0xE6E2D8),
        ink: Color(hex: 0x151412),
        muted: Color(hex: 0x6B6860),
        outline: Color(hex: 0xE4E0D6),
        violet: Color(hex: 0x5B3DF5),
        violetBright: Color(hex: 0x7B5CFA),
        violetSoft: Color(hex: 0xEBE6FF),
        onVioletSoft: Color(hex: 0x5B3DF5),
        deepInk: Color(hex: 0x2B1896),
        lime: Color(hex: 0xC9F269),
        limeContainer: Color(hex: 0xEBF8C7),
        onLimeContainer: Color(hex: 0x2E4705),
        coral: Color(hex: 0xF6A593),
        coralContainer: Color(hex: 0xFCEAE5),
        onCoralContainer: Color(hex: 0x9E2F1B),
        skyContainer: Color(hex: 0xE3F0FC),
        onSkyContainer: Color(hex: 0x1D4E80),
        heroStart: Color(hex: 0x5B3DF5),
        heroEnd: Color(hex: 0x7B5CFA),
        heroOrb: Color(hex: 0x8C72FF),
        isTrueBlack: false,
        isDark: false
    )

    static let dark = RecallPalette(
        bg: Color(hex: 0x111115),
        surface: Color(hex: 0x1B1B22),
        surfaceSubtle: Color(hex: 0x25252F),
        surfaceHigh: Color(hex: 0x30303C),
        ink: Color(hex: 0xF4F3EE),
        muted: Color(hex: 0x9E9B92),
        outline: Color(hex: 0x2D2D38),
        violet: Color(hex: 0x7B61FF),
        violetBright: Color(hex: 0x8F76FF),
        violetSoft: Color(hex: 0x271F52),
        onVioletSoft: Color(hex: 0xBBAEFF),
        deepInk: Color(hex: 0xDAD3FF),
        lime: Color(hex: 0xC4F05E),
        limeContainer: Color(hex: 0x263310),
        onLimeContainer: Color(hex: 0xD6F785),
        coral: Color(hex: 0xFF8C74),
        coralContainer: Color(hex: 0x3A1E19),
        onCoralContainer: Color(hex: 0xFFB4A4),
        skyContainer: Color(hex: 0x142A40),
        onSkyContainer: Color(hex: 0x9ACBFF),
        heroStart: Color(hex: 0x4F32DE),
        heroEnd: Color(hex: 0x7254F5),
        heroOrb: Color(hex: 0x8F76FF),
        isTrueBlack: false,
        isDark: true
    )

    static let trueBlack = RecallPalette(
        bg: Color(hex: 0x000000),
        surface: Color(hex: 0x0D0D10),
        surfaceSubtle: Color(hex: 0x17171D),
        surfaceHigh: Color(hex: 0x22222B),
        ink: Color(hex: 0xFFFFFF),
        muted: Color(hex: 0xA1A1AA),
        outline: Color(hex: 0x23232C),
        violet: Color(hex: 0x846BFF),
        violetBright: Color(hex: 0x8F76FF),
        violetSoft: Color(hex: 0x1E1740),
        onVioletSoft: Color(hex: 0xC4B8FF),
        deepInk: Color(hex: 0xE0DAFF),
        lime: Color(hex: 0xCCF765),
        limeContainer: Color(hex: 0x192408),
        onLimeContainer: Color(hex: 0xD9FA8B),
        coral: Color(hex: 0xFF907A),
        coralContainer: Color(hex: 0x2A120E),
        onCoralContainer: Color(hex: 0xFFB9AA),
        skyContainer: Color(hex: 0x0E2033),
        onSkyContainer: Color(hex: 0x9ED0FF),
        heroStart: Color(hex: 0x4C2FE0),
        heroEnd: Color(hex: 0x6B4CF5),
        heroOrb: Color(hex: 0x896FFF),
        isTrueBlack: true,
        isDark: true
    )
}

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255.0,
            green: Double((hex >> 8) & 0xFF) / 255.0,
            blue: Double(hex & 0xFF) / 255.0,
            opacity: alpha
        )
    }
}

// MARK: - Fonts

enum RecallFont {
    static let groteskRegular = "SpaceGrotesk-Regular"
    static let groteskMedium = "SpaceGrotesk-Medium"
    static let groteskSemiBold = "SpaceGrotesk-SemiBold"
    static let groteskBold = "SpaceGrotesk-Bold"
    static let interRegular = "Inter-Regular"
    static let interMedium = "Inter-Medium"
    static let interSemiBold = "Inter-SemiBold"
    static let interBold = "Inter-Bold"
    static let monoRegular = "JetBrainsMono-Regular"
    static let monoMedium = "JetBrainsMono-Medium"

    static var allFiles = [
        "spacegrotesk-400", "spacegrotesk-500", "spacegrotesk-600", "spacegrotesk-700",
        "inter-400", "inter-500", "inter-600", "inter-700",
        "jetbrainsmono-400", "jetbrainsmono-500"
    ]

    static func registerAll() {
        for name in allFiles {
            guard let url = Bundle.main.url(forResource: name, withExtension: "ttf")
                ?? Bundle.main.url(forResource: name, withExtension: "ttf", subdirectory: "Fonts") else { continue }
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
    }

    static func grotesk(_ size: CGFloat, _ weight: Font.Weight = .bold) -> Font {
        Font.custom(name(for: weight, family: .grotesk), size: size)
    }
    static func inter(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        Font.custom(name(for: weight, family: .inter), size: size)
    }
    static func mono(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        Font.custom(weight == .medium || weight == .semibold || weight == .bold ? monoMedium : monoRegular, size: size)
    }

    enum Family { case grotesk, inter }

    private static func name(for weight: Font.Weight, family: Family) -> String {
        switch family {
        case .grotesk:
            switch weight {
            case .bold, .heavy, .black: return groteskBold
            case .semibold: return groteskSemiBold
            case .medium: return groteskMedium
            default: return groteskRegular
            }
        case .inter:
            switch weight {
            case .bold, .heavy, .black: return interBold
            case .semibold: return interSemiBold
            case .medium: return interMedium
            default: return interRegular
            }
        }
    }
}

// MARK: - Type scale

extension Text {
    func displayStyle(_ color: Color) -> Text {
        self.font(RecallFont.grotesk(31, .bold)).foregroundColor(color)
    }
    func headlineStyle(_ color: Color) -> Text {
        self.font(RecallFont.grotesk(24, .bold)).foregroundColor(color)
    }
    func titleStyle(_ color: Color) -> Text {
        self.font(RecallFont.grotesk(18, .semibold)).foregroundColor(color)
    }
    func bodyStyle(_ color: Color) -> Text {
        self.font(RecallFont.inter(15)).foregroundColor(color)
    }
    func bodySmallStyle(_ color: Color) -> Text {
        self.font(RecallFont.inter(12.5)).foregroundColor(color)
    }
    func labelStyle(_ color: Color) -> Text {
        self.font(RecallFont.mono(11, .medium)).foregroundColor(color)
    }
}

// MARK: - Environment

private struct PaletteKey: EnvironmentKey {
    static let defaultValue = RecallPalette.light
}
private struct StringsKey: EnvironmentKey {
    static let defaultValue = RecallStrings.english
}
private struct HapticsKey: EnvironmentKey {
    static let defaultValue = true
}

extension EnvironmentValues {
    var palette: RecallPalette {
        get { self[PaletteKey.self] }
        set { self[PaletteKey.self] = newValue }
    }
    var strings: RecallStrings {
        get { self[StringsKey.self] }
        set { self[StringsKey.self] = newValue }
    }
    var hapticsEnabled: Bool {
        get { self[HapticsKey.self] }
        set { self[HapticsKey.self] = newValue }
    }
}

// MARK: - Shapes

enum RecallRadius {
    static let card: CGFloat = 22
    static let hero: CGFloat = 26
    static let field: CGFloat = 18
    static let pill: CGFloat = 50
    static let chip: CGFloat = 14
}
