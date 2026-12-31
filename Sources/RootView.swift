import SwiftUI

struct PaletteProvider: ViewModifier {
    @EnvironmentObject var app: AppState
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        let dark: Bool = {
            switch app.settings.themeMode {
            case .system: return scheme == .dark
            case .light: return false
            case .dark: return true
            }
        }()
        let palette: RecallPalette = dark ? (app.settings.trueBlack ? .trueBlack : .dark) : .light
        ZStack {
            palette.bg.ignoresSafeArea()
            content
        }
            .environment(\.palette, palette)
            .environment(\.strings, app.strings)
            .environment(\.hapticsEnabled, app.settings.haptics)
            .environment(\.layoutDirection, app.strings.isRTL ? .rightToLeft : .leftToRight)
            .preferredColorScheme(app.settings.themeMode == .system ? nil : (dark ? .dark : .light))
    }
}

struct RootView: View {
    @StateObject private var app = AppState()
    @Environment(\.palette) private var palette
    @State private var tab: RecallTab = .library
    @State private var showOnboarding = false
    @State private var route: Route = .tabs
    @State private var hostedExam: ExamRecord? = nil

    enum Route: Equatable {
        case tabs
        case importHub
        case wizard
        case exam(String)
        case quiz
        case results
        case review(String)
    }

    var body: some View {
        ZStack {
            switch route {
            case .tabs:
                tabsView
            case .importHub:
                ImportHubScreen(
                    onClose: { go(.tabs) },
                    onPasteLink: { go(.wizard) },
                    onOpenExam: { id in go(.exam(id)) }
                )
                .transition(.move(edge: .trailing).combined(with: .opacity))
            case .wizard:
                ImportWizardScreen(
                    onClose: { go(.tabs) },
                    onFinished: { record in
                        app.persistExams()
                        go(.exam(record.id))
                    }
                )
                .transition(.move(edge: .trailing).combined(with: .opacity))
            case .exam(let id):
                if let record = app.exam(id) {
                    ExamDetailScreen(
                        record: record,
                        onBack: { go(.tabs) },
                        onStart: { missed in
                            app.startQuiz(exam: record, missedOnly: missed)
                            go(.quiz)
                        },
                        onReview: { go(.review(id)) },
                        onHost: { hostedExam = record },
                        onDelete: {
                            app.delete(record)
                            go(.tabs)
                        },
                        onUpdate: { app.update($0) }
                    )
                    .transition(.move(edge: .trailing).combined(with: .opacity))
                } else {
                    Color.clear.onAppear { go(.tabs) }
                }
            case .quiz:
                QuizRunnerScreen(
                    onExit: { go(.tabs) },
                    onFinished: { go(.results) }
                )
                .transition(.opacity)
            case .results:
                ResultsScreen(
                    onReview: { go(.review(app.session.examId)) },
                    onRetry: {
                        if let record = app.exam(app.session.examId) {
                            app.startQuiz(exam: record)
                            go(.quiz)
                        }
                    },
                    onDone: { go(.tabs) }
                )
                .transition(.opacity)
            case .review(let id):
                if let record = app.exam(id) {
                    ReviewAnswersScreen(record: record, onBack: { go(.exam(id)) })
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                } else {
                    Color.clear.onAppear { go(.tabs) }
                }
            }
        }
        .modifier(PaletteProvider())
        .environmentObject(app)
        .sheet(item: $hostedExam) { record in
            HostScreen(record: record, onClose: { hostedExam = nil })
        }
        .fullScreenCover(isPresented: $showOnboarding) {
            OnboardingScreen {
                app.settings.onboardingDone = true
                showOnboarding = false
                tab = .importTab
            }
        }
        .onAppear {
            RecallFont.registerAll()
            applyLaunchRoute()
            if !app.settings.onboardingDone && app.exams.isEmpty && !isScreenshotRun {
                showOnboarding = true
            }
        }
    }

    private var isScreenshotRun: Bool {
        ProcessInfo.processInfo.arguments.contains("-screen")
    }

    private func go(_ r: Route) {
        withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) { route = r }
    }

    private var tabsView: some View {
        ZStack(alignment: .bottom) {
            switch tab {
            case .library:
                LibraryScreen(
                    onOpenExam: { go(.exam($0.id)) },
                    onResume: { record in
                        app.startQuiz(exam: record, missedOnly: false)
                        go(.quiz)
                    },
                    onMissed: { record in
                        app.startQuiz(exam: record, missedOnly: true)
                        go(.quiz)
                    },
                    onImport: { go(.importHub) }
                )
            case .importTab:
                ImportHubScreen(
                    onClose: { tab = .library },
                    onPasteLink: { go(.wizard) },
                    onOpenExam: { id in go(.exam(id)) }
                )
            case .progress:
                ProgressScreen()
            case .settings:
                SettingsScreen()
            }

            PillTabBar(selection: $tab)
                .padding(.bottom, 6)
        }
    }

    private func applyLaunchRoute() {
        let args = ProcessInfo.processInfo.arguments
        guard let idx = args.firstIndex(of: "-screen"), idx + 1 < args.count else { return }
        let screen = args[idx + 1]
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            switch screen {
            case "onboarding": showOnboarding = true
            case "library": tab = .library
            case "import": tab = .importTab
            case "wizard": tab = .library; route = .wizard
            case "progress": tab = .progress
            case "settings": tab = .settings
            case "exam":
                if let first = app.exams.first { route = .exam(first.id) }
            case "quiz":
                if let first = app.exams.first {
                    app.startQuiz(exam: first, missedOnly: false)
                    route = .quiz
                }
            case "results":
                if let first = app.exams.first {
                    app.startQuiz(exam: first, missedOnly: false)
                    for i in app.session.items.indices {
                        app.session.items[i].checked = true
                        app.session.items[i].selections = [app.session.items[i].question.answers.first ?? ""]
                        app.session.items[i].isCorrect = i % 3 != 0
                    }
                    app.session.finishedAt = Date().timeIntervalSince1970 + 154
                    route = .results
                }
            case "host":
                if let first = app.exams.first { hostedExam = first }
            case "review":
                if let first = app.exams.first { route = .review(first.id) }
            default: break
            }
        }
    }
}
