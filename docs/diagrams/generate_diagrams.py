from __future__ import annotations

from pathlib import Path

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib import font_manager
from matplotlib.patches import FancyArrowPatch, FancyBboxPatch, Polygon, Rectangle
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

INK = "#202124"
WHITE = "#FFFFFF"
LINE = "#4A4A4A"
PURPLE = "#4A4A4A"
PURPLE_FILL = "#D7C9F0"
BLUE = "#4A4A4A"
BLUE_FILL = "#8FD0F5"
GREEN = "#4A4A4A"
GREEN_FILL = "#B7E8B0"
TEAL = "#4A4A4A"
TEAL_FILL = "#B2E3DD"
AMBER = "#4A4A4A"
AMBER_FILL = "#F8D98C"
RED = "#4A4A4A"
RED_FILL = "#F4B4B0"
GRAY = "#4A4A4A"
GRAY_FILL = "#F2F2F2"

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
         color=INK, italic=False, linespacing=1.15, zorder=5, rotation=0,
         bbox=False):
    fp = BOLD if weight == "bold" else ITAL if italic else REG
    kwargs = {}
    if bbox:
        kwargs["bbox"] = dict(facecolor=WHITE, edgecolor="none", pad=0.8)
    return ax.text(x, y, s, fontproperties=fp.copy(), fontsize=size,
                   ha=ha, va=va, color=color, linespacing=linespacing,
                   zorder=zorder, rotation=rotation, **kwargs)


def rbox(ax, x, y, w, h, fc=WHITE, ec=INK, lw=1.6, dashed=False,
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
        body_size=None, dashed=False, fc=WHITE, ec=INK, align="center",
        lw=1.6, rounding=0.6, zorder=2, title_color=INK, body_color=INK):
    rbox(ax, x, y, w, h, fc=fc, ec=GRAY, dashed=dashed, lw=lw,
         rounding=rounding, zorder=zorder)
    if title:
        ts = title_size or size
        ty = y + h - 2.2
        text(ax, x + w / 2 if align == "center" else x + 1.1, ty, title,
             size=ts, weight="bold", ha=align if align else "center",
             color=title_color)
    if body:
        bs = body_size or max(9, size - 1.5)
        by = y + (h - 2.9) / 2
        text(ax, x + w / 2 if align == "center" else x + 1.1, by, body,
             size=bs, ha=align if align else "center", color=body_color)
    return x, y, w, h


def diamond(ax, cx, cy, w, h, label, size=14, lw=1.6, dashed=False,
            fc=AMBER_FILL, ec=GRAY, text_color=INK):
    pts = [(cx, cy + h / 2), (cx + w / 2, cy), (cx, cy - h / 2),
           (cx - w / 2, cy)]
    ax.add_patch(Polygon(pts, closed=True, facecolor=fc, edgecolor=ec,
                         linewidth=lw, linestyle="--" if dashed else "-",
                         zorder=2))
    text(ax, cx, cy, label, size=size, weight="bold", color=text_color)


def arrow(ax, p0, p1, dashed=False, lw=1.8, label=None, label_size=12,
          label_offset=(0, 0), rad=0.0, zorder=3, color=LINE):
    a = FancyArrowPatch(
        p0, p1, arrowstyle="-|>", mutation_scale=12,
        linewidth=lw, color=color,
        linestyle="--" if dashed else "-",
        connectionstyle=f"arc3,rad={rad}",
        shrinkA=0, shrinkB=0, zorder=zorder,
    )
    ax.add_patch(a)
    if label:
        mx = (p0[0] + p1[0]) / 2 + label_offset[0]
        my = (p0[1] + p1[1]) / 2 + label_offset[1]
        text(ax, mx, my, label, size=label_size, va="center",
             ha="center", color=INK)


