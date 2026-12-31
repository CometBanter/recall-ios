import Foundation

// Runs the app's real importer against an Android-format JSON file and prints what it got.
// Used by CI so the "same JSON as Android" claim is checked by running the code, not by reading it.
let args = CommandLine.arguments
guard args.count > 1 else { print("usage: RecallImportCheck <file.json>"); exit(2) }
let path = args[1]
guard let data = FileManager.default.contents(atPath: path) else {
    print("READ_FAIL \(path)")
    exit(2)
}
do {
    let form = try QuizEngine.parseForm(from: data)
    let gradable = form.questions.filter { $0.isGradable }.count
    print("QUESTIONS \(form.questions.count)")
    print("WITH_ANSWERS \(gradable)")
    print("FIRST_INDEX \(form.questions.first?.index ?? -1)")
    print("FIRST_ENTRY \(form.questions.first?.entryId ?? "")")
    if let q10 = form.questions.first(where: { $0.question.hasPrefix("10.") }) {
        print("Q10_CHOICES \(q10.choices)")
        print("Q10_ANSWERS \(q10.answers)")
        print("Q10_MULTI \(q10.isMultiSelect)")
    }
    let ok = form.questions.count == 50 && gradable == 50 && (form.questions.first?.index == 0)
    print(ok ? "IMPORT_OK" : "IMPORT_MISMATCH")
    exit(ok ? 0 : 1)
} catch {
    print("IMPORT_ERROR \(error.localizedDescription)")
    exit(3)
}
