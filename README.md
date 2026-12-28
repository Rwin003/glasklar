# Glasklar

[![CI](https://github.com/Rwin003/glasklar/actions/workflows/ci.yml/badge.svg)](https://github.com/Rwin003/glasklar/actions/workflows/ci.yml)
[![Flutter](https://img.shields.io/badge/Flutter-3.50+-02569B?logo=flutter&logoColor=white)](https://flutter.dev)
[![Dart](https://img.shields.io/badge/Dart-3.14+-0175C2?logo=dart&logoColor=white)](https://dart.dev)
[![License: MIT](https://img.shields.io/badge/License-MIT-818CF8.svg)](LICENSE)

An **offline-first German learning application** built with **Flutter (Dart)** for Persian-speaking learners studying **Menschen A2.1 & A2.2** — architected to scale seamlessly to **B1.1, B1.2, and B2** via asset or runtime JSON textbook packs.

Glasklar combines a calm **Cosmic Purple + iOS Glassmorphism** interface, strict **BiDi typography** (LTR German / RTL Persian), a **background-safe study timer**, an **SQLite FTS5 hybrid dictionary**, a **5-box Leitner SRS engine**, and **Google Gemini Flash** native-audio coaching for voice roleplay and 4-skill Mini-Goethe exams.

---

## Key Features

- **Today Focus Hub:** Background-safe **Stopwatch & Pomodoro** timer persisted via UTC timestamps, single-row category selector (`Book`, `Vocab`, `More ›` frosted-glass popover for `Speaking` & `Exam`), Daily Goal ring, live study streak, due Leitner review count, and Quick Resume card.
- **Extensible Multi-Book Curriculum (`Book`):** Pre-seeded from bundled JSON packs (**Menschen A2.1** Lektions 1–12 and **Menschen A2.2** Lektions 13–24). Add custom books/Lektions, import `.json` book packs at runtime, or use the **Lesson-by-Lesson AI PDF Lektion Importer** (inline base64 up to 15 MB, Gemini Files API up to 50 MB with automatic remote cleanup, editable preview & checkbox filtering, FTS5 indexing, and optional Leitner Box 1 import). Duplicate-safe 1-tap **Import Lektion Vocab to Leitner Box 1**.
- **Hybrid Offline Dictionary + 5-Box Leitner SRS (`Vocab`):**
  - Instant debounced **SQLite FTS5** prefix search (<10ms) with **340+ starter A1/A2 words**, external-content triggers, and umlaut/Persian Unicode support.
  - External `.db`/`.sqlite` dictionary importer for loading large Wiktionary/FreeDict packs in Settings.
  - **Gemini AI Deep Lookup** with automatic local caching (`source = 'ai_cache'`) for future offline lookups.
  - Smooth 3D flippable glass flashcards with swipe gestures, fixed article color coding (`der` `#60A5FA`, `die` `#F87171`, `das` `#34D399`), offline `flutter_tts`, and SRS intervals (`1d / 3d / 7d / 14d / 30d`).
- **AI Voice Roleplay & 4-Skill Mini-Goethe Exam (`Practice`):**
  - **Voice Roleplay:** Curriculum-injected multi-turn chat supporting native voice recording (`record` → base64 `inlineData` to Gemini Flash) and text fallback, TTS playback, collapsible Persian Instant Feedback, 1-tap Leitner word saves, and automatic weakness logging.
  - **Weekly Exam (Mini-Goethe):** Dynamic 4-step exam (**Lesen → Hören → Schreiben → Sprechen**) prioritizing logged weaknesses. Hören uses `flutter_tts` with replay count & speed toggle (script hidden until summary); Schreiben & Sprechen are graded via structured JSON with Persian feedback and 1-tap missed-vocab import.
- **Analytics & Weakness Tracker:** `fl_chart` 4-skill **Radar Chart**, exam trend **Line Chart**, 7-day stacked **Study Time Bar Chart**, and ranked recurring mistakes with RTL Persian tips and swipe-to-resolve.
- **Privacy & Offline-First Controls (`Settings`):** Gemini API key stored strictly in `flutter_secure_storage` (never hardcoded, never exported). **Live Gemini Model Discovery** fetches active `generateContent` models via `/v1beta/models`, defaults to `gemini-flash-latest`, transparently recovers from HTTP `404`/deprecated-model mismatches with a single retry, and supports custom model IDs. Includes non-secret **JSON Backup & Restore**, configurable TTS speed (`0.7x–1.0x`), and optional local reminders.

---

## Architecture

Glasklar follows **Feature-First Clean Architecture** with **Riverpod 3** (`Notifier` / `AsyncNotifier`) and typed `Result<T>` / `Failure` error handling.

```mermaid
flowchart TD
    UI["Presentation Layer (Riverpod 3, Glassmorphism UI, BiDi LTR/RTL)"]
    DOM["Domain Layer (Immutable Entities, SRS Scheduler, Scoring, Use Cases)"]
    DATA["Data Layer (Repositories, Seeders, DTOs, Backup Service)"]
    DB["Local Core (SQLite v3, FTS5 Triggers, SharedPreferences, SecureStorage)"]
    AI["External Services (Gemini Flash REST API, Native Audio, flutter_tts)"]

    UI --> DOM
    UI --> DATA
    DATA --> DOM
    DATA --> DB
    DATA --> AI
```

### Folder Structure

```text
lib/
├── core/
│   ├── constants/        # App constants, storage keys, asset paths
│   ├── database/         # SQLite v3 schema, FTS5 triggers, versioned migrations
│   ├── error/            # Sealed Failure hierarchy & Result<T>
│   ├── network/          # Header-authenticated Gemini REST client & models
│   ├── providers/        # Shared Riverpod core providers
│   ├── services/         # SecureStorage, Prefs, TTS, AudioRecorder, Notifications
│   ├── theme/            # Cosmic Purple tokens, BiDi typography (Inter + Vazirmatn)
│   └── widgets/          # PinnedGlassHeader, GlassCard, FloatingGlassNavBar, BiDiText
└── features/
    ├── analytics/        # fl_chart visualizations & Weakness Tracker
    ├── book/             # Multi-book CurriculumBookPack JSON loader & Lektion detail
    ├── onboarding/       # 3-step first-launch wizard (API key / Offline Mode)
    ├── practice/         # AI Voice Roleplay & 4-Skill Mini-Goethe Weekly Exam
    ├── settings/         # Secure API key, TTS, reminders, JSON backup & DB import
    ├── today/            # Background-safe Stopwatch/Pomodoro timer & daily summary
    └── vocab/            # Hybrid FTS5 dictionary, AI cache & 5-Box Leitner SRS
```

---

## Tech Stack

| Layer | Technology |
| --- | --- |
| Framework | Flutter 3.50+ (Dart 3.14+), Android target (`minSdk 24`, `compileSdk 37`) |
| State Management | Riverpod 3 (`flutter_riverpod`) |
| Local Database | `sqflite` with **SQLite FTS5** external-content virtual table & triggers |
| Security & Prefs | `flutter_secure_storage`, `shared_preferences` |
| AI Engine | Google Gemini REST API (`gemini-flash-latest` default, live `/v1beta/models` discovery, `404` auto-fallback, structured JSON, native audio & PDF Files API) |
| Audio & Speech | `flutter_tts` (offline German), `record` (AAC-LC `.m4a` voice capture) |
| Charts & Alerts | `fl_chart`, `flutter_local_notifications`, `timezone` |
| Typography | `google_fonts` (`Inter` LTR + `Vazirmatn` RTL) |

---

## Extensible Data Formats

### 1. `CurriculumBookPack` JSON Schema

Bundle under `assets/curriculum/` or import at runtime via **Book → `+` → Import Book Pack (.json)**:

```json
{
  "schemaVersion": 1,
  "bookKey": "menschen_b1_1",
  "title": "Menschen B1.1",
  "cefrLevel": "B1.1",
  "sortOrder": 3,
  "lektions": [
    {
      "number": 1,
      "title": "Gute Reise!",
      "grammarTopics": ["Konjunktion trotzdem", "Präteritum"],
      "roleplayScenario": "Du berichtest einem Freund von einer unerwarteten Reise.",
      "vocabulary": [
        {
          "word": "Reiseziel",
          "article": "das",
          "plural": "die Reiseziele",
          "verbForms": null,
          "persianMeaning": "مقصد سفر",
          "exampleDe": "Mein nächstes Reiseziel ist Wien.",
          "exampleFa": "مقصد بعدی سفر من وین است."
        }
      ]
    }
  ]
}
```

### 2. External Offline Dictionary SQLite Schema

Import any `.db`, `.sqlite`, or `.sqlite3` file in **Settings → Import Offline Dictionary DB** containing one of `dictionary_entries`, `dictionary_fts`, `dictionary`, `words`, or `entries` with columns:

```sql
CREATE TABLE entries (
  word TEXT NOT NULL,
  article TEXT,          -- 'der', 'die', 'das', or NULL
  plural TEXT,
  verb_forms TEXT,
  persian_meaning TEXT NOT NULL,  -- also accepts 'meaning' or 'translation'
  example_de TEXT,
  example_fa TEXT
);
```

### 3. SQLite Schema Overview (v3)

| Table | Purpose |
| --- | --- |
| `books` | Installed textbooks (`book_key`, `title`, `level`, `sort_order`, `is_active`) |
| `lektions` | Chapters per book with JSON grammar topics & roleplay scenario |
| `book_vocab` | Structured textbook vocabulary per Lektion |
| `leitner_cards` | 5-box SRS flashcards (`box`, `next_review_date`, deduplicated) |
| `dictionary_entries` | Normalized offline + imported + `ai_cache` dictionary entries |
| `dictionary_fts` | External-content FTS5 virtual table kept in sync via triggers |
| `study_sessions` | Completed timer logs categorized by `book`, `vocab`, `speaking`, `exam` |
| `weekly_exams` | 4-skill Mini-Goethe exam scores & JSON details |
| `weaknesses` | Ranked recurring grammar/phrasing mistakes with Persian tips |

---

## Screenshots

| Today & Timer | Book & Lektion | Vocab & Leitner | AI Practice | Analytics |
| :---: | :---: | :---: | :---: | :---: |
| *Add screenshot* | *Add screenshot* | *Add screenshot* | *Add screenshot* | *Add screenshot* |

---

## Getting Started

```bash
# 1. Install dependencies
flutter pub get

# 2. Verify formatting, static analysis & tests
dart format --output=none --set-exit-if-changed .
flutter analyze
flutter test

# 3. Run on a connected Android device or emulator
flutter run
```

No API keys are committed to this repository. Enter your own **Google Gemini API key** during onboarding or in **Settings** (encrypted locally with `flutter_secure_storage`), or use all offline features (**Today Timer**, **Book**, **5-Box Leitner**, **FTS5 Dictionary**, **TTS**) with zero key required.

Pre-built debug APKs (`glasklar-debug-apk`) are uploaded automatically by [GitHub Actions CI](https://github.com/Rwin003/glasklar/actions/workflows/ci.yml) on every push to `main`.

---

## License

Released under the [MIT License](LICENSE).
