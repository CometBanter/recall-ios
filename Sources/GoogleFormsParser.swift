import Foundation

struct FormMeta: Codable, Hashable {
    var actionURL: String
    var fbzx: String?
    var fvv: String?
    var pageHistory: String?
    var publishedId: String?
    var scoreShownAfterSubmit: Bool
}

struct ParsedFormPage {
    var form: RecallForm
    var meta: FormMeta
}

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
        let patterns = ["/forms/d/e/([A-Za-z0-9_-]{10,})", "/forms/d/([A-Za-z0-9_-]{10,})"]
        for p in patterns {
            guard let range = url.range(of: p, options: .regularExpression) else { continue }
            let match = String(url[range])
            if let last = match.components(separatedBy: "/").last, last.count > 8, last != "viewform" {
                return last
            }
        }
        return nil
    }

    static func normalizeURL(_ raw: String) -> String? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        if !text.lowercased().hasPrefix("http") { text = "https://" + text }
        guard let id = formId(from: text) else { return nil }
        if text.contains("/forms/d/e/") { return "https://docs.google.com/forms/d/e/\(id)/viewform" }
        return "https://docs.google.com/forms/d/\(id)/viewform"
    }

    static func fetchPage(url: String) async throws -> ParsedFormPage {
        guard let normalized = normalizeURL(url) else { throw ParseError.badURL }
        var request = URLRequest(url: URL(string: normalized)!)
        request.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 30
        let (data, _) = try await URLSession.shared.data(for: request)
        guard let html = String(data: data, encoding: .utf8) else { throw ParseError.badResponse }
        return try parse(html: html, url: normalized)
    }

    static func fetchStructure(url: String) async throws -> RecallForm {
        try await fetchPage(url: url).form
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

    // MARK: parsing

    static func parse(html: String, url: String) throws -> ParsedFormPage {
        guard let jsonStart = html.range(of: "FB_PUBLIC_LOAD_DATA_")?.upperBound,
              let eq = html[jsonStart...].firstIndex(of: "="),
              let open = html[html.index(after: eq)...].firstIndex(of: "[") else {
            throw ParseError.noData
        }
        let jsonText = extractBalancedArray(String(html[open...]))
        guard let jsonData = jsonText.data(using: .utf8),
              let root = try? JSONSerialization.jsonObject(with: jsonData) as? [Any],
              root.count > 1, let form = root[1] as? [Any] else {
            throw ParseError.noData
        }

        let title = firstMatch(in: html, pattern: "<meta property=\"og:title\" content=\"([^\"]*)\"")
            ?? firstMatch(in: html, pattern: "<title>([^<]*)</title>")
            ?? "Google Form"
        var description: String? = nil
        if let d = form.first as? String, !d.isEmpty { description = d }

        // Questions live at form[1] as an array of item arrays.
        var items: [Any] = []
        if form.count > 1, let direct = form[1] as? [Any] {
            items = direct
        } else {
            for element in form {
                if let arr = element as? [Any], arr.count > 3, arr[1] is String, arr[3] is NSNumber {
                    items.append(arr)
                }
            }
        }

        var questions: [RecallQuestion] = []
        for item in items {
            guard let arr = item as? [Any], arr.count >= 5,
                  let qTitle = arr[1] as? String, !qTitle.isEmpty else { continue }
            let qDesc = arr[2] as? String
            let typeId = (arr[3] as? NSNumber)?.intValue ?? 0
            guard let fields = arr[4] as? [Any], let field = fields.first as? [Any],
                  field.count > 0 else { continue }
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

        let action = firstMatch(in: html, pattern: "<form[^>]*action=\"([^\"]+)\"")
            ?? "https://docs.google.com/forms/d/e/\(formId(from: url) ?? "")/formResponse"
        let publishedId = firstMatch(in: action, pattern: "/forms/d/e/([A-Za-z0-9_-]+)/formResponse")
        let meta = FormMeta(
            actionURL: action.replacingOccurrences(of: "&amp;", with: "&"),
            fbzx: hiddenValue(in: html, name: "fbzx"),
            fvv: hiddenValue(in: html, name: "fvv") ?? "1",
            pageHistory: hiddenValue(in: html, name: "pageHistory") ?? "0",
            publishedId: publishedId,
            scoreShownAfterSubmit: html.lowercased().contains("your score")
                || html.lowercased().contains("view score")
        )

        let recallForm = RecallForm(
            title: title,
            description: description,
            sourceUrl: url,
            statusMessage: "Read \(questions.count) questions from the form.",
            totalQuestions: questions.count,
            answersFound: 0,
            questions: questions
        )
        return ParsedFormPage(form: recallForm, meta: meta)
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

    static func safety(html: String) -> SafetyReport {
        let lower = html.lowercased()
        let collectsEmail = lower.contains("\"collectemail\":true") || lower.contains("collect email addresses")
        let needsSignIn = lower.contains("\"requireslogin\":true") || lower.contains("sign in to continue")
        return SafetyReport(
            noSignIn: !needsSignIn,
            noEmailCollection: !collectsEmail,
            allowsMultiple: true,
            showsAnswers: true,
            noNameField: true
        )
    }

    // MARK: helpers

    static func firstMatch(in text: String, pattern: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = regex.firstMatch(in: text, options: [], range: range),
              match.numberOfRanges > 1,
              let r = Range(match.range(at: 1), in: text) else { return nil }
        return String(text[r])
    }

    static func hiddenValue(in html: String, name: String) -> String? {
        firstMatch(in: html, pattern: "name=\"\(name)\"[^>]*value=\"([^\"]*)\"")
            ?? firstMatch(in: html, pattern: "value=\"([^\"]*)\"[^>]*name=\"\(name)\"")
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
