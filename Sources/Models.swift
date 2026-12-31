import Foundation

// MARK: - Question model (mirrors the Android JSON contract)

enum QuestionType: String, Codable, CaseIterable {
    case shortAnswer = "short_answer"
    case paragraph = "paragraph"
    case multipleChoice = "multiple_choice"
    case dropdown = "dropdown"
    case checkboxes = "checkboxes"
    case linearScale = "linear_scale"
    case multipleChoiceGrid = "multiple_choice_grid"
    case checkboxGrid = "checkbox_grid"
    case date = "date"
    case time = "time"
    case fileUpload = "file_upload"
    case rating = "rating"
    case unknown = "unknown"

    var label: String {
        switch self {
        case .shortAnswer: return "Short answer"
        case .paragraph: return "Paragraph"
        case .multipleChoice: return "Multiple choice"
        case .dropdown: return "Dropdown"
        case .checkboxes: return "Checkboxes"
        case .linearScale: return "Linear scale"
        case .multipleChoiceGrid: return "Choice grid"
        case .checkboxGrid: return "Checkbox grid"
        case .date: return "Date"
        case .time: return "Time"
        case .fileUpload: return "File upload"
        case .rating: return "Rating"
        case .unknown: return "Question"
        }
    }

    var isChoiceBased: Bool {
        switch self {
        case .multipleChoice, .dropdown, .checkboxes, .linearScale,
             .multipleChoiceGrid, .checkboxGrid, .rating:
            return true
        default:
            return false
        }
    }
}

enum AnswerStatus: String, Codable {
    case found
    case notReleased = "not_released"
    case ungraded
}

struct RecallQuestion: Codable, Identifiable, Hashable {
    var id: String = UUID().uuidString
    var index: Int
    var entryId: String
    var question: String
    var description: String?
    var type: String
    var required: Bool
    var choices: [String]
    var answers: [String]
    var answerStatus: String
    var answerSource: String?
    var feedback: String?
    var gridRows: [String]?

    enum CodingKeys: String, CodingKey {
        case id, index, entryId, question, description, type, required, choices, answers
        case answerStatus, answerSource, feedback, gridRows
    }

    init(index: Int, entryId: String, question: String, description: String?, type: String,
         required: Bool, choices: [String], answers: [String], answerStatus: String,
         answerSource: String?, feedback: String?, gridRows: [String]?) {
        self.index = index
        self.entryId = entryId
        self.question = question
        self.description = description
        self.type = type
        self.required = required
        self.choices = choices
        self.answers = answers
        self.answerStatus = answerStatus
        self.answerSource = answerSource
        self.feedback = feedback
        self.gridRows = gridRows
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(String.self, forKey: .id)) ?? UUID().uuidString
        index = (try? c.decode(Int.self, forKey: .index)) ?? 0
        entryId = (try? c.decode(String.self, forKey: .entryId)) ?? ""
        question = (try? c.decode(String.self, forKey: .question)) ?? "Question"
        description = try? c.decodeIfPresent(String.self, forKey: .description)
        type = (try? c.decode(String.self, forKey: .type)) ?? "multiple_choice"
        required = (try? c.decode(Bool.self, forKey: .required)) ?? false
        choices = (try? c.decode([String].self, forKey: .choices)) ?? []
        answers = (try? c.decode([String].self, forKey: .answers)) ?? []
        answerStatus = (try? c.decode(String.self, forKey: .answerStatus)) ?? "not_released"
        answerSource = try? c.decodeIfPresent(String.self, forKey: .answerSource)
        feedback = try? c.decodeIfPresent(String.self, forKey: .feedback)
        gridRows = try? c.decodeIfPresent([String].self, forKey: .gridRows)
    }

    var questionType: QuestionType { QuestionType(rawValue: type) ?? .unknown }
    var isGradable: Bool { answers.contains { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty } }
    var answerStatusValue: AnswerStatus { AnswerStatus(rawValue: answerStatus) ?? .notReleased }
    var isMultiSelect: Bool {
        if type == QuestionType.checkboxes.rawValue || type == QuestionType.checkboxGrid.rawValue { return true }
        return !choices.isEmpty && answers.count > 1
    }
    var isChoiceBased: Bool { questionType.isChoiceBased && !choices.isEmpty }
}

// MARK: - Imported form (the JSON file format)

struct RecallForm: Codable, Identifiable, Hashable {
    var id: String = UUID().uuidString
    var title: String
    var description: String?
    var sourceUrl: String
    var extractedAt: String
    var junkAttemptSubmitted: Bool
    var answersReleased: Bool
    var scoreSummary: String?
    var statusMessage: String
    var totalQuestions: Int
    var answersFound: Int
    var questions: [RecallQuestion]

    enum CodingKeys: String, CodingKey {
        case id, title, description, sourceUrl, extractedAt, junkAttemptSubmitted
        case answersReleased, scoreSummary, statusMessage, totalQuestions, answersFound, questions
    }