def poly_arrow(ax, points, dashed=False, lw=1.8, label=None, label_size=12,
               label_offset=(0, 0), zorder=3, color=LINE):
    xs = [p[0] for p in points]
    ys = [p[1] for p in points]
    ax.add_line(Line2D(xs, ys, color=color, linewidth=lw,
                       linestyle="--" if dashed else "-", zorder=zorder))
    ax.annotate("", xy=points[-1], xytext=points[-2],
                arrowprops=dict(arrowstyle="-|>", color=color, lw=lw,
                                linestyle="--" if dashed else "-",
                                shrinkA=0, shrinkB=0),
                zorder=zorder + 1)
    if label:
        mx = (points[0][0] + points[-1][0]) / 2 + label_offset[0]
        my = (points[0][1] + points[-1][1]) / 2 + label_offset[1]
        text(ax, mx, my, label, size=label_size, color=INK)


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
    fig, ax = canvas(12, 6.6, ymax=66)

    def group(x, y, w, h, title):
        rbox(ax, x, y, w, h, fc=WHITE, ec=GRAY, lw=2.2, rounding=0.9)
        text(ax, x + w / 2, y + h - 3.2, title, size=14.5, weight="bold")

    def tile(x, y, w, h, label, fill, size=11.0):
        rbox(ax, x, y, w, h, fc=fill, ec=GRAY, lw=1.0, rounding=0.45)
        text(ax, x + w / 2, y + h / 2, label, size=size, weight="bold",
             linespacing=1.05)

    group(2, 10, 28, 50, "Presentation Layer")
    group(42, 10, 31, 50, "Business Logic Layer")
    group(87, 34, 31, 26, "Local Data Layer")
    group(87, 3, 31, 26, "External Services Layer")

    presentation = [
        ("Dashboard", 4.2, 41.0),
        ("Notes\nCreation", 17.1, 41.0),
        ("Set\nCreator", 4.2, 28.0),
        ("Reels Quiz\nFeed", 17.1, 28.0),
        ("Import\nPDF", 4.2, 15.0),
        ("AI\nSettings", 17.1, 15.0),
    ]
    for label, x, y in presentation:
        tile(x, y, 11.7, 9.6, label, GREEN_FILL, 10.5)

    business = [
        ("Library Controller", 45.5),
        ("Quiz Engine", 34.5),
        ("Note Quiz", 23.5),
        ("Streak Controller", 12.5),
    ]
    for label, y in business:
        tile(45.0, y, 25.0, 8.8, label, AMBER_FILL, 10.7)

    local = [
        ("SQLite\nRepository", 89.4, 45.2),
        ("Shared\nPreferences", 104.0, 45.2),
        ("Secure\nStorage", 89.4, 35.0),
        ("question_stats", 104.0, 35.0),
    ]
    for label, x, y in local:
        tile(x, y, 12.6, 7.8, label, BLUE_FILL, 9.2)

    external = [
        ("DeepSeek\nAPI", 89.4, 16.0),
        ("PDF Picker /\nText", 104.0, 16.0),
        ("Internet\nCheck", 89.4, 5.8),
        ("Feedback\nSounds", 104.0, 5.8),
    ]
    for label, x, y in external:
        tile(x, y, 12.6, 7.8, label, BLUE_FILL, 9.2)

    # Presentation ↔ Business Logic
    arrow(ax, (30, 42), (41.2, 42), lw=2.1)
    text(ax, 35.6, 44.3, "User events", size=9.3, bbox=True)
    arrow(ax, (41.2, 26), (30, 26), lw=2.1)
    text(ax, 35.6, 23.7, "UI state\nupdates", size=9.3, bbox=True)

    # Business Logic ↔ Local Data
    arrow(ax, (73, 51), (86.2, 51), lw=2.1)
    text(ax, 79.6, 53.3, "SQL\nqueries", size=9.3, bbox=True)
    arrow(ax, (86.2, 44), (73, 44), lw=2.1)
    text(ax, 79.6, 41.7, "Query\nresults", size=9.3, bbox=True)

    # Business Logic ↔ External Services
    arrow(ax, (73, 20), (86.2, 20), lw=2.1)
    text(ax, 79.6, 22.3, "HTTPS\nrequest", size=9.3, bbox=True)
    arrow(ax, (86.2, 13), (73, 13), lw=2.1)
    text(ax, 79.6, 10.7, "JSON\nresponse", size=9.3, bbox=True)

    text(ax, 60, 63.6,
         "MVVM  ·  constructor injection  ·  interfaces at the platform and network boundaries",
         size=9.8, italic=True)
    save(fig, "system-architecture")


