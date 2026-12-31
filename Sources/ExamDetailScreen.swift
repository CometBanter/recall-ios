import SwiftUI

struct ExamDetailScreen: View {
    @EnvironmentObject var app: AppState
    @Environment(\.palette) private var palette
    @Environment(\.strings) private var s
    @Environment(\.hapticsEnabled) private var haptics

    var record: ExamRecord
    var onBack: () -> Void
    var onStart: (Bool) -> Void
    var onReview: () -> Void
    var onHost: () -> Void
    var onDelete: () -> Void
    var onUpdate: (ExamRecord) -> Void

    @State private var confirmDelete = false

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    BackButton { onBack() }
                    Spacer()
                    Menu {
                        ShareLink(item: app.androidJSON(for: record)) {
                            Label("Export JSON (Android)", systemImage: "square.and.arrow.up")
                        }
                        Button(role: .destructive) { confirmDelete = true } label: {
                            Label(s.t("deleteExam"), systemImage: "trash")
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(palette.ink)
                            .frame(width: 44, height: 44)
                            .background(Circle().fill(palette.surfaceSubtle))
                    }
                }
                .padding(.top, 6)

                HStack(spacing: 12) {
                    CategoryIcon(title: record.title, size: 56)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(record.title)
                            .font(RecallFont.grotesk(24, .bold))
                            .foregroundColor(palette.ink)
                            .lineLimit(3)
                        if let desc = record.form.description, !desc.isEmpty {
                            Text(desc)
                                .font(RecallFont.inter(12.5))
                                .foregroundColor(palette.muted)
                                .lineLimit(2)
                        }
                    }
                    Spacer()
                }

                HStack(spacing: 10) {
                    StatTile(value: "\(record.totalQuestions)", label: s.t("questions"),
                             tint: palette.violetSoft, bodyText: palette.onVioletSoft)
                    StatTile(value: "\(record.answersFound)", label: s.t("answersSaved"),
                             tint: palette.limeContainer, bodyText: palette.onLimeContainer)
                }
                HStack(spacing: 10) {
                    StatTile(value: record.bestScorePct.map { "\($0)%" } ?? "—", label: s.t("bestScore"),
                             tint: palette.surfaceSubtle, bodyText: palette.ink)
                    StatTile(value: "\(record.attemptCount)", label: s.t("attemptsLabel"),
                             tint: palette.surfaceSubtle, bodyText: palette.ink)
                }

                if record.missingAnswers > 0 {
                    HStack(spacing: 8) {
                        Image(systemName: "key.slash").font(.system(size: 13, weight: .semibold))
                        Text(s.t("noAnswersYet")).font(RecallFont.inter(12.5, .medium))
                    }
                    .foregroundColor(palette.onCoralContainer)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(palette.coralContainer))
                }

                PrimaryButton(title: s.t("startPractice"), icon: "play.fill") { onStart(false) }
                if !record.missedIndices.isEmpty {
                    SecondaryButton(title: "\(s.t("missedOnly")) · \(record.missedIndices.count)", icon: "arrow.counterclockwise") {
                        onStart(true)
                    }
                }

                VStack(spacing: 0) {
                    rowButton(icon: "list.bullet.rectangle", title: s.t("reviewAnswers"), tint: palette.violetSoft, tintInk: palette.onVioletSoft) {
                        onReview()
                    }
                    Divider().overlay(palette.outline)
                    rowButton(icon: "wifi", title: s.t("hostOnWifi"), tint: palette.skyContainer, tintInk: palette.onSkyContainer) {
                        onHost()
                    }
                    Divider().overlay(palette.outline)
                    rowButton(icon: "trash", title: s.t("deleteExam"), tint: palette.coralContainer, tintInk: palette.onCoralContainer) {
                        confirmDelete = true
                    }
                }
                .padding(.horizontal, 14)
                .cardSurface(palette)

                Spacer(minLength: 40)
            }
            .padding(.horizontal, 20)
        }
        .alert(s.t("deleteExam"), isPresented: $confirmDelete) {
            Button(s.t("cancel"), role: .cancel) {}
            Button(s.t("delete"), role: .destructive) { onDelete() }
        } message: {
            Text(s.t("deleteConfirm"))
        }
    }

    private func rowButton(icon: String, title: String, tint: Color, tintInk: Color, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.tap(enabled: haptics)
            action()
        } label: {
            HStack(spacing: 12) {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(tint)
                    .frame(width: 38, height: 38)
                    .overlay(Image(systemName: icon).font(.system(size: 15, weight: .semibold)).foregroundColor(tintInk))
                Text(title)
                    .font(RecallFont.inter(14.5, .medium))
                    .foregroundColor(palette.ink)
                Spacer()
                Image(systemName: s.isRTL ? "chevron.left" : "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(palette.muted)
            }
            .padding(.vertical, 11)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Quiz runner

struct QuizRunnerScreen: View {
    @EnvironmentObject var app: AppState
    @Environment(\.palette) private var palette
    @Environment(\.strings) private var s
    @Environment(\.hapticsEnabled) private var haptics

    var onExit: () -> Void
    var onFinished: () -> Void

    @State private var textAnswer: String = ""
    @State private var appeared = false

    var body: some View {
        VStack(spacing: 0) {
            topBar
            if let item = app.session.current {
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 16) {
                        questionCard(item)
                        if item.checked {
                            feedbackCard(item)
                        }
                        Spacer(minLength: 20)
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 12)
                    .id(item.id)
                    .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                            removal: .move(edge: .leading).combined(with: .opacity)))
                }
            }
            bottomBar
        }
        .background(palette.bg.ignoresSafeArea())
        .onAppear {
            appeared = true
            syncText()
        }
    }

    private var topBar: some View {
        VStack(spacing: 12) {
            HStack {
                Button {
                    Haptics.tap(enabled: haptics)
                    onExit()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(palette.ink)
                        .frame(width: 40, height: 40)
                        .background(Circle().fill(palette.surfaceSubtle))
                }
                Spacer()
                Text("\(app.session.currentIndex + 1) / \(app.session.items.count)")
                    .font(RecallFont.mono(12, .medium))
                    .foregroundColor(palette.muted)
                Spacer()
                ScoreRing(percentage: app.session.scorePct, size: 40, stroke: 4, onDark: false, useLime: true)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(palette.surfaceHigh)
                    Capsule()
                        .fill(LinearGradient(colors: [palette.violet, palette.violetBright], startPoint: .leading, endPoint: .trailing))
                        .frame(width: geo.size.width * progress)
                }
            }
            .frame(height: 6)
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 4)
    }

    private var progress: CGFloat {
        let total = max(app.session.items.count, 1)
        return CGFloat(app.session.currentIndex + (app.session.current?.checked == true ? 1 : 0)) / CGFloat(total)
    }

    private func questionCard(_ item: QuizItem) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 6) {
                Text(item.question.questionType.label.uppercased())
                    .font(RecallFont.mono(10, .medium))
                    .foregroundColor(palette.muted)
                if item.question.required {
                    Text("•").foregroundColor(palette.coral)
                }
                Spacer()
                if item.isGradable {
                    Chip(text: s.t("answersSaved"), background: palette.limeContainer, foreground: palette.onLimeContainer)
                }
            }

            Text(item.question.question)
                .font(RecallFont.grotesk(22, .semibold))
                .foregroundColor(palette.ink)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)

            if let desc = item.question.description, !desc.isEmpty {
                Text(desc)
                    .font(RecallFont.inter(13))
                    .foregroundColor(palette.muted)
            }

            if item.question.isChoiceBased {
                VStack(spacing: 9) {
                    ForEach(item.displayChoices, id: \.self) { choice in
                        choiceRow(item, choice)
                    }
                }
            } else {
                RecallTextField(placeholder: s.t("typeYourAnswer"), text: $textAnswer, icon: "text.cursor")
                    .disabled(item.checked)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(palette)
    }

    private func choiceRow(_ item: QuizItem, _ choice: String) -> some View {
        let selected = item.selections.contains(choice)
        let isCorrectChoice = item.checked && item.question.answers.contains(where: {
            QuizEngine.normalize($0) == QuizEngine.normalize(choice)
        })
        let isWrongPick = item.checked && selected && !isCorrectChoice

        var bg = palette.surfaceSubtle
        var border = palette.outline
        var fg = palette.ink
        if selected && !item.checked { bg = palette.violetSoft; border = palette.violet.opacity(0.45); fg = palette.deepInk }
        if isCorrectChoice { bg = palette.limeContainer; border = palette.lime; fg = palette.onLimeContainer }
        if isWrongPick { bg = palette.coralContainer; border = palette.coral; fg = palette.onCoralContainer }

        return Button {
            guard !item.checked else { return }
            Haptics.select(enabled: haptics)
            var updated = item
            if item.question.isMultiSelect {
                if selected { updated.selections.removeAll { $0 == choice } } else { updated.selections.append(choice) }
            } else {
                updated.selections = [choice]
            }
            if let idx = app.session.items.firstIndex(where: { $0.id == item.id }) {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                    app.session.items[idx] = updated
                }
            }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: selectionSymbol(item, choice))
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(fg)
                Text(choice)
                    .font(RecallFont.inter(14.5, selected ? .semibold : .regular))
                    .foregroundColor(fg)
                    .multilineTextAlignment(.leading)
                Spacer()
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 13)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 15, style: .continuous).fill(bg))
            .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).stroke(border, lineWidth: 1.2))
        }
        .buttonStyle(PressableStyle(scale: 0.985))
    }

    private func selectionSymbol(_ item: QuizItem, _ choice: String) -> String {
        let selected = item.selections.contains(choice)
        if item.checked {
            let correct = item.question.answers.contains { QuizEngine.normalize($0) == QuizEngine.normalize(choice) }
            if correct { return "checkmark.circle.fill" }
            if selected { return "xmark.circle.fill" }
            return item.question.isMultiSelect ? "square" : "circle"
        }
        if item.question.isMultiSelect {
            return selected ? "checkmark.square.fill" : "square"
        }
        return selected ? "largecircle.fill.circle" : "circle"
    }

    private func feedbackCard(_ item: QuizItem) -> some View {
        let correct = item.isCorrect == true
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: correct ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                    .font(.system(size: 14, weight: .semibold))
                Text(correct ? s.t("correct") : s.t("notQuite"))
                    .font(RecallFont.inter(14, .semibold))
            }
            if !correct {
                Text("\(s.t("correctAnswer")): \(QuizEngine.answerText(for: item.question))")
                    .font(RecallFont.inter(13))
                    .foregroundColor(palette.onCoralContainer)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .foregroundColor(correct ? palette.onLimeContainer : palette.onCoralContainer)
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous)
            .fill(correct ? palette.limeContainer : palette.coralContainer))
        .transition(.scale(scale: 0.96).combined(with: .opacity))
    }

    private var bottomBar: some View {
        VStack(spacing: 10) {
            if let item = app.session.current {
                if !item.checked {
                    PrimaryButton(title: s.t("checkAnswer"), icon: "checkmark") {
                        var updated = item
                        if !updated.question.isChoiceBased { updated.textAnswer = textAnswer }
                        app.submit(item: updated)
                    }
                } else {
                    PrimaryButton(title: app.session.currentIndex + 1 < app.session.items.count ? s.t("next") : s.t("seeResults"),
                                  icon: "arrow.right") {
                        textAnswer = ""
                        if app.session.currentIndex + 1 < app.session.items.count {
                            app.advance()
                            syncText()
                        } else {
                            app.finishQuiz()
                            onFinished()
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 12)
    }

    private func syncText() {
        textAnswer = app.session.current?.textAnswer ?? ""
    }
}
