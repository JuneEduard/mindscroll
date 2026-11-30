from __future__ import annotations

from pathlib import Path

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib import font_manager
from matplotlib.patches import FancyArrowPatch, FancyBboxPatch, Polygon
from matplotlib.lines import Line2D

OUT = Path(__file__).resolve().parent
FONT = r"C:\Windows\Fonts\times.ttf"
FONT_BOLD = r"C:\Windows\Fonts\timesbd.ttf"
FONT_ITALIC = r"C:\Windows\Fonts\timesi.ttf"
for f in (FONT, FONT_BOLD, FONT_ITALIC):
    font_manager.fontManager.addfont(f)

REG = font_manager.FontProperties(fname=FONT)
BOLD = font_manager.FontProperties(fname=FONT_BOLD)
ITAL = font_manager.FontProperties(fname=FONT_ITALIC)

plt.rcParams.update({
    "font.family": "Times New Roman",
    "font.size": 14,
    "text.color": "black",
    "axes.edgecolor": "black",
    "savefig.facecolor": "white",
    "pdf.fonttype": 42,
    "svg.fonttype": "path",
})


def canvas(w=12, h=7.5, xmax=120, ymax=75):
    fig, ax = plt.subplots(figsize=(w, h))
    fig.patch.set_facecolor("white")
    ax.set_xlim(0, xmax)
    ax.set_ylim(0, ymax)
    ax.set_aspect("equal", adjustable="box")
    ax.axis("off")
    return fig, ax


def text(ax, x, y, s, size=14, weight="regular", ha="center", va="center",
         color="black", italic=False, linespacing=1.15, zorder=5, rotation=0,
         bbox=False):
    fp = BOLD if weight == "bold" else ITAL if italic else REG
    kwargs = {}
    if bbox:
        kwargs["bbox"] = dict(facecolor="white", edgecolor="none", pad=0.8)
    return ax.text(x, y, s, fontproperties=fp.copy(), fontsize=size,
                   ha=ha, va=va, color=color, linespacing=linespacing,
                   zorder=zorder, rotation=rotation, **kwargs)


def rbox(ax, x, y, w, h, fc="white", ec="black", lw=1.6, dashed=False,
         rounding=0.6, zorder=2):
    p = FancyBboxPatch(
        (x, y), w, h,
        boxstyle=f"round,pad=0.02,rounding_size={rounding}",
        linewidth=lw, edgecolor=ec, facecolor=fc,
        linestyle="--" if dashed else "-",
        zorder=zorder,
    )
    ax.add_patch(p)
    return p


def box(ax, x, y, w, h, title=None, body=None, size=15, title_size=None,
        body_size=None, dashed=False, fc="white", align="center", lw=1.6,
        rounding=0.6, zorder=2):
    rbox(ax, x, y, w, h, fc=fc, dashed=dashed, lw=lw, rounding=rounding,
         zorder=zorder)
    if title:
        ts = title_size or size
        ty = y + h - 1.5
        text(ax, x + w / 2 if align == "center" else x + 1.1, ty, title,
             size=ts, weight="bold", ha=align if align else "center")
    if body:
        bs = body_size or max(9, size - 1.5)
        by = y + (h - 2.9) / 2
        text(ax, x + w / 2 if align == "center" else x + 1.1, by, body,
             size=bs, ha=align if align else "center")
    return x, y, w, h


def diamond(ax, cx, cy, w, h, label, size=14, lw=1.6, dashed=False):
    pts = [(cx, cy + h / 2), (cx + w / 2, cy), (cx, cy - h / 2),
           (cx - w / 2, cy)]
    ax.add_patch(Polygon(pts, closed=True, facecolor="white", edgecolor="black",
                         linewidth=lw, linestyle="--" if dashed else "-",
                         zorder=2))
    text(ax, cx, cy, label, size=size, weight="bold")


