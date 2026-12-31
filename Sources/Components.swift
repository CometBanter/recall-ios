import SwiftUI

// MARK: - Hero card (violet gradient with soft orb)

struct RecallHeroCard<Content: View>: View {
    @Environment(\.palette) private var palette
    var content: () -> Content

    init(@ViewBuilder content: @escaping () -> Content) {
        self.content = content
    }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            RoundedRectangle(cornerRadius: RecallRadius.hero, style: .continuous)
                .fill(
                    LinearGradient(colors: [palette.heroStart, palette.heroEnd],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                )
            Circle()
                .fill(palette.heroOrb.opacity(0.55))
                .frame(width: 190, height: 190)
                .blur(radius: 26)
                .offset(x: 55, y: -70)
                .clipShape(RoundedRectangle(cornerRadius: RecallRadius.hero, style: .continuous))
            content()
                .padding(18)
        }
        .clipShape(RoundedRectangle(cornerRadius: RecallRadius.hero, style: .continuous))
        .softShadow(Color.black.opacity(palette.isDark ? 0.35 : 0.12), radius: 24, y: 12)
    }
}

// MARK: - Score ring

struct ScoreRing: View {
    @Environment(\.palette) private var palette
    var percentage: Int
    var size: CGFloat = 78
    var stroke: CGFloat = 7
    var onDark: Bool = false
    var useLime: Bool = true

    var body: some View {
        ZStack {
            Circle()
                .stroke(onDark ? Color.white.opacity(0.22) : palette.surfaceSubtle, lineWidth: stroke)
            Circle()
                .trim(from: 0, to: max(0.02, min(1, CGFloat(percentage) / 100)))
                .stroke(
                    useLime ? palette.lime : palette.violet,
                    style: StrokeStyle(lineWidth: stroke, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .animation(.easeOut(duration: 0.7), value: percentage)
            Text("\(percentage)%")
                .font(RecallFont.grotesk(size * 0.24, .bold))
                .foregroundColor(onDark ? .white : palette.ink)
        }
        .frame(width: size, height: size)
    }
}

// MARK: - Category icon

struct CategoryIcon: View {
    @Environment(\.palette) private var palette
    var title: String
    var size: CGFloat = 48

    private var symbol: String {
        let t = title.lowercased()
        if t.contains("chem") { return "flask.fill" }
        if t.contains("phys") { return "atom" }
        if t.contains("math") || t.contains("algebra") { return "function" }
        if t.contains("german") || t.contains("deutsch") || t.contains("english") { return "globe" }
        if t.contains("social") || t.contains("دراسات") || t.contains("تاريخ") { return "character.book.closed.fill" }
        if t.contains("arabic") || t.contains("عربي") { return "textformat.abc" }
        if t.contains("bio") { return "leaf.fill" }
        if t.contains("computer") || t.contains("حاسب") { return "chevron.left.forwardslash.chevron.right" }
        return "book.closed.fill"
    }

    private var colors: (Color, Color) {
        let t = title.lowercased()
        if t.contains("chem") || t.contains("bio") { return (palette.limeContainer, palette.onLimeContainer) }
        if t.contains("math") || t.contains("arabic") { return (palette.violetSoft, palette.onVioletSoft) }
        if t.contains("german") || t.contains("english") || t.contains("computer") { return (palette.skyContainer, palette.onSkyContainer) }
        if t.contains("social") || t.contains("دراسات") { return (palette.coralContainer, palette.onCoralContainer) }
        return (palette.violetSoft, palette.onVioletSoft)
    }

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
            .fill(colors.0)
            .frame(width: size, height: size)
            .overlay(
                Image(systemName: symbol)
                    .font(.system(size: size * 0.42, weight: .semibold))
                    .foregroundColor(colors.1)
            )
    }
}

// MARK: - Buttons

struct PrimaryButton: View {
    @Environment(\.palette) private var palette
    @Environment(\.hapticsEnabled) private var haptics
    var title: String
    var icon: String? = "arrow.right"
    var action: () -> Void

