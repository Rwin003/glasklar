# DeutschFlow

An offline-first Android application built with **Flutter (Dart)** for learning German based on the **Menschen A2.1** textbook (architected to scale to A2.2, B1, and beyond), featuring a Cosmic Purple glassmorphism UI, clean BiDi (German LTR / Persian RTL) typography, a 5-box Leitner SRS engine, SQLite FTS5 dictionary, and Google Gemini AI practice.

> **Status:** Phase 1 complete (Foundation, Design System, SQLite Schema & FTS5, Core Services, Onboarding, Settings, and Today Dashboard with background-safe timer). Phases 2–4 coming next.

## Phased Roadmap

- **Phase 1 — Foundation & Core (Done):** Feature-first Clean Architecture, strict linting & CI, Cosmic Purple glassmorphism design system, BiDi typography (`Inter` + `Vazirmatn`), 7-table SQLite schema with FTS5 and Menschen A2.1 seeding, Gemini structured-JSON client, 3-step Onboarding, Settings, and Today tab with background-safe Stopwatch/Pomodoro timer.
- **Phase 2 — Curriculum & Leitner:** Full Book tab with Menschen A2.1 (Lektions 1–12) grammar summaries, color-coded vocab lists, and offline 5-box Leitner flashcard review flow.
- **Phase 3 — Hybrid Dictionary & Backup:** Instant SQLite FTS5 search, starter A1/A2 dataset, Gemini deep lookup with local caching, JSON backup/restore, and external SQLite dictionary import.
- **Phase 4 — AI Practice, Analytics & Polish:** AI Voice Roleplay, 4-skill Mini-Goethe Weekly Exam with native audio evaluation, Analytics & Weakness Tracker (`fl_chart`), and full architecture documentation.

## Tech Stack

- **Framework:** Flutter (Dart), Android target (`minSdk 24`)
- **State Management:** Riverpod 3 (`flutter_riverpod`)
- **Local Persistence:** `sqflite` (SQLite + FTS5), `flutter_secure_storage`, `shared_preferences`
- **AI Engine:** Google Gemini REST API (`gemini-2.5-flash` default, structured JSON output, native audio `inlineData`)
- **Speech & Notifications:** `flutter_tts`, `flutter_local_notifications`, `timezone`
- **Typography:** `google_fonts` (`Inter` for Latin/German, `Vazirmatn` for Persian)

## Local Setup & Verification

```bash
flutter pub get
dart format --output=none --set-exit-if-changed .
flutter analyze
flutter test
flutter run
```

No API keys are hardcoded. Enter your own Gemini API key during onboarding or inside **Settings** (stored securely via `flutter_secure_storage`), or use the app in **Offline Mode**.

## License

Released under the [MIT License](LICENSE).