def arrow(ax, p0, p1, dashed=False, lw=1.5, label=None, label_size=12,
          label_offset=(0, 0), rad=0.0, zorder=3):
    a = FancyArrowPatch(
        p0, p1, arrowstyle="-|>", mutation_scale=12,
        linewidth=lw, color="black",
        linestyle="--" if dashed else "-",
        connectionstyle=f"arc3,rad={rad}",
        shrinkA=0, shrinkB=0, zorder=zorder,
    )
    ax.add_patch(a)
    if label:
        mx = (p0[0] + p1[0]) / 2 + label_offset[0]
        my = (p0[1] + p1[1]) / 2 + label_offset[1]
        text(ax, mx, my, label, size=label_size, va="center",
             ha="center", color="black")


def poly_arrow(ax, points, dashed=False, lw=1.5, label=None, label_size=12,
               label_offset=(0, 0), zorder=3):
    xs = [p[0] for p in points]
    ys = [p[1] for p in points]
    ax.add_line(Line2D(xs, ys, color="black", linewidth=lw,
                       linestyle="--" if dashed else "-", zorder=zorder))
    ax.annotate("", xy=points[-1], xytext=points[-2],
                arrowprops=dict(arrowstyle="-|>", color="black", lw=lw,
                                linestyle="--" if dashed else "-",
                                shrinkA=0, shrinkB=0),
                zorder=zorder + 1)
    if label:
        mx = (points[0][0] + points[-1][0]) / 2 + label_offset[0]
        my = (points[0][1] + points[-1][1]) / 2 + label_offset[1]
        text(ax, mx, my, label, size=label_size)


def save(fig, name):
    for ext in ("png", "svg", "pdf"):
        fig.savefig(OUT / f"{name}.{ext}", dpi=300, bbox_inches="tight",
                    pad_inches=0.12, facecolor="white")
    plt.close(fig)
    print("wrote", name)


# --------------------------------------------------------------------------
# 1. Layered architecture
# --------------------------------------------------------------------------
def architecture():
    fig, ax = canvas(12, 7.8, ymax=80)
    # composition root band
    rbox(ax, 5, 73, 110, 5.5, fc="white", lw=1.3, dashed=True)
    text(ax, 60, 75.75,
         "COMPOSITION ROOT  ·  main.dart constructs every dependency and injects it through constructors",
         size=12.0, weight="bold")
    text(ax, 60, 70.7,
         "Dependencies point downward. Models depend on nothing; the UI never imports a platform package.",
         size=10.8, italic=True)
    # layers
    box(ax, 5, 59, 110, 9,
        "PRESENTATION  ·  views & theme",
        "Dashboard  ·  Folder detail  ·  Reel feed  ·  Import PDF  ·  Notes  ·  AI settings",
        title_size=16, body_size=12.0)
    box(ax, 5, 47, 110, 9,
        "VIEWMODEL  ·  controllers  (ChangeNotifier)",
        "LibraryController  ·  QuizController  ·  StreakController",
        title_size=16, body_size=12.5)
    box(ax, 34, 35, 52, 9,
        "DOMAIN MODEL  ·  immutable values",
        "StudyFolder  ·  StudySet  ·  Question  ·  Note  ·  Streak",
        title_size=15.2, body_size=11.8)
    box(ax, 5, 14, 50, 17,
        "DATA  ·  repositories & stores",
        "LibraryRepository  (SQLite / in-memory)\nAiSettingsStore  (secure storage)\nStreakStore  (SharedPreferences)",
        title_size=15.2, body_size=11.5)
    box(ax, 65, 14, 50, 17,
        "SERVICES  ·  platform & network",
        "PdfPicker  ·  PdfTextService\nQuestionGenerator  ·  HTTP transport\nInternetConnectionChecker  ·  FeedbackSounds",
        title_size=15.2, body_size=11.3)
    rbox(ax, 5, 2.2, 110, 7.0, fc="white", lw=1.3, dashed=True)
    text(ax, 60, 5.7,
         "PLATFORM / EXTERNAL   —   Android SDK  ·  SQLite  ·  secure storage  ·  file picker  ·  PDF files  ·  HTTPS AI provider",
         size=10.4, italic=True)
    # arrows
    arrow(ax, (60, 59), (60, 56.1), label="calls", label_offset=(5.0, 0))
    arrow(ax, (60, 47), (60, 44.1), label="depends on", label_offset=(7.5, 0))
    poly_arrow(ax, [(22, 47), (22, 31.1)], lw=1.5)
    text(ax, 20.0, 39.0, "uses repository\n& store interfaces", size=10.8,
         ha="right", linespacing=1.1)
    poly_arrow(ax, [(98, 47), (98, 31.1)], lw=1.5)
    text(ax, 100.0, 39.0, "uses service\ninterfaces", size=10.8,
         ha="left", linespacing=1.1)
    arrow(ax, (25, 14), (25, 9.4), dashed=True)
    arrow(ax, (95, 14), (95, 9.4), dashed=True)
    text(ax, 60, 11.6, "implemented by / talks to", size=10.2, italic=True)
    save(fig, "system-architecture")


