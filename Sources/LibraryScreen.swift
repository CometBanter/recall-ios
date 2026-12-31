import SwiftUI

struct LibraryScreen: View {
    @EnvironmentObject var app: AppState
    @Environment(\.palette) private var palette
    @Environment(\.strings) private var s
    @Environment(\.hapticsEnabled) private var haptics

    var onOpenExam: (ExamRecord) -> Void
    var onResume: (ExamRecord) -> Void
    var onMissed: (ExamRecord) -> Void
    var onImport: () -> Void

    private var sorted: [ExamRecord] { app.sortedExams() }
    private var hero: ExamRecord? {
        app.exams.first(where: { $0.lastResumeIndex > 0 && $0.lastResumeIndex < $0.totalQuestions }) ?? app.exams.first
    }

    private var dateLabel: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: s.isRTL ? "ar" : "en")
        f.dateFormat = "EEEE · d MMM"
        return f.string(from: Date()).uppercased()
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                header
                if let hero {
                    heroCard(hero)
                } else {
                    emptyCard
                }
                if !app.exams.isEmpty {
                    SectionHeader(
                        title: "\(s.t("allExams")) · \(app.exams.count)",
                        trailing: s.t(app.settings.sortMode.rawValue),
                        trailingAction: cycleSort
                    )
                    .padding(.top, 4)
                    ForEach(sorted) { record in
                        examCard(record)
                    }
                }
                Spacer(minLength: 110)
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
        }
    }

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text(dateLabel)
                    .font(RecallFont.mono(11, .medium))
                    .foregroundColor(palette.muted)
                Text(s.t("yourExams"))
                    .font(RecallFont.grotesk(31, .bold))
                    .foregroundColor(palette.ink)
            }
            Spacer()
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(palette.ink)
                .frame(width: 44, height: 44)
                .overlay(
                    Text("R")
                        .font(RecallFont.grotesk(18, .bold))
                        .foregroundColor(palette.bg)
                )
        }
        .padding(.top, 6)
    }

    private func heroCard(_ record: ExamRecord) -> some View {
        let resuming = record.lastResumeIndex > 0 && record.lastResumeIndex < record.totalQuestions
        let resumeQ = min(record.lastResumeIndex + 1, max(record.totalQuestions, 1))
        let missed = record.missedIndices.count
        let pct: Int = resuming
            ? Int(Double(record.lastResumeIndex) / Double(max(record.totalQuestions, 1)) * 100)
            : (record.bestScorePct ?? Int(Double(record.answersFound) / Double(max(record.totalQuestions, 1)) * 100))

        return RecallHeroCard {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(resuming ? s.t("continueWhereLeftOff") : s.t("readyToPractice"))
                            .font(RecallFont.mono(10.5, .semibold))
                            .foregroundColor(.white.opacity(0.85))
                        Text(record.title)
                            .font(RecallFont.grotesk(24, .bold))
                            .foregroundColor(.white)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                        Text(resuming
                             ? "\(s.t("question")) \(resumeQ) \(s.t("of")) \(record.totalQuestions) · \(missed) \(s.t("missed").lowercased())"
                             : "\(record.answersFound)/\(record.totalQuestions) \(s.t("answersSaved")) · \(missed > 0 ? "\(missed) \(s.t("toReview"))" : "offline")")
                            .font(RecallFont.inter(12.5))
                            .foregroundColor(.white.opacity(0.88))
                    }
                    Spacer(minLength: 8)
                    ScoreRing(percentage: pct, size: 76, stroke: 7, onDark: true, useLime: true)
                }
                HStack(spacing: 10) {
                    Button {
                        Haptics.medium(enabled: haptics)
                        onResume(record)
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "play.fill").font(.system(size: 13, weight: .bold))
                            Text(resuming ? s.t("resume") : s.t("startQuiz"))
                                .font(RecallFont.inter(15, .semibold))
                        }
                        .foregroundColor(palette.violet)
                        .padding(.horizontal, 20)
                        .frame(height: 48)
                        .background(Capsule().fill(.white))
                    }
                    .buttonStyle(PressableStyle())

                    if missed > 0 {
                        Button {
                            Haptics.tap(enabled: haptics)
                            onMissed(record)
                        } label: {
                            Text(s.t("missedOnly"))
                                .font(RecallFont.inter(14, .semibold))
                                .foregroundColor(.white)
                                .padding(.horizontal, 18)
                                .frame(height: 48)
                                .background(Capsule().fill(.white.opacity(0.22)))
                        }
                        .buttonStyle(PressableStyle())
                    }
                }
            }
        }
    }

    private var emptyCard: some View {
        RecallHeroCard {
            VStack(alignment: .leading, spacing: 10) {
                Text(s.t("vault"))
                    .font(RecallFont.mono(10.5, .semibold))
                    .foregroundColor(.white.opacity(0.85))
                Text(s.t("noExamsTitle"))
                    .font(RecallFont.grotesk(24, .bold))
                    .foregroundColor(.white)
                Text(s.t("noExamsBody"))
                    .font(RecallFont.inter(13.5))
                    .foregroundColor(.white.opacity(0.88))
                Button {
                    Haptics.medium(enabled: haptics)
                    onImport()
                } label: {
                    Text(s.t("addFirstExam"))
                        .font(RecallFont.inter(15, .semibold))
                        .foregroundColor(palette.violet)
                        .padding(.horizontal, 20)
                        .frame(height: 48)
                        .background(Capsule().fill(.white))
                }
                .buttonStyle(PressableStyle())
                .padding(.top, 4)
            }
        }
    }

    private func examCard(_ record: ExamRecord) -> some View {
        let missing = record.missingAnswers
        let meta: String = {
            if missing > 0 {
                return "\(Plural.questions(record.totalQuestions)) · \(missing) \(s.t("missingAnswers"))"
            }
            if !record.missedIndices.isEmpty {
                return "\(Plural.questions(record.totalQuestions)) · \(record.missedIndices.count) \(s.t("toReview"))"
            }
            if record.attemptCount == 0 {
                return "\(Plural.questions(record.totalQuestions)) · \(s.t("noAttemptsYet"))"
            }
            return "\(Plural.questions(record.totalQuestions)) · \(Plural.attempts(record.attemptCount))"
        }()

        return Button {
            Haptics.tap(enabled: haptics)
            onOpenExam(record)
        } label: {
            HStack(spacing: 12) {
                CategoryIcon(title: record.title, size: 48)
                VStack(alignment: .leading, spacing: 3) {
                    Text(record.title)
                        .font(RecallFont.inter(15.5, .semibold))
                        .foregroundColor(palette.ink)
                        .lineLimit(1)
                    Text(meta)
                        .font(RecallFont.inter(12))
                        .foregroundColor(missing > 0 ? palette.onCoralContainer : palette.muted)
                        .lineLimit(1)
                }
                Spacer(minLength: 6)
                if let best = record.bestScorePct {
                    VStack(alignment: .trailing, spacing: 5) {
                        Text("\(best)%")
                            .font(RecallFont.inter(13.5, .bold))
                            .foregroundColor(best >= 70 ? palette.onLimeContainer : palette.onCoralContainer)
                        ZStack(alignment: .leading) {
                            Capsule().fill(palette.surfaceSubtle).frame(width: 58, height: 6)
                            Capsule().fill(best >= 70 ? palette.lime : palette.coral)
                                .frame(width: 58 * CGFloat(min(max(best, 0), 100)) / 100, height: 6)
                        }
                    }
                } else {
                    Image(systemName: s.isRTL ? "chevron.left" : "chevron.right")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(palette.muted)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity)
            .cardSurface(palette)
        }
        .buttonStyle(PressableStyle(scale: 0.985))
    }

    private func cycleSort() {
        let all = SortMode.allCases
        let idx = all.firstIndex(of: app.settings.sortMode) ?? 0
        app.settings.sortMode = all[(idx + 1) % all.count]
        Haptics.select(enabled: haptics)
    }
}
