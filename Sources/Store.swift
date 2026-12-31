import Foundation
import SwiftUI
import Combine

// MARK: - Settings

enum ThemeMode: String, Codable, CaseIterable {
    case system, light, dark
    var label: String {
        switch self {
        case .system: return "System"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }
}

enum SortMode: String, Codable, CaseIterable {
    case recent, name, score
    var label: String {
        switch self {
        case .recent: return "Recent"
        case .name: return "Name"
        case .score: return "Score"
        }
    }
}

enum AppLanguage: String, Codable, CaseIterable {
    case english = "en"
    case arabic = "ar"
    var label: String { self == .english ? "English" : "العربية" }
}

struct RecallSettings: Codable {
    var themeMode: ThemeMode = .system
    var trueBlack: Bool = false
    var language: AppLanguage = .english
    var haptics: Bool = true
    var fontScale: Double = 1.0
    var sortMode: SortMode = .recent
    var onboardingDone: Bool = false
}

// MARK: - Store

final class AppState: ObservableObject {
    @Published var exams: [ExamRecord] = []
    @Published var settings: RecallSettings = RecallSettings() {
        didSet { persistSettings() }
    }
    @Published var session: QuizSession = QuizSession()
    @Published var toast: String? = nil

    private let fm = FileManager.default

    var documents: URL {
        fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }
    var storeURL: URL { documents.appendingPathComponent("recall-exams.json") }
    var settingsURL: URL { documents.appendingPathComponent("recall-settings.json") }

    var palette: RecallPalette {
        let dark: Bool
        switch settings.themeMode {
        case .system:
            dark = UITraitCollection.current.userInterfaceStyle == .dark
        case .light: dark = false
        case .dark: dark = true
        }
        if dark && settings.trueBlack { return .trueBlack }
        return dark ? .dark : .light
    }

    var strings: RecallStrings {
        settings.language == .arabic ? .arabic : .english
    }

    init() {
        load()
        if exams.isEmpty && ProcessInfo.processInfo.arguments.contains("-demo") {
            seedDemo()
        }
    }

    // MARK: persistence

    func load() {
        if let data = try? Data(contentsOf: settingsURL),
           let decoded = try? JSONDecoder().decode(RecallSettings.self, from: data) {
            settings = decoded
        }
        if let data = try? Data(contentsOf: storeURL),
           let decoded = try? JSONDecoder().decode([ExamRecord].self, from: data) {
            exams = decoded
        }
    }

    private func persistSettings() {
        guard let data = try? JSONEncoder().encode(settings) else { return }
        try? data.write(to: settingsURL, options: .atomic)
    }

    func persistExams() {
        guard let data = try? JSONEncoder().encode(exams) else { return }
        try? data.write(to: storeURL, options: .atomic)
    }

    // MARK: exam CRUD

    func addExam(from form: RecallForm) -> ExamRecord {
        var record = ExamRecord(form: form)
        record.addedAt = Date().timeIntervalSince1970
        exams.insert(record, at: 0)
        persistExams()
        return record
    }

    func update(_ record: ExamRecord) {
        if let i = exams.firstIndex(where: { $0.id == record.id }) {
            exams[i] = record
            persistExams()
        }
    }

    func delete(_ record: ExamRecord) {
        exams.removeAll { $0.id == record.id }
        persistExams()
    }

    func exam(_ id: String) -> ExamRecord? { exams.first { $0.id == id } }

    func sortedExams() -> [ExamRecord] {
        switch settings.sortMode {
        case .name: return exams.sorted { $0.title.lowercased() < $1.title.lowercased() }
        case .score: return exams.sorted { ($0.bestScorePct ?? -1) > ($1.bestScorePct ?? -1) }
        case .recent: return exams.sorted { ($0.lastAttemptAt ?? $0.addedAt) > ($1.lastAttemptAt ?? $1.addedAt) }
        }
    }

    // MARK: quiz