    var body: some View {
        Button {
            Haptics.medium(enabled: haptics)
            action()
        } label: {
            HStack(spacing: 8) {
                Text(title).font(RecallFont.inter(16, .semibold))
                if let icon { Image(systemName: icon).font(.system(size: 15, weight: .semibold)) }
            }
            .foregroundColor(.white)
            .frame(maxWidth: .infinity)
            .frame(height: 56)
            .background(
                Capsule().fill(
                    LinearGradient(colors: [palette.violet, palette.violetBright],
                                   startPoint: .leading, endPoint: .trailing)
                )
            )
            .softShadow(palette.violet.opacity(0.35), radius: 18, y: 10)
        }
        .buttonStyle(PressableStyle())
    }
}

struct SecondaryButton: View {
    @Environment(\.palette) private var palette
    @Environment(\.hapticsEnabled) private var haptics
    var title: String
    var icon: String? = nil
    var action: () -> Void

    var body: some View {
        Button {
            Haptics.tap(enabled: haptics)
            action()
        } label: {
            HStack(spacing: 8) {
                if let icon { Image(systemName: icon).font(.system(size: 15, weight: .semibold)) }
                Text(title).font(RecallFont.inter(15, .semibold))
            }
            .foregroundColor(palette.ink)
            .frame(maxWidth: .infinity)
            .frame(height: 54)
            .background(Capsule().fill(palette.surface))
            .overlay(Capsule().stroke(palette.outline, lineWidth: 1.2))
        }
        .buttonStyle(PressableStyle())
    }
}

struct Chip: View {
    @Environment(\.palette) private var palette
    var text: String
    var icon: String? = nil
    var background: Color? = nil
    var foreground: Color? = nil

    var body: some View {
        HStack(spacing: 5) {
            if let icon {
                Image(systemName: icon).font(.system(size: 11, weight: .semibold))
            }
            Text(text).font(RecallFont.inter(12.5, .medium))
        }
        .foregroundColor(foreground ?? palette.onVioletSoft)
        .padding(.horizontal, 11)
        .padding(.vertical, 7)
        .background(Capsule().fill(background ?? palette.violetSoft))
    }
}

struct BackButton: View {
    @Environment(\.palette) private var palette
    @Environment(\.hapticsEnabled) private var haptics
    var action: () -> Void

    var body: some View {
        Button {
            Haptics.tap(enabled: haptics)
            action()
        } label: {
            Image(systemName: "arrow.left")
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(palette.ink)
                .frame(width: 44, height: 44)
                .background(Circle().fill(palette.surfaceSubtle))
        }
        .buttonStyle(PressableStyle())
    }
}

struct StepProgress: View {
    @Environment(\.palette) private var palette
    var step: Int
    var total: Int = 3

    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<total, id: \.self) { i in
                Capsule()
                    .fill(i < step ? palette.violet : palette.surfaceHigh)
                    .frame(width: 34, height: 5)
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: step)
    }
}

struct SectionHeader: View {
    @Environment(\.palette) private var palette
    var title: String
    var trailing: String? = nil
    var trailingAction: (() -> Void)? = nil

    var body: some View {
        HStack {
            Text(title)
                .font(RecallFont.grotesk(17, .semibold))
                .foregroundColor(palette.ink)
            Spacer()
            if let trailing {
                Button {
                    Haptics.tap()
                    trailingAction?()
                } label: {
                    Text(trailing)
                        .font(RecallFont.inter(13, .semibold))
                        .foregroundColor(palette.onVioletSoft)
                }
            }
        }
    }
}

struct StatTile: View {
    @Environment(\.palette) private var palette
    var value: String
    var label: String
    var tint: Color
    var bodyText: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value)
                .font(RecallFont.grotesk(26, .bold))
                .foregroundColor(bodyText)
            Text(label)
                .font(RecallFont.inter(12.5, .medium))
                .foregroundColor(bodyText.opacity(0.85))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(tint))
    }
}