# --------------------------------------------------------------------------
# 2. Test pyramid
# --------------------------------------------------------------------------
def pyramid():
    fig, ax = canvas(12, 7.5)
    def half(y):
        return 30 * (70 - y) / 60
    bands = [
        (55, 70, "Manual", "black", "white"),
        (40, 55, "Widget & flow tests", "white", "black"),
        (25, 40, "Controller & unit tests", "white", "black"),
        (10, 25, "Host integration tests", "white", "black"),
    ]
    for y0, y1, label, fc, tc in bands:
        pts = [(38 - half(y0), y0), (38 + half(y0), y0),
               (38 + half(y1), y1), (38 - half(y1), y1)]
        ax.add_patch(Polygon(pts, closed=True, facecolor=fc, edgecolor="black",
                             linewidth=1.8, zorder=2))
        size = 11.5 if label == "Manual" else 12.5 if y0 == 40 else 13.5
        text(ax, 38, (y0 + y1) / 2, label, size=size, weight="bold",
             color=tc)
    descs = [
        (72, 59.5, 44, 13.0, "Manual device checks",
         "Install/launch · Android 15\nmigration upgrade · native picker"),
        (72, 43.0, 44, 13.0, "Widget and controller flows",
         "Dashboard · reel · import · notes\nstreak · settings"),
        (72, 26.5, 44, 13.0, "Pure logic",
         "Quiz state · streak arithmetic\nparsing · generation"),
        (72, 9.0, 44, 14.0, "Host integration",
         "Real SQLite · v1→v4 migrations\nrepository · rollback"),
    ]
    for x, y, w, h, title, body in descs:
        box(ax, x, y, w, h, title, body, title_size=14.0, body_size=9.8,
            align="left")
    ax.annotate("", xy=(4.8, 68), xytext=(4.8, 12),
                arrowprops=dict(arrowstyle="-|>", color="black", lw=1.1))
    text(ax, 3.3, 62, "fewer", size=10.5, rotation=90, italic=True)
    text(ax, 3.3, 18, "more", size=10.5, rotation=90, italic=True)
    rbox(ax, 5, 1.0, 111, 4.5, fc="white", lw=1.1, dashed=True)
    text(ax, 60.5, 3.25,
         "Fakes keep automated tiers deterministic: clock · random · HTTP · picker · text extraction · stores",
         size=9.2, italic=True)
    save(fig, "test-pyramid")