    func startQuiz(exam record: ExamRecord, missedOnly: Bool = false) {
        var items: [QuizItem] = []
        let source = record.form.questions.filter { q in
            if missedOnly { return record.missedIndices.contains(q.index) }
            return true
        }
        for q in source {
            var display = q.choices
            if display.count > 1 && q.questionType != .linearScale && q.questionType != .rating {
                display.shuffle()
            }
            items.append(QuizItem(question: q, displayChoices: display, isGradable: q.isGradable))
        }
        items.shuffle()
        session = QuizSession(examId: record.id, title: record.title, items: items,
                              currentIndex: 0, startedAt: Date().timeIntervalSince1970, phase: .running)
    }

    func answer(item: QuizItem) -> QuizItem {
        var updated = item
        updated.checked = true
        updated.isCorrect = QuizEngine.evaluate(updated)
        return updated
    }

    func submit(item: QuizItem) {
        guard let i = session.items.firstIndex(where: { $0.id == item.id }) else { return }
        let graded = answer(item: session.items[i])
        withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) {
            session.items[i] = graded
        }
        if let correct = graded.isCorrect {
            if correct { Haptics.success(enabled: settings.haptics) } else { Haptics.error(enabled: settings.haptics) }
        } else {
            Haptics.tap(enabled: settings.haptics)
        }
    }

