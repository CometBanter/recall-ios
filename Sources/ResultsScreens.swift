import SwiftUI

struct ResultsScreen: View {
    @EnvironmentObject var app: AppState
    @Environment(\.palette) private var palette
    @Environment(\.strings) private var s
    @Environment(\.hapticsEnabled) private var haptics

    var onReview: () -> Void
    var onRetry: () -> Void
    var onDone: () -> Void

    @State private var ringValue: Int = 0

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 16) {
                Text(s.t("results"))
                    .font(RecallFont.grotesk(30, .bold))
                    .foregroundColor(palette.ink)
                    .padding(.top, 24)

                RecallHeroCard {
                    VStack(spacing: 14) {
                        Text(s.t("youScored"))
                            .font(RecallFont.mono(10.5, .semibold))
                            .foregroundColor(.white.opacity(0.85))
                        ScoreRing(percentage: ringValue, size: 148, stroke: 13, onDark: true, useLime: true)
                        Text(app.session.title)
                            .font(RecallFont.grotesk(20, .bold))
                            .foregroundColor(.white)
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                        HStack(spacing: 8) {
                            Chip(text: "\(app.session.correctCount) \(s.t("correct"))", icon: "checkmark",
                                 background: .white.opacity(0.22), foreground: .white)
                            Chip(text: "\(app.session.wrongCount) \(s.t("missed"))", icon: "xmark",
                                 background: .white.opacity(0.22), foreground: .white)
                            Chip(text: RecallDate.clock(app.session.elapsedSeconds), icon: "clock",
                                 background: .white.opacity(0.22), foreground: .white)
                        }
                    }
                    .frame(maxWidth: .infinity)
                }

                if !app.session.missedItems.isEmpty {
                    SectionHeader(title: "\(s.t("missed")) · \(app.session.missedItems.count)")
                    VStack(spacing: 0) {
                        ForEach(app.session.missedItems.prefix(4)) { item in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(item.question.question)
                                    .font(RecallFont.inter(13.5, .medium))
                                    .foregroundColor(palette.ink)
                                    .lineLimit(2)
                                Text("\(s.t("correctAnswer")): \(QuizEngine.answerText(for: item.question))")
                                    .font(RecallFont.inter(12))
                                    .foregroundColor(palette.onLimeContainer)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 10)
                            Divider().overlay(palette.outline)
                        }
                    }
                    .padding(.horizontal, 14)
                    .cardSurface(palette)
                }

                PrimaryButton(title: s.t("reviewMissed"), icon: "arrow.counterclockwise") { onReview() }
                SecondaryButton(title: s.t("retryAll"), icon: "repeat") { onRetry() }
                Button {
                    Haptics.tap(enabled: haptics)
                    onDone()
                } label: {
                    Text(s.t("backToLibrary"))
                        .font(RecallFont.inter(14, .semibold))
                        .foregroundColor(palette.muted)
                }
                .padding(.top, 4)
                .padding(.bottom, 40)
            }
            .padding(.horizontal, 20)
        }
        .onAppear {
            ringValue = 0
            withAnimation(.easeOut(duration: 0.9)) { ringValue = app.session.scorePct }
        }
    }
}

// MARK: - Review answers

struct ReviewAnswersScreen: View {
    @EnvironmentObject var app: AppState
    @Environment(\.palette) private var palette
    @Environment(\.strings) private var s
    @Environment(\.hapticsEnabled) private var haptics

    var record: ExamRecord
    var onBack: () -> Void

    @State private var editing: RecallQuestion? = nil

