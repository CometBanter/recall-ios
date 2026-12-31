import SwiftUI

struct SettingsScreen: View {
    @EnvironmentObject var app: AppState
    @Environment(\.palette) private var palette
    @Environment(\.strings) private var s
    @Environment(\.hapticsEnabled) private var haptics

    @State private var hostingExam: ExamRecord? = nil

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                Text(s.t("settings"))
                    .font(RecallFont.grotesk(31, .bold))
                    .foregroundColor(palette.ink)
                    .padding(.top, 12)

                group(s.t("appearance")) {
                    HStack(spacing: 8) {
                        ForEach(ThemeMode.allCases, id: \.self) { mode in
                            pill(title: s.t(mode.rawValue), selected: app.settings.themeMode == mode) {
                                app.settings.themeMode = mode
                                Haptics.select(enabled: haptics)
                            }
                        }
                    }
                    .padding(.bottom, 4)

                    toggleRow(icon: "circle.lefthalf.filled", title: s.t("trueBlack"), isOn: Binding(
                        get: { app.settings.trueBlack },
                        set: { app.settings.trueBlack = $0; Haptics.tap(enabled: haptics) }
                    ))
                }

                group(s.t("language")) {
                    HStack(spacing: 8) {
                        ForEach(AppLanguage.allCases, id: \.self) { lang in
                            pill(title: lang.label, selected: app.settings.language == lang) {
                                withAnimation { app.settings.language = lang }
                                Haptics.select(enabled: haptics)
                            }
                        }
                    }
                }

                group(s.t("haptics")) {
                    toggleRow(icon: "waveform", title: s.t("haptics"), isOn: Binding(
                        get: { app.settings.haptics },
                        set: { app.settings.haptics = $0; Haptics.tap(enabled: $0) }
                    ))
                }

                group(s.t("hosting")) {
                    if app.exams.isEmpty {
                        Text(s.t("noExamsToHost"))
                            .font(RecallFont.inter(13))
                            .foregroundColor(palette.muted)
                    } else {
                        ForEach(app.exams.prefix(4)) { record in
                            Button {
                                Haptics.tap(enabled: haptics)
                                hostingExam = record
                            } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: "wifi")
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundColor(palette.onSkyContainer)
                                    Text(record.title)
                                        .font(RecallFont.inter(14, .medium))
                                        .foregroundColor(palette.ink)
                                        .lineLimit(1)
                                    Spacer()
                                    Image(systemName: s.isRTL ? "chevron.left" : "chevron.right")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundColor(palette.muted)
                                }
                                .padding(.vertical, 8)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                group(s.t("about")) {
                    HStack {
                        Text(s.t("version"))
                            .font(RecallFont.inter(13.5))
                            .foregroundColor(palette.ink)
                        Spacer()
                        Text("1.0 (1)")
                            .font(RecallFont.mono(12))
                            .foregroundColor(palette.muted)
                    }
                    HStack {
                        Text(s.t("tagline"))
                            .font(RecallFont.inter(13))
                            .foregroundColor(palette.muted)
                        Spacer()
                    }
                }

                Spacer(minLength: 120)
            }
            .padding(.horizontal, 20)
        }
        .sheet(item: $hostingExam) { record in
            HostScreen(record: record, onClose: { hostingExam = nil })
        }
    }

    private func group<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title.uppercased())
                .font(RecallFont.mono(10.5, .medium))
                .foregroundColor(palette.muted)
            VStack(alignment: .leading, spacing: 8) {
                content()
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardSurface(palette)
        }
    }

    private func pill(title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(RecallFont.inter(13.5, .semibold))
                .foregroundColor(selected ? .white : palette.ink)
                .frame(maxWidth: .infinity)
                .frame(height: 40)
                .background(
                    Capsule().fill(selected ? palette.violet : palette.surfaceSubtle)
                )
        }
        .buttonStyle(PressableStyle())
    }

    private func toggleRow(icon: String, title: String, isOn: Binding<Bool>) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(palette.onVioletSoft)
            Text(title)
                .font(RecallFont.inter(14))
                .foregroundColor(palette.ink)
            Spacer()
            Toggle("", isOn: isOn)
                .labelsHidden()
                .tint(palette.violet)
        }
    }
}
