import SwiftUI

struct ImportWizardScreen: View {
    @EnvironmentObject var app: AppState
    @Environment(\.palette) private var palette
    @Environment(\.strings) private var s
    @Environment(\.hapticsEnabled) private var haptics

    var onClose: () -> Void
    var onFinished: (ExamRecord) -> Void

    @State private var step = 1
    @State private var link = ""
    @State private var loading = false
    @State private var loadingLabel = ""
    @State private var form: RecallForm? = nil
    @State private var meta: FormMeta? = nil
    @State private var learning = false
    @State private var learnNote: String? = nil
    @State private var errorMessage: String? = nil
    @State private var editing: RecallQuestion? = nil
    @State private var showAll = false

    var body: some View {
        ZStack {
            palette.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                header
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 16) {
                        switch step {
                        case 1: stepOne
                        case 2: stepTwo
                        default: stepThree
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 130)
                }
            }
            if loading {
                loadingOverlay
            }
            VStack {
                Spacer()
                bottomBar
            }
        }
        .sheet(item: $editing) { question in
            ManualAnswerSheet(question: question) { answers in
                if var current = form, let idx = current.questions.firstIndex(where: { $0.id == question.id }) {
                    current.questions[idx].answers = answers
                    current.questions[idx].answerStatus = answers.isEmpty ? AnswerStatus.notReleased.rawValue : AnswerStatus.found.rawValue
                    current.questions[idx].answerSource = answers.isEmpty ? nil : "manual"
                    current.answersFound = current.questions.filter { $0.isGradable }.count
                    form = current
                }
                editing = nil
            } onCancel: { editing = nil }
        }
        .alert(s.t("importFailed"), isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("OK", role: .cancel) { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private var header: some View {
        HStack {
            BackButton {
                if step > 1 { withAnimation { step -= 1 } } else { onClose() }
            }
            Spacer()
            StepProgress(step: step)
            Spacer()
            Color.clear.frame(width: 44, height: 44)
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
    }

    // MARK: Step 1

    private var stepOne: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(String(format: s.t("stepOf"), 1))
                .font(RecallFont.mono(11, .medium))
                .foregroundColor(palette.muted)
                .padding(.top, 6)
            Text(s.t("pasteTheLink"))
                .font(RecallFont.grotesk(30, .bold))
                .foregroundColor(palette.ink)
            Text(s.t("pasteSubtitle"))
                .font(RecallFont.inter(14))
                .foregroundColor(palette.muted)

            HStack(spacing: 8) {
                RecallTextField(placeholder: "docs.google.com/forms/d/e/…", text: $link, icon: "link")
                Button {
                    if let pasted = UIPasteboard.general.string { link = pasted }
                    Haptics.tap(enabled: haptics)
                } label: {
                    Text(s.t("paste"))
                        .font(RecallFont.inter(13.5, .semibold))
                        .foregroundColor(palette.isDark ? .black : .white)
                        .padding(.horizontal, 16)
                        .frame(height: 44)
                        .background(Capsule().fill(palette.ink))
                }
                .buttonStyle(PressableStyle())
            }

            if let form {
                foundCard(form)
            }
        }
    }

    private func foundCard(_ form: RecallForm) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "checkmark.seal.fill").font(.system(size: 14, weight: .semibold))
                Text(s.t("formFound")).font(RecallFont.inter(13.5, .semibold))
            }
            .foregroundColor(palette.onLimeContainer)

            Text(form.title)
                .font(RecallFont.grotesk(20, .bold))
                .foregroundColor(palette.ink)

            Text("\(form.questions.count) \(s.t("questions")) · \(typeSummary(form))")
                .font(RecallFont.inter(12.5))
                .foregroundColor(palette.muted)

            HStack(spacing: 6) {
                ForEach(typeCounts(form).prefix(3)) { item in
                    Chip(text: "\(item.count) \(item.label)", background: .white.opacity(0.75), foreground: palette.onLimeContainer)
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(palette.limeContainer))
    }

    // MARK: Step 2

    private var stepTwo: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(String(format: s.t("stepOf"), 2))
                .font(RecallFont.mono(11, .medium))
                .foregroundColor(palette.muted)
                .padding(.top, 6)
            Text(s.t("whatWeFound"))
                .font(RecallFont.grotesk(30, .bold))
                .foregroundColor(palette.ink)

            if let form {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text("\(form.questions.count)")
                        .font(RecallFont.grotesk(52, .bold))
                        .foregroundColor(palette.ink)
                    Text(s.t("questions"))
                        .font(RecallFont.inter(14))
                        .foregroundColor(palette.muted)
                }

                HStack(spacing: 10) {
                    ForEach(typeCounts(form).prefix(2)) { item in
                        StatTile(value: "\(item.count)", label: item.label,
                                 tint: item.label.contains("Multiple") ? palette.violetSoft : palette.limeContainer,
                                 bodyText: item.label.contains("Multiple") ? palette.onVioletSoft : palette.onLimeContainer)
                    }
                }

                SectionHeader(title: s.t("firstThree"), trailing: showAll ? s.t("close") : s.t("seeAll")) {
                    withAnimation { showAll.toggle() }
                }
                .padding(.top, 4)

                VStack(spacing: 0) {
                    let preview = showAll ? form.questions : Array(form.questions.prefix(3))
                    ForEach(Array(preview.indices), id: \.self) { idx in
                        let q = preview[idx]
                        HStack(alignment: .top, spacing: 10) {
                            Text(String(format: "%02d", idx + 1))
                                .font(RecallFont.mono(11))
                                .foregroundColor(palette.muted)
                            VStack(alignment: .leading, spacing: 6) {
                                Text(q.question)
                                    .font(RecallFont.inter(14, .medium))
                                    .foregroundColor(palette.ink)
                                    .multilineTextAlignment(.leading)
                                Chip(text: q.choices.isEmpty ? q.questionType.label : "\(q.choices.count) choices",
                                     background: palette.surfaceSubtle, foreground: palette.muted)
                            }
                            Spacer()
                        }
                        .padding(.vertical, 12)
                        if idx < preview.count - 1 {
                            Divider().overlay(palette.outline)
                        }
                    }
                }
                .padding(.horizontal, 14)
                .cardSurface(palette)

                HStack(spacing: 8) {
                    Image(systemName: "key.slash").font(.system(size: 13, weight: .semibold))
                    Text("\(s.t("answersSaved")): \(form.answersFound) / \(form.questions.count)")
                        .font(RecallFont.inter(12.5, .medium))
                }
                .foregroundColor(palette.onCoralContainer)
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(palette.coralContainer))
            }
        }
    }

    // MARK: Step 3

    private var stepThree: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(String(format: s.t("stepOf"), 3))
                .font(RecallFont.mono(11, .medium))
                .foregroundColor(palette.muted)
                .padding(.top, 6)
            Text(s.t("howAnswers"))
                .font(RecallFont.grotesk(28, .bold))
                .foregroundColor(palette.ink)
                .lineSpacing(2)

            Button {
                learnNow()
            } label: {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 10) {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(palette.violet)
                            .frame(width: 44, height: 44)
                            .overlay(Image(systemName: learning ? "hourglass" : "bolt.fill").font(.system(size: 18, weight: .bold)).foregroundColor(.white))
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(s.t("learnForMe")).font(RecallFont.inter(15, .semibold)).foregroundColor(palette.ink)
                                Chip(text: s.t("oneAttempt"), background: palette.violetSoft, foreground: palette.onVioletSoft)
                            }
                            Text(learnNote ?? s.t("learnBody"))
                                .font(RecallFont.inter(12))
                                .foregroundColor(palette.muted)
                                .multilineTextAlignment(.leading)
                        }
                        Spacer()
                        Image(systemName: s.isRTL ? "chevron.left" : "chevron.right")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(palette.muted)
                    }
                    HStack(spacing: 6) {
                        Chip(text: s.t("noSignIn"), icon: "wifi.slash", background: palette.limeContainer, foreground: palette.onLimeContainer)
                        Chip(text: s.t("noEmail"), icon: "at", background: palette.limeContainer, foreground: palette.onLimeContainer)
                        Chip(text: s.t("noName"), icon: "person.crop.circle.badge.xmark", background: palette.limeContainer, foreground: palette.onLimeContainer)
                    }
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .cardSurface(palette)
            }
            .buttonStyle(PressableStyle(scale: 0.99))

            if let form {
                SectionHeader(title: s.t("reviewAnswers"), trailing: "\(form.answersFound)/\(form.questions.count)")
                VStack(spacing: 0) {
                    ForEach(form.questions) { q in
                        Button {
                            Haptics.tap(enabled: haptics)
                            editing = q
                        } label: {
                            HStack(alignment: .top, spacing: 10) {
                                Image(systemName: q.isGradable ? "checkmark.circle.fill" : "circle.dashed")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundColor(q.isGradable ? palette.onLimeContainer : palette.muted)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(q.question)
                                        .font(RecallFont.inter(13.5, .medium))
                                        .foregroundColor(palette.ink)
                                        .multilineTextAlignment(.leading)
                                        .lineLimit(3)
                                    Text(q.isGradable ? q.answers.joined(separator: " · ") : s.t("tapToAddAnswer"))
                                        .font(RecallFont.inter(11.5))
                                        .foregroundColor(q.isGradable ? palette.onLimeContainer : palette.muted)
                                        .multilineTextAlignment(.leading)
                                }
                                Spacer()
                            }
                            .padding(.vertical, 11)
                        }
                        .buttonStyle(.plain)
                        Divider().overlay(palette.outline)
                    }
                }
                .padding(.horizontal, 14)
                .cardSurface(palette)
            }
        }
    }

    // MARK: Bottom bar & loading

    private var bottomBar: some View {
        VStack(spacing: 8) {
            switch step {
            case 1:
                PrimaryButton(title: s.t("readQuestions")) { readQuestions() }
            case 2:
                PrimaryButton(title: s.t("addAnswers")) {
                    withAnimation { step = 3 }
                    Haptics.medium(enabled: haptics)
                }
            default:
                PrimaryButton(title: s.t("done"), icon: "checkmark") { finish() }
            }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 10)
        .background(
            LinearGradient(colors: [palette.bg.opacity(0), palette.bg], startPoint: .top, endPoint: .bottom)
                .frame(height: 130)
                .allowsHitTesting(false),
            alignment: .bottom
        )
    }

    private var loadingOverlay: some View {
        ZStack {
            Color.black.opacity(0.25).ignoresSafeArea()
            VStack(spacing: 14) {
                ProgressView().tint(palette.violet).scaleEffect(1.3)
                Text(loadingLabel)
                    .font(RecallFont.inter(13.5, .medium))
                    .foregroundColor(palette.ink)
            }
            .padding(26)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(palette.surface))
            .softShadow()
        }
    }

    // MARK: Actions

    private func readQuestions() {
        guard !link.isEmpty else { return }
        loading = true
        loadingLabel = s.t("reading")
        Haptics.medium(enabled: haptics)
        Task {
            do {
                let page = try await GoogleFormsParser.fetchPage(url: link)
                await MainActor.run {
                    form = page.form
                    meta = page.meta
                    loading = false
                    withAnimation { step = 2 }
                    Haptics.success(enabled: haptics)
                }
            } catch {
                await MainActor.run {
                    loading = false
                    errorMessage = error.localizedDescription
                    Haptics.error(enabled: haptics)
                }
            }
        }
    }

    private func learnNow() {
        guard let form, let meta, !learning else { return }
        learning = true
        loading = true
        loadingLabel = s.t("learning")
        learnNote = s.t("learning")
        Haptics.medium(enabled: haptics)
        Task {
            do {
                let result = try await GoogleFormsLearner.learn(form: form, meta: meta)
                await MainActor.run {
                    self.form = result.form
                    learning = false
                    loading = false
                    learnNote = result.form.statusMessage
                    Haptics.success(enabled: haptics)
                }
            } catch {
                await MainActor.run {
                    learning = false
                    loading = false
                    learnNote = error.localizedDescription
                    Haptics.error(enabled: haptics)
                }
            }
        }
    }

    private func finish() {
        guard let form else { return }
        var final = form
        final.answersFound = final.questions.filter { $0.isGradable }.count
        final.statusMessage = final.answersFound == final.questions.count
            ? "All \(final.questions.count) answers ready for offline practice."
            : "\(final.answersFound) of \(final.questions.count) questions have answers saved."
        let record = app.addExam(from: final)
        Haptics.success(enabled: haptics)
        onFinished(record)
    }

    struct TypeCount: Identifiable {
        var id: String { label }
        var label: String
        var count: Int
    }

    private func typeCounts(_ form: RecallForm) -> [TypeCount] {
        var counts: [String: Int] = [:]
        for q in form.questions { counts[q.questionType.label, default: 0] += 1 }
        return counts.sorted { $0.value > $1.value }.map { TypeCount(label: $0.key, count: $0.value) }
    }

    private func typeSummary(_ form: RecallForm) -> String {
        let types = Set(form.questions.map { $0.questionType }).count
        return "\(types) question types"
    }
}

