import Foundation

/// Learns a form's answers the way the Android app does: one deliberately wrong attempt,
/// submitted as a guest, then read the correct answers off the results page.
/// The parsing follows the same strategies as the Android GoogleFormsScoreParser.
enum GoogleFormsLearner {

    struct Result {
        var form: RecallForm
        var submitted: Bool
        var answersReleased: Bool
        var scoreSummary: String?
        var rawScorePage: String?
        var note: String?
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

    private static let userAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1"

    // MARK: - submit + read

    static func learn(form: RecallForm, meta: FormMeta) async throws -> Result {
        guard !form.questions.isEmpty else { throw LearnError.nothingToAnswer }

        var request = URLRequest(url: URL(string: meta.actionURL)!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 45

        var pairs: [String] = []
        var junkAnswers: [Int: String] = [:]
        for (i, q) in form.questions.enumerated() {
            let junk = q.choices.count > 1 ? (q.choices.last ?? "x") : "x"
            junkAnswers[i] = junk
            pairs.append("entry.\(q.entryId)=\(percentEncode(junk))")
        }
        pairs.append("fvv=\(meta.fvv ?? "1")")
        pairs.append("pageHistory=\(meta.pageHistory ?? "0")")
        if let fbzx = meta.fbzx { pairs.append("fbzx=\(percentEncode(fbzx))") }
        request.httpBody = Data(pairs.joined(separator: "&").utf8)

        let (data, response) = try await URLSession.shared.data(for: request)
        let html = String(data: data, encoding: .utf8) ?? ""
        let finalURL = (response as? HTTPURLResponse)?.url?.absoluteString ?? meta.actionURL

        if finalURL.lowercased().contains("accounts.google.com") {
            throw LearnError.submissionRejected("it redirected to Google sign-in. Use a form that doesn't need an account.")
        }

        var scoreHTML = html
        if !finalURL.lowercased().contains("viewscore") {
            guard let scoreURL = viewScoreURL(in: html, baseURL: finalURL) else {
                let reason = rejectionReason(in: html)
                throw LearnError.submissionRejected(reason)
            }
            var scoreRequest = URLRequest(url: URL(string: scoreURL)!)
            scoreRequest.setValue(userAgent, forHTTPHeaderField: "User-Agent")
            let (scoreData, _) = try await URLSession.shared.data(for: scoreRequest)
            scoreHTML = String(data: scoreData, encoding: .utf8) ?? ""
        }

        let parsed = parseScorePage(scoreHTML, questions: form.questions, junkAnswers: junkAnswers)
        var updated = form
        var found = 0
        for (i, answers) in parsed.answers {
            guard updated.questions.indices.contains(i), !answers.isEmpty else { continue }
            updated.questions[i].answers = answers
            updated.questions[i].answerStatus = AnswerStatus.found.rawValue
            updated.questions[i].answerSource = "learned"
            found += 1
        }
        updated.answersFound = found
        updated.junkAttemptSubmitted = true
        updated.answersReleased = found > 0
        updated.scoreSummary = parsed.summary
        updated.statusMessage = found == updated.questions.count
            ? "All \(found) answers ready for offline practice."
            : "\(found) of \(updated.questions.count) questions have answers saved."

        var note: String? = nil
        if found == 0 {
            if parsed.blockCount == 0 {
                note = "Google accepted the attempt, but its results page had no question list, so there was nothing to read. This form doesn't release answers to guests. Add the answer key instead."
            } else if parsed.matchedCount < form.questions.count {
                note = "Google showed \(parsed.blockCount) question blocks and \(parsed.matchedCount) of your \(form.questions.count) questions matched them, but none printed a correct answer. The form may have changed since you added it, so re-add it, or fill the answer key."
            } else {
                note = "Google's results page printed no \"Correct answer\" section for this form. It's graded but not released to guests. Add the answer key instead."
            }
        } else if found < form.questions.count {
            note = "Learned \(found) of \(form.questions.count). Google didn't print answers for the rest, so tap a question to fill it in."
        }

        return Result(form: updated, submitted: true, answersReleased: found > 0,
                      scoreSummary: parsed.summary, rawScorePage: scoreHTML,
                      note: note)
    }

    // MARK: - confirmation page

    static func viewScoreURL(in html: String, baseURL: String) -> String? {
        let unescaped = unescapeUrl(html)
        let patterns = [
            "(?:href|data-href)\\s*=\\s*[\"']([^\"']*viewscore\\?[^\"']*)[\"']",
            "https://docs\\.google\\.com/forms/[^\"'\\s<>\\\\]*viewscore\\?[^\"'\\s<>\\\\]+",
            "/forms/d/[^\"'\\s<>\\\\]+/viewscore\\?[^\"'\\s<>\\\\]+"
        ]
        for pattern in patterns {
            if let raw = GoogleFormsParser.firstMatch(in: pattern.contains("href") ? html : unescaped, pattern: pattern) {
                let cleaned = unescapeUrl(raw)
                if cleaned.hasPrefix("http") { return cleaned }
                if cleaned.hasPrefix("/") { return "https://docs.google.com" + cleaned }
                return cleaned
            }
        }
        return nil
    }

    static func rejectionReason(in html: String) -> String {
        let lower = html.lowercased()
        if lower.contains("recaptcha") || lower.contains("captcha") {
            return "the form needs a captcha. Open it once in a browser and use your answer key instead."
        }
        if lower.contains("already responded") || lower.contains("one response") {
            return "the form only accepts one response and needs a signed-in account."
        }
        if lower.contains("required question") || lower.contains("this is a required question") {
            return "a required question was rejected. Some question types can't be answered automatically."
        }
        if lower.contains("your response has been recorded") || lower.contains("submit another response") {
            return "it was recorded, but this form doesn't release the answers. Add your answer key instead."
        }
        return "the response wasn't accepted. The form may need a sign-in or collect email addresses."
    }

    // MARK: - score page

    struct ScoreParse {
        var answers: [Int: [String]]
        var summary: String?
        var blockCount: Int = 0
        var matchedCount: Int = 0
    }

    static func parseScorePage(_ html: String, questions: [RecallQuestion], junkAnswers: [Int: String] = [:]) -> ScoreParse {
        let stripped = stripScripts(html)
        let summary = scoreSummary(in: stripped)
        let blocks = questionBlocks(stripped)
        var answers: [Int: [String]] = [:]
        let matched = matchBlocks(blocks, to: questions)
        for (i, q) in questions.enumerated() {
            guard let block = matched[i] else { continue }
            let text = String(block)
            if let found = correctAnswers(lines: readableLines(text), block: text, question: q, junk: junkAnswers[i]), !found.isEmpty {
                answers[i] = found
            }
        }
        return ScoreParse(answers: answers, summary: summary, blockCount: blocks.count, matchedCount: matched.count)
    }

    private static func scoreSummary(in html: String) -> String? {
        if let value = GoogleFormsParser.firstMatch(in: html, pattern: "(?:Total points|Score)[^0-9]{0,24}([0-9]+(?:\\.[0-9]+)?)\\s*/\\s*([0-9]+(?:\\.[0-9]+)?)") {
            return value
        }
        if let whole = GoogleFormsParser.firstMatch(in: html, pattern: "(?:Total points|Score)[^0-9]{0,24}([0-9]+(?:\\.[0-9]+)?\\s*/\\s*[0-9]+(?:\\.[0-9]+)?)") {
            return whole
        }
        return GoogleFormsParser.firstMatch(in: html, pattern: "aria-label=\"([0-9]+(?:\\.[0-9]+)?\\s*(?:out of|/)\\s*[0-9]+(?:\\.[0-9]+)?)")
    }

    /// Splits the results page into one chunk per question using the page's own list markup,
    /// so a question's text is never used to find its position.
    static func questionBlocks(_ html: String) -> [Substring] {
        for marker in ["class=\"Qr7Oae\"", "role=\"listitem\""] {
            var starts: [String.Index] = []
            var search = html.startIndex
            while let r = html.range(of: marker, options: [.caseInsensitive], range: search..<html.endIndex) {
                starts.append(r.lowerBound)
                search = r.upperBound
            }
            guard starts.count >= 2 else { continue }
            var blocks: [Substring] = []
            for (i, start) in starts.enumerated() {
                let from = html.index(start, offsetBy: -5, limitedBy: html.startIndex) ?? start
                let to = i + 1 < starts.count ? starts[i + 1] : html.endIndex
                if from < to { blocks.append(html[from..<to]) }
            }
            if !blocks.isEmpty { return blocks }
        }
        return []
    }

    /// Pairs each question with the page block that talks about it, by shared words.
    static func matchBlocks(_ blocks: [Substring], to questions: [RecallQuestion]) -> [Int: Substring] {
        let blockWords = blocks.map { significantWords(readableLines(String($0)).joined(separator: " ")) }
        var used = Set<Int>()
        var matched: [Int: Substring] = [:]
        var cursor = 0
        for (i, q) in questions.enumerated() {
            let words = significantWords(q.question + " " + (q.description ?? ""))
            guard !words.isEmpty else { continue }
            var best = -1
            var bestScore = 0.0
            for (bi, bw) in blockWords.enumerated() where !used.contains(bi) {
                let overlap = words.intersection(bw).count
                var score = Double(overlap) / Double(words.count)
                if bi < cursor { score -= 0.15 }
                if score > bestScore { bestScore = score; best = bi }
            }
            if best >= 0, bestScore >= 0.45 {
                used.insert(best)
                matched[i] = blocks[best]
                cursor = best
            }
        }
        return matched
    }

    private static func significantWords(_ text: String) -> Set<String> {
        let stop: Set<String> = ["the", "and", "this", "that", "with", "from", "your", "have", "what", "which", "below", "above", "following", "question", "answer", "answers", "select", "choose", "option", "text", "read", "first", "true", "false", "null"]
        var words = Set<String>()
        for raw in normalize(text).components(separatedBy: CharacterSet.alphanumerics.inverted) where raw.count >= 4 {
            if !stop.contains(raw) { words.insert(raw) }
        }
        return words
    }

    private static func correctAnswers(lines: [String], block: String, question: RecallQuestion, junk: String?) -> [String]? {
        // A "Correct" marker on the attempt itself means the junk answer happened to be right.
        if let junk, !junk.isEmpty, block.contains("aria-label=\"Correct\"") {
            return filterToChoices([junk], choices: question.choices)
        }
        // The results page prints a "Correct answer" heading followed by the right option(s).
        if let section = GoogleFormsParser.firstMatch(in: block, pattern: "Correct answers?</div>([\\s\\S]{0,4000})") {
            let labels = allMatches(in: section, pattern: "aria-label=\"([^\"]+)\"")
            let filtered = filterToChoices(labels, choices: question.choices)
            if !filtered.isEmpty { return filtered }
        }
        var found: [String] = []
        for (i, line) in lines.enumerated() {
            let normalized = normalize(line)
            guard normalized.hasPrefix("correct answer") || normalized.hasPrefix("right answer") else { continue }
            let inline = line.components(separatedBy: ":").dropFirst().joined(separator: ":").trimmingCharacters(in: .whitespaces)
            if !inline.isEmpty { found.append(inline) }
            var j = i + 1
            while j < lines.count {
                let next = normalize(lines[j])
                if next.hasPrefix("correct answer") || next.hasPrefix("your answer") || next.hasPrefix("feedback") { break }
                found.append(lines[j])
                j += 1
                if found.count >= 8 { break }
            }
            break
        }
        if found.isEmpty {
            if let marker = block.range(of: "Correct answer", options: [.caseInsensitive]) {
                let tail = readableLines(String(String(block[marker.upperBound...]).prefix(1500)))
                for line in tail.prefix(6) where !line.isEmpty && !normalize(line).hasPrefix("your answer") {
                    found.append(line)
                }
            }
        }
        return filterToChoices(found, choices: question.choices)
    }

    private static func filterToChoices(_ answers: [String], choices: [String]) -> [String] {
        guard !choices.isEmpty else {
            return answers.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        }
        let normalizedChoices = choices.map { normalize($0) }
        var kept: [String] = []
        for answer in answers {
            let n = normalize(answer)
            guard !n.isEmpty else { continue }
            if let idx = normalizedChoices.firstIndex(where: { n == $0 || n.hasPrefix($0) || $0.hasPrefix(n) }) {
                let choice = choices[idx]
                if !kept.contains(choice) { kept.append(choice) }
            }
        }
        return kept
    }

    // MARK: - html helpers

    private static func stripScripts(_ html: String) -> String {
        html.replacingOccurrences(of: "<(script|style)[^>]*>[\\s\\S]*?</\\1>", with: "\n", options: [.regularExpression, .caseInsensitive])
    }

    private static func splitListItemChunks(_ html: String) -> [String] {
        let parts = html.components(separatedBy: "<div")
        guard parts.count > 1 else { return [] }
        var chunks: [String] = []
        for part in parts.dropFirst() {
            if part.lowercased().contains("role=\"listitem\"") { chunks.append(part) }
        }
        return chunks
    }

    private static func readableLines(_ html: String) -> [String] {
        var text = html
        text = text.replacingOccurrences(of: "<br\\s*/?>", with: "\n", options: [.regularExpression, .caseInsensitive])
        text = text.replacingOccurrences(of: "</(div|p|li|tr|h[1-6]|span)>", with: "\n", options: [.regularExpression, .caseInsensitive])
        text = text.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
        text = decodeEntities(text)
        return text.components(separatedBy: "\n")
            .map { $0.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    private static func decodeEntities(_ text: String) -> String {
        var out = text
        let map = ["&amp;": "&", "&lt;": "<", "&gt;": ">", "&quot;": "\"", "&#39;": "'", "&#x27;": "'",
                   "&nbsp;": " ", "&rsquo;": "'", "&lsquo;": "'", "&ldquo;": "\"", "&rdquo;": "\"", "&#61;": "=", "&#38;": "&"]
        for (k, v) in map { out = out.replacingOccurrences(of: k, with: v) }
        return out
    }

    private static func htmlEscape(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "'", with: "&#39;")
    }

    private static func unescapeUrl(_ text: String) -> String {
        var out = text
        for (from, to) in [("\\/", "/"), ("\\u003d", "="), ("\\u0026", "&"), ("\\x3d", "="), ("\\x26", "&"),
                           ("&#61;", "="), ("&#38;", "&"), ("&amp;", "&")] {
            out = out.replacingOccurrences(of: from, with: to, options: .caseInsensitive)
        }
        return out
    }

    private static func allMatches(in text: String, pattern: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return [] }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        return regex.matches(in: text, options: [], range: range).compactMap { match in
            guard match.numberOfRanges > 1, let r = Range(match.range(at: 1), in: text) else { return nil }
            return String(text[r])
        }
    }

    private static func normalize(_ value: String) -> String {
        decodeEntities(value)
            .replacingOccurrences(of: "\u{00A0}", with: " ")
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
    }

    private static func percentEncode(_ value: String) -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        return value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
    }
}
