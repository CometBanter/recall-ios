import SwiftUI
import UniformTypeIdentifiers

// MARK: - Onboarding

struct OnboardingScreen: View {
    @Environment(\.palette) private var palette
    @Environment(\.strings) private var s
    @Environment(\.hapticsEnabled) private var haptics
    var onContinue: () -> Void

    @State private var appear = false

    var body: some View {
        ZStack(alignment: .top) {
            palette.bg.ignoresSafeArea()
            OrbBackdrop().ignoresSafeArea()

            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 10) {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(palette.isDark ? palette.surfaceHigh : Color(hex: 0x151412))
                        .frame(width: 52, height: 52)
                        .overlay(
                            Image(systemName: "bolt.fill")
                                .font(.system(size: 24, weight: .bold))
                                .foregroundColor(palette.lime)
                        )
                    VStack(alignment: .leading, spacing: 0) {
                        Text(s.t("appName"))
                            .font(RecallFont.grotesk(20, .bold))
                            .foregroundColor(palette.ink)
                        Text(s.t("tagline"))
                            .font(RecallFont.mono(11))
                            .foregroundColor(palette.muted)
                    }
                    Spacer()
                }
                .padding(.top, 18)

                Spacer(minLength: 20)

                VStack(alignment: .leading, spacing: 2) {
                    Text(s.t("onboardTitle1"))
                        .font(RecallFont.grotesk(38, .bold))
                        .foregroundColor(palette.ink)
                    Text(s.t("onboardTitle2"))
                        .font(RecallFont.grotesk(38, .bold))
                        .foregroundColor(palette.ink)
                    Text(s.t("onboardTitle3"))
                        .font(RecallFont.grotesk(38, .bold))
                        .foregroundColor(palette.violet)
                }
                .opacity(appear ? 1 : 0)
                .offset(y: appear ? 0 : 18)

                Text(s.t("onboardBody"))
                    .font(RecallFont.inter(14.5))
                    .foregroundColor(palette.muted)
                    .lineSpacing(3)
                    .padding(.top, 14)
                    .opacity(appear ? 1 : 0)

                HStack(spacing: 8) {
                    Chip(text: s.t("chipOffline"), icon: "wifi.slash")
                    Chip(text: s.t("chipHaptics"), icon: "waveform")
                }
                .padding(.top, 16)
                Chip(text: s.t("chipRetries"), icon: "arrow.triangle.2.circlepath")
                    .padding(.top, 4)

                Spacer(minLength: 16)

                PrimaryButton(title: s.t("importForm")) {
                    onContinue()
                }
                .padding(.bottom, 10)

                SecondaryButton(title: s.t("haveJSON"), icon: "curlybraces") {
                    onContinue()
                }

                HStack(spacing: 6) {
                    Image(systemName: "lock.fill").font(.system(size: 10))
                    Text(s.t("onboardNote"))
                        .font(RecallFont.inter(11.5))
                        .lineSpacing(2)
                }
                .foregroundColor(palette.muted)
                .padding(.top, 12)
                .padding(.bottom, 8)
            }
            .padding(.horizontal, 24)
        }
        .onAppear {
            withAnimation(.spring(response: 0.7, dampingFraction: 0.85).delay(0.1)) { appear = true }
        }
    }
}

// MARK: - Import hub

struct ImportHubScreen: View {
    @EnvironmentObject var app: AppState
    @Environment(\.palette) private var palette
    @Environment(\.strings) private var s
    @Environment(\.hapticsEnabled) private var haptics

    var onClose: () -> Void
    var onPasteLink: () -> Void
    var onOpenExam: (String) -> Void