    init(title: String, description: String?, sourceUrl: String, extractedAt: String = RecallDate.nowISO(),
         junkAttemptSubmitted: Bool = false, answersReleased: Bool = false, scoreSummary: String? = nil,
         statusMessage: String = "", totalQuestions: Int = 0, answersFound: Int = 0, questions: [RecallQuestion]) {
        self.title = title
        self.description = description
        self.sourceUrl = sourceUrl
        self.extractedAt = extractedAt
        self.junkAttemptSubmitted = junkAttemptSubmitted
        self.answersReleased = answersReleased
        self.scoreSummary = scoreSummary
        self.statusMessage = statusMessage
        self.totalQuestions = totalQuestions
        self.answersFound = answersFound
        self.questions = questions
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(String.self, forKey: .id)) ?? UUID().uuidString
        title = (try? c.decode(String.self, forKey: .title)) ?? "Untitled form"
        description = try? c.decodeIfPresent(String.self, forKey: .description)
        sourceUrl = (try? c.decode(String.self, forKey: .sourceUrl)) ?? ""
        extractedAt = (try? c.decode(String.self, forKey: .extractedAt)) ?? RecallDate.nowISO()
        junkAttemptSubmitted = (try? c.decode(Bool.self, forKey: .junkAttemptSubmitted)) ?? false
        answersReleased = (try? c.decode(Bool.self, forKey: .answersReleased)) ?? false
        scoreSummary = try? c.decodeIfPresent(String.self, forKey: .scoreSummary)
        statusMessage = (try? c.decode(String.self, forKey: .statusMessage)) ?? ""
        totalQuestions = (try? c.decode(Int.self, forKey: .totalQuestions)) ?? 0
        answersFound = (try? c.decode(Int.self, forKey: .answersFound)) ?? 0
        questions = (try? c.decode([RecallQuestion].self, forKey: .questions)) ?? []
        if totalQuestions == 0 { totalQuestions = questions.count }
        if answersFound == 0 { answersFound = questions.filter { $0.isGradable }.count }
    }
}

// MARK: - Library record (a form plus its practice history)

struct ExamRecord: Codable, Identifiable, Hashable {
    var id: String = UUID().uuidString
    var form: RecallForm
    var addedAt: Double = Date().timeIntervalSince1970
    var bestScorePct: Int? = nil
    var attemptCount: Int = 0
    var lastResumeIndex: Int = 0
    var missedIndices: [Int] = []
    var lastAttemptAt: Double? = nil
    var hosted: Bool = false

    var title: String { form.title }
    var totalQuestions: Int { form.questions.count }
    var answersFound: Int { form.questions.filter { $0.isGradable }.count }
    var missingAnswers: Int { max(0, totalQuestions - answersFound) }
}

// MARK: - Quiz session

struct QuizItem: Identifiable, Hashable {
    var id: String { question.id }
    var question: RecallQuestion
    var displayChoices: [String]
    var selections: [String] = []
    var textAnswer: String = ""
    var checked: Bool = false
    var isCorrect: Bool? = nil
    var isGradable: Bool = false
}

enum QuizPhase {
    case setup, running, summary
}

struct QuizSession {
    var examId: String = ""
    var title: String = ""
    var items: [QuizItem] = []
    var currentIndex: Int = 0
    var startedAt: Double = 0
    var finishedAt: Double = 0
    var phase: QuizPhase = .setup

    var current: QuizItem? { items.indices.contains(currentIndex) ? items[currentIndex] : nil }
    var correctCount: Int { items.filter { $0.checked && $0.isCorrect == true }.count }
    var wrongCount: Int { items.filter { $0.checked && $0.isGradable && $0.isCorrect == false }.count }
    var gradableCount: Int { items.filter { $0.isGradable }.count }
    var answeredCount: Int { items.filter { $0.checked }.count }
    var scorePct: Int {
        let graded = items.filter { $0.checked && $0.isGradable }
        guard !graded.isEmpty else { return 0 }
        return Int((Double(graded.filter { $0.isCorrect == true }.count) / Double(graded.count) * 100).rounded())
    }
    var elapsedSeconds: Int {
        guard finishedAt > startedAt else { return 0 }
        return max(1, Int(finishedAt - startedAt))
    }
    var missedItems: [QuizItem] { items.filter { $0.checked && $0.isGradable && $0.isCorrect == false } }
}

// MARK: - Helpers

enum Plural {
    static func questions(_ n: Int) -> String { "\(n) question\(n == 1 ? "" : "s")" }
    static func attempts(_ n: Int) -> String { "\(n) attempt\(n == 1 ? "" : "s")" }
}

enum RecallDate {
    static func nowISO() -> String {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f.string(from: Date())
    }

    static func shortLabel(_ epoch: Double) -> String {
        let d = Date(timeIntervalSince1970: epoch)
        let f = DateFormatter()
        f.locale = Locale(identifier: "en")
        f.dateFormat = "d MMM"
        return f.string(from: d)
    }

    static func relativeLabel(_ epoch: Double?) -> String {
        guard let epoch else { return "" }
        let seconds = Date().timeIntervalSince1970 - epoch
        let days = Int(seconds / 86_400)
        if days <= 0 { return "today" }
        if days == 1 { return "yesterday" }
        if days < 7 { return "\(days) days ago" }
        if days < 30 { return "last week" }
        return shortLabel(epoch)
    }

    static func clock(_ seconds: Int) -> String {
        String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
}
