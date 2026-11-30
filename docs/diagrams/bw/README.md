# Monochrome Diagram Archive

This folder contains the previous black-and-white exports of the six MindScroll report diagrams. The colour versions used in the current report are one level up, in `docs/diagrams/`.

# MindScroll Report Diagrams

All diagrams use **Times New Roman**, a white background, and black-only line work to match the report style. Each is available as:

- **PNG** — 300 dpi, ready to insert into Word
- **SVG** — editable vector
- **PDF** — vector for LaTeX or print workflows

| File | Suggested use |
|---|---|
| `system-architecture.png` | **Figure 1.** Layered MVVM architecture. Replaces the Figure 1 placeholder in Section 4.1. |
| `test-pyramid.png` | **Figure 2.** Test pyramid. Replaces the Figure 2 placeholder in Section 6.1. |
| `pdf-ai-pipeline.png` | PDF import and AI generation pipeline. Suggested as a new figure in Section 3.2, 4.3 or 5.3. |
| `quiz-session-flow.png` | Quiz session and per-page answer-state flow. Suggested in Section 5.2. |
| `streak-state-machine.png` | Daily streak state machine. Suggested in Section 5.2 or 7.2. |
| `sqlite-data-model.png` | SQLite schema v4 entity relationship diagram. Suggested in Section 4.2. |
| `00-overview.png` | Contact sheet of all six diagrams. |
| `00-all-diagrams.pdf` | All six diagrams in one PDF for review or printing. |

Suggested captions:

- **Layered system architecture.** Views call controllers, controllers depend on models and on repository/service interfaces, and platform code sits behind those interfaces. `main.dart` is the composition root.
- **Test pyramid.** Automated unit, controller, widget and host-integration tests sit below a small number of manual device checks.
- **PDF import and AI generation pipeline.** Text extraction stays on-device; only extracted text is sent over HTTPS. Validation, shuffle and duplicate removal happen before review, and saving is one transaction.
- **Quiz session flow.** Each page owns its answer and result. A swipe never resets another page, and an answered page stays locked.
- **Daily streak state machine.** Calendar-day rules handle same-day repeats, missed days, consecutive days and clock rollback; the longest run never decreases.
- **SQLite schema v4.** Folder, set and question relationships use cascading deletes; a note keeps its content and only loses its folder link.

The test-pyramid diagram intentionally has no count labels: the report currently says 187 tests, while the working tree now has 201 after the quiz-state, offline-import and sound-effect work.
