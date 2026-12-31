import Foundation

/// Learns a form's answers the way the Android app does: one deliberately wrong attempt,
/// submitted as a guest, then read the correct answers off the results page.
enum GoogleFormsLearner {

    struct Result {
        var form: RecallForm
        var submitted: Bool
        var answersReleased: Bool
        var scoreSummary: String?
        var rawScorePage: String?
    }

    enum LearnError: LocalizedError {
        case nothingToAnswer
        case submissionRejected(String)
        case noScorePage
        case noAnswersFound

        var errorDescription: String? {
            switch self {
            case .nothingToAnswer: return "This form has no answerable questions."
            case .submissionRejected(let why): return "Google rejected the attempt: \(why)"
            case .noScorePage: return "The form didn't show a results page. It may need a sign-in or a verified email."
            case .noAnswersFound: return "The results page didn't show the correct answers. Add your answer key instead."
            }
        }
    }

    // MARK: public

    static func learn(form: RecallForm, meta: FormMeta) async throws -> Result {
        guard !form.questions.isEmpty else { throw LearnError.nothingToAnswer }

        var request = URLRequest(url: URL(string: meta.actionURL)!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 45

        var pairs: [String] = []
        for q in form.questions {
            let junk: String
            if q.choices.count > 1 {
                junk = q.choices.last ?? q.choices.first ?? "x"
            } else {
                junk = "x"
            }
            pairs.append("entry.\(q.entryId)=\(percentEncode(junk))")
        }
        pairs.append("fvv=\(meta.fvv ?? "1")")
        pairs.append("pageHistory=\(meta.pageHistory ?? "0")")
        if let fbzx = meta.fbzx { pairs.append("fbzx=\(percentEncode(fbzx))") }
        request.httpBody = Data(pairs.joined(separator: "&").utf8)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let html = String(data: data, encoding: .utf8) else {
            throw LearnError.noScorePage
        }
        let finalURL = (response as? HTTPURLResponse)?.url?.absoluteString ?? meta.actionURL

        // Case 1: we already landed on the score page.
        var scoreHTML = html
        var scoreURL = finalURL
        if !finalURL.lowercased().contains("viewscore") {
            // Case 2: the confirmation page links to the score page.
            if let link = GoogleFormsParser.firstMatch(in: html, pattern: "(https://docs\\.google\\.com/forms/[^\"'<> ]*viewscore[^\"'<> ]*)") {
                let cleaned = link.replacingOccurrences(of: "&amp;", with: "&")
                var scoreRequest = URLRequest(url: URL(string: cleaned)!)
                scoreRequest.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1", forHTTPHeaderField: "User-Agent")
                let (scoreData, _) = try await URLSession.shared.data(for: scoreRequest)
                scoreHTML = String(data: scoreData, encoding: .utf8) ?? ""
                scoreURL = cleaned
            } else {
                throw LearnError.noScorePage
            }
        }

        let parsed = parseScorePage(scoreHTML, questions: form.questions)
        var updated = form
        var found = 0
        for (i, answers) in parsed.answers {
            guard updated.questions.indices.contains(i) else { continue }
            if !answers.isEmpty {
                updated.questions[i].answers = answers
                updated.questions[i].answerStatus = AnswerStatus.found.rawValue
                updated.questions[i].answerSource = "learned"
                found += 1
            }
        }
        updated.answersFound = found
        updated.junkAttemptSubmitted = true
        updated.answersReleased = parsed.answers.count > 0
        updated.scoreSummary = parsed.summary
        updated.statusMessage = found == updated.questions.count
            ? "All \(found) answers ready for offline practice."
            : "\(found) of \(updated.questions.count) questions have answers saved."

        if found == 0 {
            return Result(form: updated, submitted: true, answersReleased: false,
                          scoreSummary: parsed.summary, rawScorePage: scoreHTML)
        }
        _ = scoreURL
        return Result(form: updated, submitted: true, answersReleased: true,
                      scoreSummary: parsed.summary, rawScorePage: scoreHTML)
    }

    // MARK: score page parsing

    struct ScoreParse {
        var answers: [Int: [String]]
        var summary: String?
    }

    static func parseScorePage(_ html: String, questions: [RecallQuestion]) -> ScoreParse {
        var result: [Int: [String]] = [:]
        let summary = GoogleFormsParser.firstMatch(in: html, pattern: "([0-9.]+\\s*/\\s*[0-9.]+\\s*(points|pts))")
            ?? GoogleFormsParser.firstMatch(in: html, pattern: "Score:?\\s*([0-9.]+\\s*/\\s*[0-9.]+)")

        // Strategy A: structured blocks keyed by item id.
        for (i, q) in questions.enumerated() {
            let itemId = itemIdFor(question: q, html: html)
            guard let itemId else { continue }
            let block = blockFor(itemId: itemId, html: html)
            guard let block else { continue }
            let answers = correctAnswers(in: block, choices: q.choices)
            if !answers.isEmpty { result[i] = answers }
        }

        // Strategy B: text walk, for pages without per-item ids.
        if result.isEmpty {
            let text = plainText(html)
            let lines = text.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            for (i, q) in questions.enumerated() {
                let key = normalize(q.question)
                let keyPrefix = String(key.prefix(min(40, key.count)))
                guard let start = lines.firstIndex(where: { normalize($0).hasPrefix(keyPrefix) }) else { continue }
                var answers: [String] = []
                var j = start + 1
                while j < lines.count {
                    let line = lines[j]
                    if normalize(line).hasPrefix("correct answer") {
                        let inline = line.components(separatedBy: ":").dropFirst().joined(separator: ":").trimmingCharacters(in: .whitespaces)
                        if !inline.isEmpty { answers.append(inline) }
                        var k = j + 1
                        while k < lines.count {
                            let next = lines[k]
                            if normalize(next).hasPrefix("correct answer") || normalize(next).hasPrefix("your answer") || next.hasPrefix("Question") {
                                break
                            }
                            if !answers.contains(next) { answers.append(next) }
                            k += 1
                            if answers.count >= 6 { break }
                        }
                        break
                    }
                    if normalize(line).hasPrefix("question ") { break }
                    j += 1
                }
                if !answers.isEmpty { result[i] = filterToChoices(answers, choices: q.choices) }
            }
        }

        return ScoreParse(answers: result, summary: summary)
    }

    private static func itemIdFor(question: RecallQuestion, html: String) -> String? {
        // The entry id usually appears in the score page next to the question; fall back to the index marker.
        if html.contains("data-item-id=\"\(question.entryId)\"") { return question.entryId }
        return nil
    }

    private static func blockFor(itemId: String, html: String) -> String? {
        guard let range = html.range(of: "data-item-id=\"\(itemId)\"") else { return nil }
        let tail = String(html[range.lowerBound...])
        let limit = min(tail.count, 12_000)
        return String(tail.prefix(limit))
    }

    private static func correctAnswers(in block: String, choices: [String]) -> [String] {
        // 1) elements whose class names mention a correct answer
        var found: [String] = []
        let patterns = [
            "class=\"[^\"]*[Cc]orrect[^>]*>([^<]{1,200})<",
            "aria-label=\"Correct answer[^\"]*\"[^>]*>([^<]{1,200})<",
            ">Correct answer:?\\s*([^<]{1,200})<"
        ]
        for p in patterns {
            if let value = GoogleFormsParser.firstMatch(in: block, pattern: p) {
                let cleaned = decodeEntities(value).trimmingCharacters(in: .whitespacesAndNewlines)
                if !cleaned.isEmpty { found.append(cleaned) }
            }
        }
        // 2) any listed choice that appears after a "Correct answer" marker
        if found.isEmpty, let markerRange = block.range(of: "Correct answer", options: [.caseInsensitive]) {
            let tail = String(block[markerRange.upperBound...])
            let text = plainText(String(tail.prefix(1200)))
            for choice in choices where text.localizedCaseInsensitiveContains(choice) {
                found.append(choice)
            }
            if found.isEmpty {
                let firstLine = text.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
                    .first { !$0.isEmpty && !$0.lowercased().hasPrefix("correct") }
                if let firstLine { found.append(firstLine) }
            }
        }
        return filterToChoices(found, choices: choices)
    }

    private static func filterToChoices(_ answers: [String], choices: [String]) -> [String] {
        guard !choices.isEmpty else { return answers }
        let normalizedChoices = choices.map { normalize($0) }
        var kept: [String] = []
        for answer in answers {
            let n = normalize(answer)
            if let idx = normalizedChoices.firstIndex(where: { n == $0 || n.hasPrefix($0) || $0.hasPrefix(n) }) {
                let choice = choices[idx]
                if !kept.contains(choice) { kept.append(choice) }
            }
        }
        return kept
    }

    private static func plainText(_ html: String) -> String {
        var text = html
        text = text.replacingOccurrences(of: "<script[^>]*>[\\s\\S]*?</script>", with: " ", options: .regularExpression)
        text = text.replacingOccurrences(of: "<style[^>]*>[\\s\\S]*?</style>", with: " ", options: .regularExpression)
        text = text.replacingOccurrences(of: "<br\\s*/?>", with: "\n", options: .regularExpression)
        text = text.replacingOccurrences(of: "</(div|p|li|tr|h[1-6])>", with: "\n", options: .regularExpression)
        text = text.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
        text = decodeEntities(text)
        text = text.replacingOccurrences(of: "[ \\t]+", with: " ", options: .regularExpression)
        return text
    }

    private static func decodeEntities(_ text: String) -> String {
        var out = text
        let map = ["&amp;": "&", "&lt;": "<", "&gt;": ">", "&quot;": "\"", "&#39;": "'", "&nbsp;": " ", "&rsquo;": "'", "&lsquo;": "'", "&ldquo;": "\"", "&rdquo;": "\""]
        for (k, v) in map { out = out.replacingOccurrences(of: k, with: v) }
        return out
    }

    private static func normalize(_ value: String) -> String {
        value.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .lowercased()
    }

    private static func percentEncode(_ value: String) -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        return value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
    }
}
