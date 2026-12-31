import SwiftUI

struct HostScreen: View {
    @EnvironmentObject var app: AppState
    @Environment(\.palette) private var palette
    @Environment(\.strings) private var s
    @Environment(\.hapticsEnabled) private var haptics

    var record: ExamRecord
    var onClose: () -> Void

    @StateObject private var server = LocalHTTPServer()
    @State private var copied = false

    private var address: String {
        let ip = LocalNetwork.wifiAddress() ?? "127.0.0.1"
        return "http://\(ip):\(server.port)"
    }

    private var examAddress: String { "\(address)/exam/\(record.id)" }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text(s.t("hostTitle"))
                        .font(RecallFont.grotesk(24, .bold))
                        .foregroundColor(palette.ink)
                    Spacer()
                    Button {
                        Haptics.tap(enabled: haptics)
                        stopAndClose()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(palette.ink)
                            .frame(width: 34, height: 34)
                            .background(Circle().fill(palette.surfaceSubtle))
                    }
                }

                Text(s.t("hostBody"))
                    .font(RecallFont.inter(13.5))
                    .foregroundColor(palette.muted)

                if server.isRunning {
                    VStack(spacing: 14) {
                        if let qr = LocalNetwork.qrCode(examAddress) {
                            Image(uiImage: qr)
                                .interpolation(.none)
                                .resizable()
                                .frame(width: 168, height: 168)
                                .padding(12)
                                .background(RoundedRectangle(cornerRadius: 20).fill(.white))
                        }
                        Text(examAddress)
                            .font(RecallFont.mono(12.5, .medium))
                            .foregroundColor(palette.ink)
                            .textSelection(.enabled)
                            .multilineTextAlignment(.center)
                        HStack(spacing: 8) {
                            Chip(text: s.t("hostRunning"), icon: "wifi", background: palette.limeContainer, foreground: palette.onLimeContainer)
                            Chip(text: record.title, background: palette.violetSoft, foreground: palette.onVioletSoft)
                        }
                        HStack(spacing: 10) {
                            Button {
                                UIPasteboard.general.string = examAddress
                                copied = true
                                Haptics.success(enabled: haptics)
                            } label: {
                                Text(copied ? s.t("copied") : s.t("copyAddress"))
                                    .font(RecallFont.inter(13.5, .semibold))
                                    .foregroundColor(palette.ink)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 46)
                                    .background(Capsule().fill(palette.surfaceSubtle))
                            }
                            .buttonStyle(PressableStyle())

                            if let url = URL(string: address) {
                                Link(destination: url) {
                                    Text(s.t("openInBrowser"))
                                        .font(RecallFont.inter(13.5, .semibold))
                                        .foregroundColor(.white)
                                        .frame(maxWidth: .infinity)
                                        .frame(height: 46)
                                        .background(Capsule().fill(palette.violet))
                                }
                            }
                        }
                        HStack(spacing: 6) {
                            Image(systemName: "sun.max.fill").font(.system(size: 11))
                            Text(s.t("keepAwake")).font(RecallFont.inter(11.5))
                        }
                        .foregroundColor(palette.muted)
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity)
                    .cardSurface(palette)

                    SecondaryButton(title: s.t("stopHosting"), icon: "stop.fill") {
                        server.stop()
                        UIApplication.shared.isIdleTimerDisabled = false
                    }
                } else {
                    PrimaryButton(title: s.t("startHosting"), icon: "wifi") {
                        server.examProvider = { app.exams }
                        server.start()
                        UIApplication.shared.isIdleTimerDisabled = true
                    }
                    if let error = server.lastError {
                        Text(error)
                            .font(RecallFont.inter(12))
                            .foregroundColor(palette.onCoralContainer)
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text(s.t("allExams").uppercased())
                        .font(RecallFont.mono(10.5, .medium))
                        .foregroundColor(palette.muted)
                    ForEach(app.exams) { exam in
                        HStack(spacing: 10) {
                            CategoryIcon(title: exam.title, size: 32)
                            Text(exam.title)
                                .font(RecallFont.inter(13.5))
                                .foregroundColor(palette.ink)
                                .lineLimit(1)
                            Spacer()
                            if server.isRunning {
                                Text("/exam/…")
                                    .font(RecallFont.mono(10))
                                    .foregroundColor(palette.muted)
                            }
                        }
                    }
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .cardSurface(palette)

                Spacer(minLength: 20)
            }
            .padding(20)
        }
        .background(palette.bg.ignoresSafeArea())
        .onDisappear {
            server.stop()
            UIApplication.shared.isIdleTimerDisabled = false
        }
    }

    private func stopAndClose() {
        server.stop()
        UIApplication.shared.isIdleTimerDisabled = false
        onClose()
    }
}