    @State private var showJSONSheet = false
    @State private var jsonText = ""
    @State private var showFilePicker = false
    @State private var errorMessage: String?

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(s.t("importTitle"))
                            .font(RecallFont.grotesk(31, .bold))
                            .foregroundColor(palette.ink)
                        Text(s.t("importSubtitle"))
                            .font(RecallFont.inter(13))
                            .foregroundColor(palette.muted)
                    }
                    Spacer()
                }
                .padding(.top, 8)

                optionCard(icon: "link", title: s.t("pasteFormLink"), body: s.t("pasteFormLinkBody"),
                           tint: palette.violetSoft, onTint: palette.onVioletSoft) {
                    onPasteLink()
                }

                optionCard(icon: "curlybraces", title: s.t("fromJSON"), body: s.t("fromJSONBody"),
                           tint: palette.limeContainer, onTint: palette.onLimeContainer) {
                    showJSONSheet = true
                }

                if !app.exams.isEmpty {
                    SectionHeader(title: s.t("recentImports"))
                        .padding(.top, 6)
                    ForEach(app.exams.prefix(4)) { record in
                        Button {
                            Haptics.tap(enabled: haptics)
                            onOpenExam(record.id)
                        } label: {
                            HStack(spacing: 12) {
                                CategoryIcon(title: record.title, size: 40)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(record.title)
                                        .font(RecallFont.inter(14.5, .semibold))
                                        .foregroundColor(palette.ink)
                                        .lineLimit(1)
                                    Text("\(record.totalQuestions) \(s.t("questions")) · \(RecallDate.relativeLabel(record.addedAt))")
                                        .font(RecallFont.inter(11.5))
                                        .foregroundColor(palette.muted)
                                }
                                Spacer()
                                Image(systemName: s.isRTL ? "chevron.left" : "chevron.right")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundColor(palette.muted)
                            }
                            .padding(12)
                            .cardSurface(palette, radius: 18)
                        }
                        .buttonStyle(PressableStyle(scale: 0.985))
                    }
                }
                Spacer(minLength: 120)
            }
            .padding(.horizontal, 20)
        }
        .sheet(isPresented: $showJSONSheet) {
            jsonSheet
        }
        .fileImporter(isPresented: $showFilePicker, allowedContentTypes: [.json, .plainText, .data]) { result in
            handleFile(result)
        }
        .alert(s.t("importFailed"), isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("OK", role: .cancel) { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private func optionCard(icon: String, title: String, body: String, tint: Color, onTint: Color, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.medium(enabled: haptics)
            action()
        } label: {
            HStack(spacing: 14) {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(tint)
                    .frame(width: 50, height: 50)
                    .overlay(Image(systemName: icon).font(.system(size: 20, weight: .semibold)).foregroundColor(onTint))
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(RecallFont.inter(15.5, .semibold))
                        .foregroundColor(palette.ink)
                    Text(body)
                        .font(RecallFont.inter(12.5))
                        .foregroundColor(palette.muted)
                        .multilineTextAlignment(.leading)
                }
                Spacer()
                Image(systemName: s.isRTL ? "chevron.left" : "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(palette.muted)
            }
            .padding(14)
            .cardSurface(palette)
        }
        .buttonStyle(PressableStyle(scale: 0.985))
    }

    private var jsonSheet: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 12) {
                TextEditor(text: $jsonText)
                    .font(RecallFont.mono(12))
                    .scrollContentBackground(.hidden)
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 16).fill(palette.surfaceSubtle))
                    .overlay(RoundedRectangle(cornerRadius: 16).stroke(palette.outline))
                    .frame(maxHeight: .infinity)

                Button {
                    showFilePicker = true
                } label: {
                    Label("Choose a JSON file", systemImage: "folder")
                        .font(RecallFont.inter(13, .semibold))
                }

                PrimaryButton(title: s.t("importJSON"), icon: "arrow.down.circle") {
                    importPasted()
                }
            }
            .padding(16)
            .background(palette.bg)
            .navigationTitle(s.t("pasteJSONHint"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(s.t("cancel")) { showJSONSheet = false }
                }
            }
        }
        .presentationDetents([.large])
    }

    private func importPasted() {
        guard let data = jsonText.data(using: .utf8) else { return }
        do {
            let form = try QuizEngine.parseForm(from: data)
            guard !form.questions.isEmpty else { throw QuizEngine.ImportError.noQuestions }
            _ = app.addExam(from: form)
            showJSONSheet = false
            jsonText = ""
            Haptics.success(enabled: haptics)
            onOpenExam(app.exams[0].id)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func handleFile(_ result: Result<URL, Error>) {
        switch result {
        case .success(let url):
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            do {
                let data = try Data(contentsOf: url)
                let form = try QuizEngine.parseForm(from: data)
                guard !form.questions.isEmpty else { throw QuizEngine.ImportError.noQuestions }
                _ = app.addExam(from: form)
                showJSONSheet = false
                Haptics.success(enabled: haptics)
                onOpenExam(app.exams[0].id)
            } catch {
                errorMessage = error.localizedDescription
            }
        case .failure(let error):
            errorMessage = error.localizedDescription
        }
    }
}