// MARK: - Manual answer sheet

struct ManualAnswerSheet: View {
    @Environment(\.palette) private var palette
    @Environment(\.strings) private var s
    @Environment(\.hapticsEnabled) private var haptics
    var question: RecallQuestion
    var onSave: ([String]) -> Void
    var onCancel: () -> Void

    @State private var text: String = ""
    @State private var selections: Set<String> = []

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text(question.question)
                        .font(RecallFont.inter(15, .semibold))
                        .foregroundColor(palette.ink)
                    if question.isChoiceBased {
                        VStack(spacing: 8) {
                            ForEach(question.choices, id: \.self) { choice in
                                Button {
                                    Haptics.select(enabled: haptics)
                                    if question.isMultiSelect {
                                        if selections.contains(choice) { selections.remove(choice) } else { selections.insert(choice) }
                                    } else {
                                        selections = [choice]
                                    }
                                } label: {
                                    HStack {
                                        Text(choice)
                                            .font(RecallFont.inter(14))
                                            .foregroundColor(palette.ink)
                                            .multilineTextAlignment(.leading)
                                        Spacer()
                                        Image(systemName: selections.contains(choice) ? "checkmark.circle.fill" : "circle")
                                            .foregroundColor(selections.contains(choice) ? palette.violet : palette.muted)
                                    }
                                    .padding(12)
                                    .background(RoundedRectangle(cornerRadius: 14).fill(selections.contains(choice) ? palette.violetSoft : palette.surface))
                                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(selections.contains(choice) ? palette.violet.opacity(0.4) : palette.outline))
                                }
                                .buttonStyle(PressableStyle())
                            }
                        }
                    } else {
                        RecallTextField(placeholder: s.t("typeYourAnswer"), text: $text, icon: "text.cursor")
                    }
                }
                .padding(16)
            }
            .background(palette.bg)
            .navigationTitle(s.t("myAnswerKey"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(s.t("cancel")) { onCancel() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(s.t("done")) {
                        if question.isChoiceBased {
                            onSave(Array(selections))
                        } else {
                            onSave(text.isEmpty ? [] : [text])
                        }
                        Haptics.tap(enabled: haptics)
                    }
                    .fontWeight(.semibold)
                }
            }
            .onAppear {
                text = question.answers.first ?? ""
                selections = Set(question.answers)
            }
        }
        .presentationDetents([.medium, .large])
    }
}