    private var current: ExamRecord { app.exam(record.id) ?? record }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                BackButton { onBack() }
                Spacer()
                Text(s.t("reviewAnswers"))
                    .font(RecallFont.grotesk(17, .semibold))
                    .foregroundColor(palette.ink)
                Spacer()
                Color.clear.frame(width: 44, height: 44)
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 10) {
                        StatTile(value: "\(current.totalQuestions)", label: s.t("questions"),
                                 tint: palette.surfaceSubtle, bodyText: palette.ink)
                        StatTile(value: "\(current.answersFound)", label: s.t("answersSaved"),
                                 tint: palette.limeContainer, bodyText: palette.onLimeContainer)
                    }
                    .padding(.bottom, 4)

                    ForEach(current.form.questions) { q in
                        Button {
                            Haptics.tap(enabled: haptics)
                            editing = q
                        } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack(spacing: 6) {
                                    Text(String(format: "%02d", q.index + 1))
                                        .font(RecallFont.mono(10.5))
                                        .foregroundColor(palette.muted)
                                    Text(q.questionType.label)
                                        .font(RecallFont.mono(10))
                                        .foregroundColor(palette.muted)
                                    Spacer()
                                    Image(systemName: q.isGradable ? "checkmark.circle.fill" : "circle.dashed")
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundColor(q.isGradable ? palette.onLimeContainer : palette.muted)
                                }
                                Text(q.question)
                                    .font(RecallFont.inter(14, .medium))
                                    .foregroundColor(palette.ink)
                                    .multilineTextAlignment(.leading)
                                    .fixedSize(horizontal: false, vertical: true)
                                Text(q.isGradable ? q.answers.joined(separator: " · ") : s.t("tapToAddAnswer"))
                                    .font(RecallFont.inter(12.5))
                                    .foregroundColor(q.isGradable ? palette.onLimeContainer : palette.muted)
                                    .multilineTextAlignment(.leading)
                            }
                            .padding(13)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .cardSurface(palette, radius: 18)
                        }
                        .buttonStyle(PressableStyle(scale: 0.99))
                    }
                    Spacer(minLength: 40)
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)
            }
        }
        .background(palette.bg.ignoresSafeArea())
        .sheet(item: $editing) { question in
            ManualAnswerSheet(question: question) { answers in
                app.setAnswers(examId: current.id, questionId: question.id, answers: answers)
                editing = nil
            } onCancel: { editing = nil }
        }
    }
}

// MARK: - Progress

struct ProgressScreen: View {
    @EnvironmentObject var app: AppState
    @Environment(\.palette) private var palette
    @Environment(\.strings) private var s

    private var averageScore: Int {
        let scores = app.exams.compactMap { $0.bestScorePct }
        guard !scores.isEmpty else { return 0 }
        return scores.reduce(0, +) / scores.count
    }
    private var answered: Int { app.exams.reduce(0) { $0 + $1.answersFound } }
    private var attempts: Int { app.exams.reduce(0) { $0 + $1.attemptCount } }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                Text(s.t("progressTitle"))
                    .font(RecallFont.grotesk(31, .bold))
                    .foregroundColor(palette.ink)
                    .padding(.top, 12)

                RecallHeroCard {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(s.t("averageScore"))
                            .font(RecallFont.mono(10.5, .semibold))
                            .foregroundColor(.white.opacity(0.85))
                        HStack(alignment: .center) {
                            Text("\(averageScore)%")
                                .font(RecallFont.grotesk(44, .bold))
                                .foregroundColor(.white)
                            Spacer()
                            ScoreRing(percentage: averageScore, size: 72, stroke: 7, onDark: true, useLime: true)
                        }
                        Text(s.t("keepGoing"))
                            .font(RecallFont.inter(12.5))
                            .foregroundColor(.white.opacity(0.9))
                    }
                }

                HStack(spacing: 10) {
                    StatTile(value: "\(app.exams.count)", label: s.t("examsLabel"),
                             tint: palette.violetSoft, bodyText: palette.onVioletSoft)
                    StatTile(value: "\(answered)", label: s.t("questionsAnswered"),
                             tint: palette.limeContainer, bodyText: palette.onLimeContainer)
                }
                HStack(spacing: 10) {
                    StatTile(value: "\(attempts)", label: s.t("attemptsLabel"),
                             tint: palette.surfaceSubtle, bodyText: palette.ink)
                    StatTile(value: "\(app.exams.reduce(0) { $0 + $1.missedIndices.count })", label: s.t("toReview"),
                             tint: palette.coralContainer, bodyText: palette.onCoralContainer)
                }

                SectionHeader(title: s.t("allExams"))
                VStack(spacing: 0) {
                    ForEach(app.exams) { record in
                        HStack(spacing: 12) {
                            CategoryIcon(title: record.title, size: 38)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(record.title)
                                    .font(RecallFont.inter(14, .semibold))
                                    .foregroundColor(palette.ink)
                                    .lineLimit(1)
                                Text("\(record.attemptCount) \(s.t("attempts")) · \(record.answersFound)/\(record.totalQuestions)")
                                    .font(RecallFont.inter(11.5))
                                    .foregroundColor(palette.muted)
                            }
                            Spacer()
                            Text("\(record.bestScorePct ?? 0)%")
                                .font(RecallFont.inter(13, .bold))
                                .foregroundColor((record.bestScorePct ?? 0) >= 70 ? palette.onLimeContainer : palette.onCoralContainer)
                        }
                        .padding(.vertical, 10)
                        Divider().overlay(palette.outline)
                    }
                }
                .padding(.horizontal, 14)
                .cardSurface(palette)
                Spacer(minLength: 120)
            }
            .padding(.horizontal, 20)
        }
    }
}