struct RecallTextField: View {
    @Environment(\.palette) private var palette
    var placeholder: String
    @Binding var text: String
    var icon: String? = nil

    var body: some View {
        HStack(spacing: 10) {
            if let icon {
                Image(systemName: icon)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(palette.onVioletSoft)
            }
            TextField(placeholder, text: $text)
                .font(RecallFont.inter(14))
                .foregroundColor(palette.ink)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
        }
        .padding(.horizontal, 16)
        .frame(height: 54)
        .background(RoundedRectangle(cornerRadius: RecallRadius.field, style: .continuous).fill(palette.surface))
        .overlay(RoundedRectangle(cornerRadius: RecallRadius.field, style: .continuous).stroke(palette.outline, lineWidth: 1))
    }
}

// MARK: - Floating pill tab bar

enum RecallTab: Int, CaseIterable {
    case library, importTab, progress, settings

    var symbol: String {
        switch self {
        case .library: return "books.vertical.fill"
        case .importTab: return "arrow.down.to.line"
        case .progress: return "chart.line.uptrend.xyaxis"
        case .settings: return "gearshape.fill"
        }
    }

    func title(_ s: RecallStrings) -> String {
        switch self {
        case .library: return s.t("library")
        case .importTab: return s.t("importTab")
        case .progress: return s.t("progressTab")
        case .settings: return s.t("settingsTab")
        }
    }
}

struct PillTabBar: View {
    @Environment(\.palette) private var palette
    @Environment(\.strings) private var strings
    @Environment(\.hapticsEnabled) private var haptics
    @Binding var selection: RecallTab
    @Namespace private var ns

    var body: some View {
        HStack(spacing: 4) {
            ForEach(RecallTab.allCases, id: \.self) { tab in
                let selected = tab == selection
                Button {
                    Haptics.select(enabled: haptics)
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { selection = tab }
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: tab.symbol)
                            .font(.system(size: 17, weight: .semibold))
                        Text(tab.title(strings))
                            .font(RecallFont.inter(10.5, .medium))
                    }
                    .foregroundColor(selected ? palette.onVioletSoft : palette.muted)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .background(
                        ZStack {
                            if selected {
                                RoundedRectangle(cornerRadius: 18, style: .continuous)
                                    .fill(palette.violetSoft)
                                    .matchedGeometryEffect(id: "tab", in: ns)
                            }
                        }
                    )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(6)
        .background(
            Capsule()
                .fill(palette.surface)
                .overlay(Capsule().stroke(palette.outline, lineWidth: 1))
        )
        .softShadow(Color.black.opacity(palette.isDark ? 0.45 : 0.10), radius: 22, y: 10)
        .padding(.horizontal, 20)
    }
}

// MARK: - Background orbs for onboarding

struct OrbBackdrop: View {
    @Environment(\.palette) private var palette

    var body: some View {
        ZStack {
            Circle()
                .fill(
                    RadialGradient(colors: [palette.violetBright.opacity(0.95), palette.violet.opacity(0.0)],
                                   center: .center, startRadius: 10, endRadius: 200)
                )
                .frame(width: 420, height: 420)
                .offset(x: 120, y: -270)
            Circle()
                .fill(palette.lime.opacity(0.45))
                .frame(width: 300, height: 300)
                .blur(radius: 46)
                .offset(x: 150, y: -110)
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Toast

struct ToastView: View {
    @Environment(\.palette) private var palette
    var text: String

    var body: some View {
        Text(text)
            .font(RecallFont.inter(13, .medium))
            .foregroundColor(palette.isDark ? .black : .white)
            .padding(.horizontal, 16)
            .padding(.vertical, 11)
            .background(Capsule().fill(palette.isDark ? Color.white : Color.black.opacity(0.88)))
    }
}