# --------------------------------------------------------------------------
# 3. PDF import and AI generation pipeline
# --------------------------------------------------------------------------
def pipeline():
    fig, ax = canvas(12, 7.5)
    for x in (43, 86):
        ax.add_line(Line2D([x, x], [10, 70], color="black", lw=1.0,
                           linestyle="--", zorder=1))
    text(ax, 21.5, 72.3, "ON DEVICE  (offline)", size=12.5, weight="bold")
    text(ax, 64.5, 72.3, "NETWORK  (HTTPS)", size=12.5, weight="bold")
    text(ax, 103.0, 72.3, "SQLITE  (local)", size=12.5, weight="bold")
    box(ax, 6, 61, 31, 8, "Select 1–10 PDFs", "system file picker",
        title_size=14.5, body_size=10.8)
    box(ax, 6, 49, 31, 9, "Extract embedded text", "read_pdf_text  ·  per file",
        title_size=14.5, body_size=10.8)
    box(ax, 6, 37, 31, 9, "Combine & cap", "max 60,000 characters",
        title_size=14.5, body_size=10.8)
    diamond(ax, 21.5, 27.5, 27, 11, "Internet\navailable?", size=13.2)
    box(ax, 6, 12, 31, 8, "Offline prompt", "block generation  ·  recheck",
        title_size=14.0, body_size=10.5, dashed=True)
    box(ax, 49, 61, 31, 8, "AI request", "HTTPS  ·  60 s timeout",
        title_size=14.5, body_size=10.8)
    box(ax, 49, 49, 31, 9, "Validate response", "count · options · answer",
        title_size=14.5, body_size=10.8)
    box(ax, 49, 37, 31, 9, "Shuffle & dedupe", "MCQ order · duplicate prompts",
        title_size=14.5, body_size=10.8)
    diamond(ax, 64.5, 27.5, 27, 11, "Save reviewed\nset?", size=13.2)
    box(ax, 49, 12, 31, 8, "Cancel review", "nothing saved",
        title_size=14.0, body_size=10.5, dashed=True)
    box(ax, 90, 37, 24, 9, "ONE transaction", "set + questions",
        title_size=13.8, body_size=10.4)
    box(ax, 90, 24, 24, 7, "Library updated", "dashboard / set",
        title_size=13.5, body_size=10.2)
    arrow(ax, (21.5, 61), (21.5, 58.1))
    arrow(ax, (21.5, 49), (21.5, 46.1))
    arrow(ax, (21.5, 37), (21.5, 33.1))
    arrow(ax, (21.5, 22.0), (21.5, 20.1), label="no", label_offset=(3.8, 0))
    poly_arrow(ax, [(35.0, 27.5), (43.0, 27.5), (43.0, 65.0), (48.9, 65.0)],
               label="yes", label_offset=(0, 2.4))
    arrow(ax, (64.5, 61), (64.5, 58.1))
    arrow(ax, (64.5, 49), (64.5, 46.1))
    arrow(ax, (64.5, 37), (64.5, 33.1))
    arrow(ax, (64.5, 22.0), (64.5, 20.1), label="no", label_offset=(3.8, 0))
    poly_arrow(ax, [(78.0, 27.5), (86.0, 27.5), (86.0, 41.5), (89.9, 41.5)],
               label="yes", label_offset=(1.2, 2.0))
    arrow(ax, (102, 37), (102, 31.1))
    text(ax, 102, 22.6, "append uses the same transaction", size=9.8,
         italic=True)
    rbox(ax, 6, 2.2, 108, 6.0, fc="white", lw=1.2, dashed=True)
    text(ax, 60, 5.2,
         "Any failure — extraction, offline, timeout, invalid JSON, duplicate-only, or cancel — shows an inline error; no partial write.",
         size=9.8, italic=True)
    save(fig, "pdf-ai-pipeline")


