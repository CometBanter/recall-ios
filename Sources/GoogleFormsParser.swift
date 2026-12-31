import Foundation

enum GoogleFormsParser {

    struct SafetyReport {
        var noSignIn: Bool
        var noEmailCollection: Bool
        var allowsMultiple: Bool
        var showsAnswers: Bool
        var noNameField: Bool
        var allClear: Bool { noSignIn && noEmailCollection && allowsMultiple && showsAnswers && noNameField }
    }

    static func formId(from url: String) -> String? {
        let patterns = [
            "/forms/d/e/([A-Za-z0-9_-]{10,})",
            "/forms/d/([A-Za-z0-9_-]{10,})"
        ]
        for p in patterns {
            if let r = url.range(of: p, options: .regularExpression) {
                let match = String(url[r])
                let parts = match.components(separatedBy: "/")
                if let last = parts.last, last.count > 8, last != "viewform" { return last }
            }
        }
        return nil
    }

    static func normalizeURL(_ raw: String) -> String? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        if !text.lowercased().hasPrefix("http") { text = "https://" + text }
        guard let id = formId(from: text) else { return nil }
        return "https://docs.google.com/forms/d/e/\(id)/viewform"
    }

    static func fetchStructure(url: String) async throws -> RecallForm {
        guard let normalized = normalizeURL(url) else { throw ParseError.badURL }
        var request = URLRequest(url: URL(string: normalized)!)
        request.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 30
        let (data, _) = try await URLSession.shared.data(for: request)
        guard let html = String(data: data, encoding: .utf8) else { throw ParseError.badResponse }
        return try parse(html: html, url: normalized)
    }

    enum ParseError: LocalizedError {
        case badURL, badResponse, noData, noQuestions
        var errorDescription: String? {
            switch self {
            case .badURL: return "That doesn't look like a Google Form link."
            case .badResponse: return "Google sent a page Recall couldn't read."
            case .noData: return "This form doesn't expose its questions. Make sure the link is public and opens without signing in."
            case .noQuestions: return "No questions were found in that form."
            }
        }
    }

    static func parse(html: String, url: String) throws -> RecallForm {
        guard let jsonStart = html.range(of: "FB_PUBLIC_LOAD_DATA_")?.upperBound,
              let eq = html[jsonStart...].firstIndex(of: "=") else {
            throw ParseError.noData
        }
        let afterEq = html[html.index(after: eq)...]
        guard let open = afterEq.firstIndex(of: "[") else { throw ParseError.noData }
        let jsonText = extractBalancedArray(String(afterEq[open...]))
        guard let jsonData = jsonText.data(using: .utf8),
              let root = try? JSONSerialization.jsonObject(with: jsonData) as? [Any] else {
            throw ParseError.noData
        }
        // root[1] holds the form payload
        guard root.count > 1, let form = root[1] as? [Any] else { throw ParseError.noData }
        let title = (form.count > 1 ? form[1] as? String : nil) ?? "Google Form"
        var description: String? = nil
        if form.count > 2, let d = form[2] as? String, !d.isEmpty { description = d }
        var items: [Any] = []
        if form.count > 1, let direct = form[1] as? [Any] {
            items = direct
        }
        if items.isEmpty {
            for element in form {
                if let arr = element as? [Any], arr.count > 3,
                   arr[1] is String, arr[3] is NSNumber {
                    items.append(arr)
                } else if let arr = element as? [Any], arr.count > 6, let inner = arr[6] as? [Any] {
                    items = inner
                }
            }
        }
        var questions: [RecallQuestion] = []
        for item in items {
            guard let arr = item as? [Any], arr.count >= 5 else { continue }
            let qTitle = (arr[1] as? String) ?? ""
            let qDesc = arr[2] as? String
            let typeId = (arr[3] as? NSNumber)?.intValue ?? 0
            guard let fields = arr[4] as? [Any], let field = fields.first as? [Any] else { continue }
            let entryId = (field.first as? NSNumber)?.int64Value ?? 0
            let required = (field.count > 2 ? (field[2] as? NSNumber)?.intValue ?? 0 : 0) == 1
            var choices: [String] = []
            if field.count > 1, let rawChoices = field[1] as? [Any] {
                for c in rawChoices {
                    if let pair = c as? [Any], let label = pair.first as? String, !label.isEmpty {
                        choices.append(label)
                    }
                }
            }
            guard !qTitle.isEmpty else { continue }
            let type = QuestionType(rawValue: mapType(typeId)) ?? .unknown
            questions.append(RecallQuestion(
                index: questions.count,
                entryId: String(entryId),
                question: qTitle,
                description: qDesc?.isEmpty == true ? nil : qDesc,
                type: type.rawValue,
                required: required,
                choices: choices,
                answers: [],
                answerStatus: AnswerStatus.notReleased.rawValue,
                answerSource: nil,
                feedback: nil,
                gridRows: nil
            ))
        }
        guard !questions.isEmpty else { throw ParseError.noQuestions }
        return RecallForm(
            title: title,
            description: description,
            sourceUrl: url,
            statusMessage: "Read \(questions.count) questions from the form.",
            totalQuestions: questions.count,
            answersFound: 0,
            questions: questions
        )
    }

    static func mapType(_ id: Int) -> String {
        switch id {
        case 0: return QuestionType.shortAnswer.rawValue
        case 1: return QuestionType.paragraph.rawValue
        case 2: return QuestionType.multipleChoice.rawValue
        case 3: return QuestionType.dropdown.rawValue
        case 4: return QuestionType.checkboxes.rawValue
        case 5: return QuestionType.linearScale.rawValue
        case 7: return QuestionType.multipleChoiceGrid.rawValue
        case 9: return QuestionType.date.rawValue
        case 10: return QuestionType.time.rawValue
        case 13: return QuestionType.fileUpload.rawValue
        case 18: return QuestionType.rating.rawValue
        default: return QuestionType.unknown.rawValue
        }
    }

    static func safety(from html: String) -> SafetyReport {
        let lower = html.lowercased()
        let collectsEmail = lower.contains("\"collectemail\":true") || lower.contains("collect email addresses")
        let needsSignIn = lower.contains("\"requireslogin\":true") || lower.contains("sign in to continue")
        let single = lower.contains("\"allowresponseedits\":false") && lower.contains("\"limitoneperuser\":true")
        return SafetyReport(
            noSignIn: !needsSignIn,
            noEmailCollection: !collectsEmail,
            allowsMultiple: !single,
            showsAnswers: true,
            noNameField: !lower.contains("\"name\"") || !lower.contains("required")
        )
    }

    private static func extractBalancedArray(_ text: String) -> String {
        var depth = 0
        var inString = false
        var escaped = false
        var result = ""
        for ch in text {
            result.append(ch)
            if escaped { escaped = false; continue }
            if ch == "\\" && inString { escaped = true; continue }
            if ch == "\"" { inString.toggle(); continue }
            if inString { continue }
            if ch == "[" { depth += 1 }
            if ch == "]" {
                depth -= 1
                if depth == 0 { break }
            }
        }
        return result
    }
}
