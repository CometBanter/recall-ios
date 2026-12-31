import Foundation

enum QuizEngine {

    static func normalize(_ value: String) -> String {
        value.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .lowercased()
    }

    static func evaluate(_ item: QuizItem) -> Bool? {
        guard item.isGradable else { return nil }
        let expected = Set(item.question.answers.map(normalize).filter { !$0.isEmpty })
        if expected.isEmpty { return nil }
        if item.question.isChoiceBased {
            let picked = Set(item.selections.map(normalize).filter { !$0.isEmpty })
            return picked == expected
        }
        let typed = normalize(item.textAnswer)
        if typed.isEmpty { return false }
        return expected.contains(typed)
    }

    static func hasInput(_ item: QuizItem) -> Bool {
        item.question.isChoiceBased ? !item.selections.isEmpty : !item.textAnswer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    static func answerText(for question: RecallQuestion) -> String {
        if question.answers.isEmpty { return "No answer saved yet" }
        return question.answers.joined(separator: " · ")
    }

    /// Parses a Recall JSON payload (either a full extracted form or a bare question list).
    static func parseForm(from data: Data) throws -> RecallForm {
        let decoder = JSONDecoder()
        if let form = try? decoder.decode(RecallForm.self, from: data) {
            return normalizeIndices(form)
        }
        // Bare array of questions
        if let questions = try? decoder.decode([RecallQuestion].self, from: data) {
            return normalizeIndices(RecallForm(title: "Imported quiz", description: nil, sourceUrl: "",
                              statusMessage: "", totalQuestions: questions.count,
                              answersFound: questions.filter { $0.isGradable }.count, questions: questions))
        }
        // Loose shape: {title, questions:[{question, choices, answers, type}]}
        if let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let rawQuestions = root["questions"] as? [[String: Any]] {
            var questions: [RecallQuestion] = []
            for (i, raw) in rawQuestions.enumerated() {
                let title = (raw["question"] as? String) ?? (raw["title"] as? String) ?? "Question \(i + 1)"
                let choices = (raw["choices"] as? [String]) ?? []
                let answers = (raw["answers"] as? [String]) ?? []
                let type = (raw["type"] as? String) ?? (choices.isEmpty ? "short_answer" : "multiple_choice")
                questions.append(RecallQuestion(index: i, entryId: (raw["entryId"] as? String) ?? "entry.\(i)",
                                                question: title, description: raw["description"] as? String,
                                                type: type, required: (raw["required"] as? Bool) ?? true,
                                                choices: choices, answers: answers,
                                                answerStatus: answers.isEmpty ? "not_released" : "found",
                                                answerSource: answers.isEmpty ? nil : "imported",
                                                feedback: nil, gridRows: nil))
            }
            return normalizeIndices(RecallForm(title: (root["title"] as? String) ?? "Imported quiz",
                              description: root["description"] as? String,
                              sourceUrl: (root["sourceUrl"] as? String) ?? "",
                              statusMessage: "", totalQuestions: questions.count,
                              answersFound: questions.filter { $0.isGradable }.count, questions: questions))
        }
        throw ImportError.unsupportedJSON
    }

    /// Android writes question indices 1..N and entry ids prefixed with "entry.".
    /// iOS works with 0-based indices and bare entry ids, so a file from the Android app
    /// imports with the same answers and the right numbering.
    static func normalizeIndices(_ form: RecallForm) -> RecallForm {
        var f = form
        let oneBased = !f.questions.isEmpty && f.questions.allSatisfy { $0.index >= 1 }
        for i in f.questions.indices {
            if oneBased { f.questions[i].index = max(0, f.questions[i].index - 1) }
            if f.questions[i].entryId.hasPrefix("entry.") {
                f.questions[i].entryId = String(f.questions[i].entryId.dropFirst("entry.".count))
            }
        }
        // Android's extractor sometimes stores extra page text as an "answer". For a
        // choice question, keep only answers that are actually one of the choices,
        // otherwise the question can never be marked right.
        for i in f.questions.indices {
            let q = f.questions[i]
            guard q.isChoiceBased, !q.choices.isEmpty, !q.answers.isEmpty else { continue }
            let matched = q.answers.filter { answer in
                q.choices.contains { $0.compare(answer, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame }
            }
            if !matched.isEmpty { f.questions[i].answers = matched }
        }
        f.totalQuestions = f.questions.count
        f.answersFound = f.questions.filter { $0.isGradable }.count
        return f
    }

    enum ImportError: LocalizedError {
        case unsupportedJSON
        case noQuestions

        var errorDescription: String? {
            switch self {
            case .unsupportedJSON: return "That JSON isn't a Recall quiz. It needs a questions list with answers."
            case .noQuestions: return "No questions were found in that form."
            }
        }
    }
}