    func advance() {
        guard session.currentIndex + 1 < session.items.count else {
            finishQuiz()
            return
        }
        withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) {
            session.currentIndex += 1
        }
        Haptics.tap(enabled: settings.haptics)
    }

    func finishQuiz() {
        session.finishedAt = Date().timeIntervalSince1970
        session.phase = .summary
        guard var record = exam(session.examId) else { return }
        record.attemptCount += 1
        record.lastAttemptAt = session.finishedAt
        let pct = session.scorePct
        record.bestScorePct = max(record.bestScorePct ?? 0, pct)
        record.lastResumeIndex = session.items.count
        let missed = session.missedItems.map { $0.question.index }
        record.missedIndices = Array(Set(missed)).sorted()
        update(record)
        Haptics.success(enabled: settings.haptics)
    }

    func saveProgress(index: Int) {
        guard var record = exam(session.examId) else { return }
        record.lastResumeIndex = index
        update(record)
    }

    // MARK: answers

    func setAnswers(examId: String, questionId: String, answers: [String]) {
        guard let idx = exams.firstIndex(where: { $0.id == examId }) else { return }
        guard let qIdx = exams[idx].form.questions.firstIndex(where: { $0.id == questionId }) else { return }
        let cleaned = answers.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        exams[idx].form.questions[qIdx].answers = cleaned
        exams[idx].form.questions[qIdx].answerStatus = cleaned.isEmpty ? AnswerStatus.notReleased.rawValue : AnswerStatus.found.rawValue
        exams[idx].form.questions[qIdx].answerSource = cleaned.isEmpty ? nil : "manual"
        exams[idx].form.answersFound = exams[idx].form.questions.filter { $0.isGradable }.count
        persistExams()
    }

    // MARK: demo

    /// Exports an exam in the exact JSON shape the Android app writes, so a file
    /// moves between the two apps without conversion.
    func androidJSON(for record: ExamRecord) -> String {
        var form = record.form
        form.questions = form.questions.enumerated().map { index, question in
            var copy = question
            copy.index = index + 1
            if !copy.entryId.hasPrefix("entry.") {
                copy.entryId = "entry." + copy.entryId
            }
            return copy
        }
        form.totalQuestions = form.questions.count
        form.answersFound = form.questions.filter { $0.isGradable }.count
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        guard let data = try? encoder.encode(form), let text = String(data: data, encoding: .utf8) else {
            return "{}"
        }
        return text
    }

    private func seedDemo() {
        func q(_ i: Int, _ text: String, _ choices: [String], _ answers: [String], _ type: QuestionType = .multipleChoice) -> RecallQuestion {
            RecallQuestion(index: i, entryId: "entry.\(1000 + i)", question: text, description: nil,
                           type: type.rawValue, required: true, choices: choices, answers: answers,
                           answerStatus: answers.isEmpty ? AnswerStatus.notReleased.rawValue : AnswerStatus.found.rawValue,
                           answerSource: answers.isEmpty ? nil : "learned", feedback: nil, gridRows: nil)
        }
        let physics = RecallForm(
            title: "Physics — Final Revision",
            description: "Grade 10 · mechanics and momentum",
            sourceUrl: "https://docs.google.com/forms/d/e/demo/viewform",
            junkAttemptSubmitted: true, answersReleased: true,
            scoreSummary: "0 / 80",
            statusMessage: "All 80 answers ready for offline practice.",
            totalQuestions: 80, answersFound: 80,
            questions: [
                q(0, "A 2 kg block slides down a frictionless incline at 30°. What is its acceleration?",
                  ["4.9 m/s²", "9.8 m/s²", "2.5 m/s²", "0 m/s²"], ["4.9 m/s²"]),
                q(1, "The total momentum of an isolated system is conserved in every collision.",
                  ["True", "False"], ["True"]),
                q(2, "Which graph shows constant acceleration on a velocity–time plot?",
                  ["A straight rising line", "A flat line", "A parabola", "A falling curve"], ["A straight rising line"]),
                q(3, "What is the SI unit of impulse?", ["N·s", "J", "W", "kg/m"], ["N·s"]),
                q(4, "Kinetic energy is conserved in a perfectly inelastic collision.",
                  ["True", "False"], ["False"])
            ])
        var p = ExamRecord(form: physics)
        p.bestScorePct = 39
        p.attemptCount = 3
        p.lastResumeIndex = 2
        p.missedIndices = [1, 3, 4]
        p.lastAttemptAt = Date().timeIntervalSince1970 - 3600
        p.addedAt = Date().timeIntervalSince1970 - 7200

        let chem = RecallForm(
            title: "Chemistry — Chapter 2",
            description: "Periodic trends",
            sourceUrl: "https://docs.google.com/forms/d/e/demo2/viewform",
            statusMessage: "All 80 answers ready.",
            totalQuestions: 80, answersFound: 80,
            questions: [
                q(0, "Which element has the largest atomic radius?", ["Na", "Cl", "Mg", "Al"], ["Na"]),
                q(1, "Ionisation energy increases across a period.", ["True", "False"], ["True"])
            ])
        var c = ExamRecord(form: chem)
        c.bestScorePct = 92
        c.attemptCount = 5
        c.missedIndices = [1, 4, 9, 12]
        c.lastAttemptAt = Date().timeIntervalSince1970 - 86_400 * 2
        c.addedAt = Date().timeIntervalSince1970 - 86_400 * 3

        let arabic = RecallForm(
            title: "الدراسات الاجتماعية",
            description: "الوحدة الثانية",
            sourceUrl: "https://docs.google.com/forms/d/e/demo3/viewform",
            statusMessage: "46 of 49 questions have answers saved.",
            totalQuestions: 49, answersFound: 46,
            questions: [q(0, "ما عاصمة المملكة العربية السعودية؟", ["الرياض", "جدة", "الدمام", "مكة"], ["الرياض"])])
        var a = ExamRecord(form: arabic)
        a.lastAttemptAt = Date().timeIntervalSince1970 - 86_400 * 4
        a.addedAt = Date().timeIntervalSince1970 - 86_400 * 5

        let german = RecallForm(
            title: "German — Wortschatz",
            description: "Wortschatz A2",
            sourceUrl: "https://docs.google.com/forms/d/e/demo4/viewform",
            statusMessage: "All 50 answers ready.",
            totalQuestions: 50, answersFound: 50,
            questions: [q(0, "Was heißt „der Tisch“ auf Englisch?", ["table", "chair", "door", "window"], ["table"])])
        var g = ExamRecord(form: german)
        g.addedAt = Date().timeIntervalSince1970 - 86_400 * 6

        let math = RecallForm(
            title: "Math — Polynomials",
            description: "Algebra practice",
            sourceUrl: "https://docs.google.com/forms/d/e/demo5/viewform",
            statusMessage: "All 75 answers ready.",
            totalQuestions: 75, answersFound: 75,
            questions: [q(0, "What is the degree of 4x³ + 2x − 7?", ["3", "2", "4", "1"], ["3"])])
        var m = ExamRecord(form: math)
        m.bestScorePct = 84
        m.attemptCount = 2
        m.lastAttemptAt = Date().timeIntervalSince1970 - 86_400 * 2
        m.addedAt = Date().timeIntervalSince1970 - 86_400 * 2

        exams = [p, c, a, g, m]
        persistExams()
    }
}