# --------------------------------------------------------------------------
# 4. Quiz session flow
# --------------------------------------------------------------------------
def quiz_flow():
    fig, ax = canvas(12, 7.5)
    box(ax, 5, 63, 27, 7, "Start set", "dashboard or folder",
        title_size=14.2, body_size=10.4)
    diamond(ax, 45, 66.5, 22, 10, "Questions?", size=13.0)
    box(ax, 61, 63, 21, 7, "Add questions", "empty set blocked",
        title_size=13.5, body_size=10.2, dashed=True)
    box(ax, 5, 43, 29, 11, "UNANSWERED", "options enabled\nno explanation",
        title_size=14.2, body_size=10.8)
    box(ax, 46, 43, 30, 11, "ANSWERED", "option locked · result saved\nhaptic + sound + explanation",
        title_size=14.2, body_size=10.0)
    box(ax, 86, 43, 29, 11, "PAGEVIEW", "swipe up / down\nper-page answer map",
        title_size=14.2, body_size=10.8)
    diamond(ax, 65, 33, 22, 9, "Last page?", size=13.0)
    box(ax, 84, 16, 32, 13, "SESSION SUMMARY", "score · time · missed\nreview · restart · exit",
        title_size=14.2, body_size=10.8)
    box(ax, 48, 16, 27, 7, "Review missed", "jump back to the question",
        title_size=13.2, body_size=9.8)
    box(ax, 48, 6, 27, 7, "Restart set", "clear answers + results",
        title_size=13.5, body_size=10.2)
    box(ax, 84, 4.5, 32, 7, "Back to dashboard", "exit the reel",
        title_size=13.5, body_size=10.2)
    # start -> questions -> unanswered / add
    arrow(ax, (32, 66.5), (34, 66.5))
    arrow(ax, (56, 66.5), (61, 66.5), label="no", label_offset=(0, 2.0))
    poly_arrow(ax, [(45, 61.5), (19.5, 61.5), (19.5, 54.1)],
               label="yes", label_offset=(3.0, 0))
    # answer and page view
    arrow(ax, (34, 48.5), (46, 48.5))
    text(ax, 40, 51.0, "tap", size=9.5)
    arrow(ax, (76, 49.0), (86, 49.0))
    text(ax, 81, 51.2, "swipe", size=9.5)
    arrow(ax, (86, 45.5), (76, 45.5), dashed=True)
    text(ax, 81, 43.4, "back", size=9.2)
    # pageview -> last page -> summary
    poly_arrow(ax, [(100, 43), (100, 33), (76.2, 33)],
               label="last page", label_offset=(7.0, 1.6))
    poly_arrow(ax, [(65, 28.5), (65, 27.5), (84, 27.5)],
               label="yes", label_offset=(0, 2.0))
    # summary branches
    arrow(ax, (84, 22.0), (75, 22.0), dashed=True)
    text(ax, 79.5, 24.0, "review", size=9.5)
    poly_arrow(ax, [(48, 19.5), (25, 19.5), (25, 43)], dashed=True)
    text(ax, 35, 17.6, "jump back", size=9.0)
    poly_arrow(ax, [(90, 16), (90, 14), (75, 14), (75, 13.1)],
               dashed=True)
    text(ax, 82, 15.0, "restart", size=9.5)
    arrow(ax, (100, 16), (100, 11.6), label="exit", label_offset=(3.2, 0))
    poly_arrow(ax, [(48, 9.5), (18, 9.5), (18, 43)], dashed=True)
    text(ax, 33, 10.6, "restart: clear answers", size=9.2)
    # explanatory note
    rbox(ax, 5, 0.8, 110, 2.8, fc="white", lw=1.0, dashed=True)
    text(ax, 60, 2.2,
         "Each page owns its selected answer and result. Swiping never resets another page; an answered page stays locked.",
         size=9.0, italic=True)
    save(fig, "quiz-session-flow")


# --------------------------------------------------------------------------
# 5. Streak state machine
# --------------------------------------------------------------------------
def streak():
    fig, ax = canvas(12, 5.8, ymax=58)
    box(ax, 4, 31, 30, 14, "NO ACTIVE STREAK", "current = 0\nlongest retained",
        title_size=13.8, body_size=10.8)
    box(ax, 58, 31, 32, 14, "ACTIVE STREAK", "current = n ≥ 1\nlast completion today or yesterday",
        title_size=13.8, body_size=9.8)
    # transitions between states
    arrow(ax, (34, 41), (58, 41))
    text(ax, 46, 43.3, "complete session (current = 1)", size=8.8)
    arrow(ax, (58, 35), (34, 35))
    text(ax, 46, 32.6, "missed day (current = 0)", size=8.8)
    # self loops
    ax.add_patch(FancyArrowPatch((67, 45), (80, 45),
                                connectionstyle="arc3,rad=-1.4",
                                arrowstyle="-|>", mutation_scale=12,
                                lw=1.5, color="black"))
    text(ax, 82.5, 51.0, "next day: +1", size=9.0, ha="left", bbox=True)
    ax.add_patch(FancyArrowPatch((80, 31), (67, 31),
                                connectionstyle="arc3,rad=-1.4",
                                arrowstyle="-|>", mutation_scale=12,
                                lw=1.5, color="black"))
    text(ax, 82.5, 26.8, "same day: no change", size=9.0, ha="left", bbox=True)
    # rollback note
    rbox(ax, 94, 31, 24, 14, fc="white", lw=1.1, dashed=True)
    text(ax, 106, 40.5, "CLOCK ROLLBACK", size=10.8, weight="bold")
    text(ax, 106, 35.8, "future-dated last\ncompletion is a no-op", size=8.8)
    # rules
    rbox(ax, 24, 10, 76, 6, fc="white", lw=1.2)
    text(ax, 62, 13.0, "longest = max(longest, current)   ·   longest never decreases",
         size=10.6, weight="bold")
    text(ax, 62, 5.4,
         "Dates are compared by local calendar day, not as 24-hour durations, so DST and clock changes cannot double-count.",
         size=9.2, italic=True)
    save(fig, "streak-state-machine")