# --------------------------------------------------------------------------
# 2. Test pyramid
# --------------------------------------------------------------------------
def pyramid():
    fig, ax = canvas(12, 7.5)
    def half(y):
        return 30 * (70 - y) / 60
    bands = [
        (55, 70, "Manual", RED_FILL, GRAY, INK),
        (40, 55, "Widget & flow tests", BLUE_FILL, BLUE, INK),
        (25, 40, "Controller & unit tests", PURPLE_FILL, PURPLE, INK),
        (10, 25, "Host integration tests", GREEN_FILL, GREEN, INK),
    ]
    for y0, y1, label, fc, ec, tc in bands:
        pts = [(38 - half(y0), y0), (38 + half(y0), y0),
               (38 + half(y1), y1), (38 - half(y1), y1)]
        ax.add_patch(Polygon(pts, closed=True, facecolor=fc, edgecolor=ec,
                             linewidth=1.8, zorder=2))
        size = 11.5 if label == "Manual" else 12.5 if y0 == 40 else 13.5
        text(ax, 38, (y0 + y1) / 2, label, size=size, weight="bold",
             color=tc)
    descs = [
        (72, 59.5, 44, 13.0, "Manual device checks",
         "Install/launch · Android 15\nmigration upgrade · native picker",
         RED_FILL, RED),
        (72, 43.0, 44, 13.0, "Widget and controller flows",
         "Dashboard · reel · import · notes\nstreak · settings",
         BLUE_FILL, BLUE),
        (72, 26.5, 44, 13.0, "Pure logic",
         "Quiz state · streak arithmetic\nparsing · generation",
         PURPLE_FILL, PURPLE),
        (72, 9.0, 44, 14.0, "Host integration",
         "Real SQLite · v1→v4 migrations\nrepository · rollback",
         GREEN_FILL, GREEN),
    ]
    for x, y, w, h, title, body, fc, ec in descs:
        box(ax, x, y, w, h, title, body, title_size=14.0, body_size=9.8,
            align="left", fc=fc, ec=ec)
    ax.annotate("", xy=(4.8, 68), xytext=(4.8, 12),
                arrowprops=dict(arrowstyle="-|>", color=LINE, lw=1.1))
    text(ax, 3.3, 62, "fewer", size=10.5, rotation=90, italic=True)
    text(ax, 3.3, 18, "more", size=10.5, rotation=90, italic=True)
    rbox(ax, 5, 1.0, 111, 4.5, fc=GRAY_FILL, ec=GRAY, lw=1.1, dashed=True)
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
        ax.add_line(Line2D([x, x], [10, 70], color=GRAY, lw=1.0,
                           linestyle="--", zorder=1))
    text(ax, 21.5, 72.3, "ON DEVICE  (offline)", size=12.5, weight="bold",
         color=BLUE)
    text(ax, 64.5, 72.3, "NETWORK  (HTTPS)", size=12.5, weight="bold",
         color=PURPLE)
    text(ax, 103.0, 72.3, "SQLITE  (local)", size=12.5, weight="bold",
         color=GREEN)
    box(ax, 6, 61, 31, 8, "Select 1–10 PDFs", "system file picker",
        title_size=14.5, body_size=10.8, fc=BLUE_FILL, ec=BLUE)
    box(ax, 6, 49, 31, 9, "Extract embedded text", "read_pdf_text  ·  per file",
        title_size=14.5, body_size=10.8, fc=BLUE_FILL, ec=BLUE)
    box(ax, 6, 37, 31, 9, "Combine & cap", "max 60,000 characters",
        title_size=14.5, body_size=10.8, fc=BLUE_FILL, ec=BLUE)
    diamond(ax, 21.5, 27.5, 27, 11, "Internet\navailable?", size=13.2)
    box(ax, 6, 12, 31, 8, "Offline prompt", "block generation  ·  recheck",
        title_size=14.0, body_size=10.5, dashed=True, fc=RED_FILL, ec=RED)
    box(ax, 49, 61, 31, 8, "AI request", "HTTPS  ·  60 s timeout",
        title_size=14.5, body_size=10.8, fc=PURPLE_FILL, ec=PURPLE)
    box(ax, 49, 49, 31, 9, "Validate response", "count · options · answer",
        title_size=14.5, body_size=10.8, fc=PURPLE_FILL, ec=PURPLE)
    box(ax, 49, 37, 31, 9, "Shuffle & dedupe", "MCQ order · duplicate prompts",
        title_size=14.5, body_size=10.8, fc=PURPLE_FILL, ec=PURPLE)
    diamond(ax, 64.5, 27.5, 27, 11, "Save reviewed\nset?", size=13.2)
    box(ax, 49, 12, 31, 8, "Cancel review", "nothing saved",
        title_size=14.0, body_size=10.5, dashed=True, fc=RED_FILL, ec=RED)
    box(ax, 90, 37, 24, 9, "ONE transaction", "set + questions",
        title_size=13.8, body_size=10.4, fc=GREEN_FILL, ec=GREEN)
    box(ax, 90, 24, 24, 7, "Library updated", "dashboard / set",
        title_size=13.5, body_size=10.2, fc=GREEN_FILL, ec=GREEN)
    arrow(ax, (21.5, 61), (21.5, 58.1))
    arrow(ax, (21.5, 49), (21.5, 46.1))
    arrow(ax, (21.5, 37), (21.5, 33.1))
    arrow(ax, (21.5, 22.0), (21.5, 20.1))
    text(ax, 25.5, 21.0, "no", size=9.5, bbox=True)
    poly_arrow(ax, [(35.0, 27.5), (43.0, 27.5), (43.0, 65.0), (48.9, 65.0)])
    text(ax, 39.2, 31.0, "yes", size=9.5, bbox=True)
    arrow(ax, (64.5, 61), (64.5, 58.1))
    arrow(ax, (64.5, 49), (64.5, 46.1))
    arrow(ax, (64.5, 37), (64.5, 33.1))
    arrow(ax, (64.5, 22.0), (64.5, 20.1))
    text(ax, 68.5, 21.0, "no", size=9.5, bbox=True)
    poly_arrow(ax, [(78.0, 27.5), (86.0, 27.5), (86.0, 41.5), (89.9, 41.5)])
    text(ax, 81.2, 31.0, "yes", size=9.5, bbox=True)
    arrow(ax, (102, 37), (102, 31.1))
    text(ax, 102, 22.6, "append uses the same transaction", size=9.8,
         italic=True)
    rbox(ax, 6, 2.2, 108, 6.0, fc=RED_FILL, ec=RED, lw=1.2, dashed=True)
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
        title_size=14.2, body_size=10.4, fc=BLUE_FILL, ec=BLUE)
    diamond(ax, 45, 66.5, 22, 10, "Questions?", size=13.0)
    box(ax, 61, 63, 21, 7, "Add questions", "empty set blocked",
        title_size=13.5, body_size=10.2, dashed=True, fc=GRAY_FILL, ec=GRAY)
    box(ax, 5, 43, 29, 11, "UNANSWERED", "options enabled\nno explanation",
        title_size=14.2, body_size=10.8, fc=BLUE_FILL, ec=BLUE)
    box(ax, 46, 43, 30, 11, "ANSWERED", "option locked · result saved\nhaptic + sound + explanation",
        title_size=14.2, body_size=10.0, fc=GREEN_FILL, ec=GREEN)
    box(ax, 86, 43, 29, 11, "PAGEVIEW", "swipe up / down\nper-page answer map",
        title_size=14.2, body_size=10.8, fc=PURPLE_FILL, ec=PURPLE)
    diamond(ax, 65, 33, 22, 9, "Last page?", size=13.0)
    box(ax, 84, 16, 32, 13, "SESSION SUMMARY", "score · time · missed\nreview · restart · exit",
        title_size=14.2, body_size=10.8, fc=AMBER_FILL, ec=AMBER)
    box(ax, 48, 16, 27, 7, "Review missed", "jump back to the question",
        title_size=13.2, body_size=9.8, fc=TEAL_FILL, ec=TEAL)
    box(ax, 48, 6, 27, 7, "Restart set", "clear answers + results",
        title_size=13.5, body_size=10.2, fc=GRAY_FILL, ec=GRAY)
    box(ax, 84, 4.5, 32, 7, "Back to dashboard", "exit the reel",
        title_size=13.5, body_size=10.2, fc=RED_FILL, ec=RED)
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
    rbox(ax, 5, 0.8, 110, 2.8, fc=GRAY_FILL, ec=GRAY, lw=1.0, dashed=True)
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
        title_size=13.8, body_size=10.8, fc=RED_FILL, ec=RED)
    box(ax, 58, 31, 32, 14, "ACTIVE STREAK", "current = n ≥ 1\nlast completion today or yesterday",
        title_size=13.8, body_size=9.8, fc=GREEN_FILL, ec=GREEN)
    # transitions between states
    arrow(ax, (34, 41), (58, 41), color=GREEN)
    text(ax, 46, 43.3, "complete session (current = 1)", size=8.8)
    arrow(ax, (58, 35), (34, 35), color=RED)
    text(ax, 46, 32.6, "missed day (current = 0)", size=8.8)
    # self loops
    ax.add_patch(FancyArrowPatch((67, 45), (80, 45),
                                connectionstyle="arc3,rad=-1.4",
                                arrowstyle="-|>", mutation_scale=12,
                                lw=1.5, color=GREEN))
    text(ax, 82.5, 51.0, "next day: +1", size=9.0, ha="left", bbox=True)
    ax.add_patch(FancyArrowPatch((80, 31), (67, 31),
                                connectionstyle="arc3,rad=-1.4",
                                arrowstyle="-|>", mutation_scale=12,
                                lw=1.5, color=GRAY))
    text(ax, 82.5, 26.8, "same day: no change", size=9.0, ha="left", bbox=True)
    # rollback note
    rbox(ax, 94, 31, 24, 14, fc=AMBER_FILL, ec=AMBER, lw=1.1, dashed=True)
    text(ax, 106, 40.5, "CLOCK ROLLBACK", size=10.8, weight="bold")
    text(ax, 106, 35.8, "future-dated last\ncompletion is a no-op", size=8.8)
    # rules
    rbox(ax, 24, 10, 76, 6, fc=PURPLE_FILL, ec=PURPLE, lw=1.2)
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
    def table(x, y, w, h, title, rows, header_fill):
        rbox(ax, x, y, w, h, fc=WHITE, ec=GRAY, lw=1.7, rounding=0.4)
        ax.add_patch(Rectangle((x + 0.5, y + h - 4.0), w - 1.0, 3.8,
                               facecolor=header_fill, edgecolor="none",
                               zorder=3))
        text(ax, x + w / 2, y + h - 2.5, title, size=13.5, weight="bold",
             color=INK, zorder=6)
        yy = y + h - 6.2
        for label, kind in rows:
            text(ax, x + 1.1, yy, label, size=9.6, ha="left")
            if kind:
                text(ax, x + w - 1.1, yy, kind, size=8.5, ha="right",
                     italic=True, color=GRAY)
            yy -= 2.55
    table(4, 49, 27, 16, "folders", [
        ("id", "TEXT  PK"), ("name", "TEXT"),
    ], PURPLE_FILL)
    table(40, 46, 37, 22, "study_sets", [
        ("id", "TEXT  PK"), ("title", "TEXT"), ("folder_id", "TEXT  FK"),
        ("source", "TEXT"), ("last_reviewed", "TEXT"), ("created_at", "INTEGER"),
    ], BLUE_FILL)
    table(86, 18, 30, 30, "questions", [
        ("id", "TEXT  PK"), ("set_id", "TEXT  FK"), ("category", "TEXT"),
        ("prompt", "TEXT"), ("type", "TEXT"), ("options_json", "TEXT"),
        ("correct_index", "INTEGER"), ("explanation", "TEXT"), ("position", "INTEGER"),
    ], GREEN_FILL)
    table(4, 9, 31, 24, "notes", [
        ("id", "TEXT  PK"), ("title", "TEXT"), ("body", "TEXT"),
        ("folder_id", "TEXT  FK NULL"), ("content_json", "TEXT NULL"),
        ("created_at", "INTEGER"), ("updated_at", "INTEGER"),
    ], AMBER_FILL)
    table(86, 1, 30, 15, "question_stats", [
        ("question_id", "TEXT  PK/FK"), ("attempts", "INTEGER"),
        ("correct", "INTEGER"), ("last_answered_at", "INTEGER"),
    ], TEAL_FILL)
    # relationship lines (no arrows; cardinality labels carry the meaning)
    ax.add_line(Line2D([31, 40], [57, 57], color=GRAY, lw=1.5))
    text(ax, 35.5, 60.0, "1 \u2192 many", size=8.0, weight="bold", bbox=True)
    text(ax, 35.5, 54.4, "CASCADE", size=8.0, italic=True, bbox=True)
    ax.add_line(Line2D([18, 18], [49, 33], color=GRAY, lw=1.5))
    text(ax, 21.0, 42.0, "1 → many", size=9.4, weight="bold", ha="left", bbox=True)
    text(ax, 21.0, 39.5, "SET NULL", size=8.0, italic=True, ha="left", bbox=True)
    ax.add_line(Line2D([77, 81, 81, 86], [55, 55, 38, 38],
                       color=GRAY, lw=1.5))
    text(ax, 84.0, 57.0, "1 \u2192 many", size=8.0, weight="bold", bbox=True)
    text(ax, 81.5, 51.5, "CASCADE", size=8.0, italic=True, bbox=True)
    ax.add_line(Line2D([101, 101], [18, 16], color=GRAY, lw=1.5))
    text(ax, 99.5, 17.0, "1 : 1", size=8.6, weight="bold", ha="right", bbox=True)
    # schema notes
    rbox(ax, 41, 7, 38, 9, fc=GRAY_FILL, ec=GRAY, lw=1.1, dashed=True)
    text(ax, 60, 13.6, "SQLite schema v5", size=10.4, weight="bold", color=PURPLE)
    text(ax, 60, 10.9, "PRAGMA foreign_keys = ON", size=8.6)
    text(ax, 60, 8.6, "MCQ options are JSON; stats store mastery", size=8.2, italic=True)
    text(ax, 58, 4.2,
         "notes.folder_id may be NULL; deleting a folder keeps the note.",
         size=8.2, italic=True)
    save(fig, "sqlite-data-model")


if __name__ == "__main__":
    architecture()
    pyramid()
    pipeline()
    quiz_flow()
    streak()
    data_model()
