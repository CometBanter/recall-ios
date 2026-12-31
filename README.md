# Recall for iOS

Native SwiftUI port of Recall, the offline exam trainer (the Android app is the reference).

- Library, onboarding, import hub + 3-step wizard, exam detail, quiz runner, results, review, progress, settings.
- Themes: System / Light / Dark / true-black OLED, English + Arabic (RTL).
- Haptics and sounds on answers and real actions.
- "Host on Wi-Fi": an in-app HTTP server on port 8080 serves the exams to any device on the LAN (QR code on screen).
- Import: Recall JSON, or read a public Google Form's questions from its link.

## Build

Unsigned IPA for SideStore / LiveContainer is built by `.github/workflows/build.yml` on a macOS runner
(and `codemagic.yaml` as a fallback). Simulator screenshots are captured in the `shots` job.

Locally: `brew install xcodegen && xcodegen generate && open Recall.xcodeproj`