# --------------------------------------------------------------------------
# 6. SQLite data model
# --------------------------------------------------------------------------
def data_model():
    fig, ax = canvas(12, 7.8, ymax=78)
    def table(x, y, w, h, title, rows):
        rbox(ax, x, y, w, h, fc="white", lw=1.5, rounding=0.4)
        ax.add_line(Line2D([x + 0.5, x + w - 0.5], [y + h - 4.0, y + h - 4.0],
                           color="black", lw=1.2))
        text(ax, x + w / 2, y + h - 2.2, title, size=13.5, weight="bold")
        yy = y + h - 6.2
        for label, kind in rows:
            text(ax, x + 1.1, yy, label, size=9.6, ha="left")
            if kind:
                text(ax, x + w - 1.1, yy, kind, size=8.5, ha="right", italic=True)
            yy -= 2.55
    table(4, 49, 27, 16, "folders", [
        ("id", "TEXT  PK"), ("name", "TEXT"),
    ])
    table(40, 46, 37, 22, "study_sets", [
        ("id", "TEXT  PK"), ("title", "TEXT"), ("folder_id", "TEXT  FK"),
        ("source", "TEXT"), ("last_reviewed", "TEXT"), ("created_at", "INTEGER"),
    ])
    table(86, 16, 30, 30, "questions", [
        ("id", "TEXT  PK"), ("set_id", "TEXT  FK"), ("category", "TEXT"),
        ("prompt", "TEXT"), ("type", "TEXT"), ("options_json", "TEXT"),
        ("correct_index", "INTEGER"), ("explanation", "TEXT"), ("position", "INTEGER"),
    ])
    table(4, 9, 31, 24, "notes", [
        ("id", "TEXT  PK"), ("title", "TEXT"), ("body", "TEXT"),
        ("folder_id", "TEXT  FK NULL"), ("content_json", "TEXT NULL"),
        ("created_at", "INTEGER"), ("updated_at", "INTEGER"),
    ])
    # relationship lines (no arrows; cardinality labels carry the meaning)
    ax.add_line(Line2D([31, 40], [57, 57], color="black", lw=1.5))
    text(ax, 35.5, 59.8, "1 : 0..*", size=8.6, weight="bold", bbox=True)
    text(ax, 35.5, 54.4, "CASCADE", size=8.0, italic=True, bbox=True)
    ax.add_line(Line2D([18, 18], [49, 33], color="black", lw=1.5))
    text(ax, 21.0, 42.0, "1 : 0..*", size=8.6, weight="bold", ha="left", bbox=True)
    text(ax, 21.0, 39.5, "SET NULL", size=8.0, italic=True, ha="left", bbox=True)
    ax.add_line(Line2D([77, 81, 81, 86], [55, 55, 38, 38],
                       color="black", lw=1.5))
    text(ax, 84.0, 57.0, "1 : 0..*", size=8.6, weight="bold", bbox=True)
    text(ax, 84.0, 51.5, "CASCADE", size=8.0, italic=True, bbox=True)
    # schema notes
    rbox(ax, 41, 7, 38, 9, fc="white", lw=1.1, dashed=True)
    text(ax, 60, 13.6, "SQLite schema v4", size=10.4, weight="bold")
    text(ax, 60, 10.9, "PRAGMA foreign_keys = ON", size=8.6)
    text(ax, 60, 8.6, "MCQ options are an ordered JSON array", size=8.2, italic=True)
    text(ax, 78.5, 4.2,
         "notes.folder_id may be NULL; deleting a folder keeps the note.",
         size=8.8, italic=True)
    save(fig, "sqlite-data-model")


if __name__ == "__main__":
    architecture()
    pyramid()
    pipeline()
    quiz_flow()
    streak()
    data_model()
