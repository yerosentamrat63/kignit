"""Parse Begena hymn-book string notation into pluck event sequences.

Hymn books write each begena line as space-separated chunks of string digits,
e.g. ``["233-42", "2-42423-15-13", "31-31", "(2x)"]``:

* digits ``1``-``5`` are the five playing strings (book numbering, see
  ``STRING_TO_DEGREE``),
* ``-`` holds the previous pluck for roughly one extra beat,
* a chunk boundary (space) is a short phrase break,
* ``(2x)``, ``/2/``, ``2x`` (alone or glued to the end of a chunk) repeat the
  line or chunk,
* Amharic section words such as ``መሸጋገሪያ`` (bridge) / ``መግቢያ`` (intro) are labels,
* some digits are underlined in the books (recovered from the PDFs by
  ``extract_underlines.py`` into ``data/underlines.json``). 3.6% of digits, almost
  always a single note ending a phrase or line; the books give no legend, so we
  read it as a held / let-ring note and use it for timing only (labels unchanged).
"""
from __future__ import annotations

import json
import re
from dataclasses import dataclass
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
HYMNS_JSON = REPO / "assets" / "data" / "begena_hymns.json"

# Book string number -> scale-degree index (0 = tonic). Matches the app's
# traditional ordering (lib/core/begena_string_extractor.dart: [2,3,1,5,4]),
# i.e. ascending physical order 2,3,1,5,4.
STRING_TO_DEGREE = {2: 0, 3: 1, 1: 2, 5: 3, 4: 4}
DEGREE_TO_STRING = {v: k for k, v in STRING_TO_DEGREE.items()}

# Semitone intervals of the five strings, per kignit (ascending from tonic).
KIGNIT_INTERVALS = {
    # Same five pitches as tizita, but string 2 sits on a different one, so string 1
    # is a semitone higher than in tizita. Measured on 17 real recordings of hymns the
    # books call selamta (RESULTS.md); the app still has [0, 2, 4, 7, 9].
    "selamta": [0, 2, 5, 7, 9],
    "tizita": [0, 2, 4, 7, 9],
    "tizita_minor": [0, 2, 3, 7, 8],
    "anchihoye": [0, 1, 5, 6, 9],
    "ambassel": [0, 1, 5, 7, 8],
    "bati": [0, 4, 5, 7, 11],
    "bati_minor": [0, 3, 5, 7, 10],
}

_REPEAT_RE = re.compile(r"[（(/]?\s*(\d+)\s*x?\s*[)）/]|^(\d)x$")


@dataclass
class Event:
    """One symbolic event. kind: 'pluck' | 'hold' | 'chunk' | 'line'."""

    kind: str
    string: int = 0
    held: bool = False  # underlined in the book


def _split_repeat(tok: str) -> tuple[str, int]:
    """Strip a trailing repeat marker; return (core, repeat_count)."""
    tok = tok.strip()
    m = re.search(r"[（(/]\s*(\d+)\s*x?\s*[)）/]\s*\S*$", tok)
    if m:
        return tok[: m.start()], int(m.group(1))
    m = re.fullmatch(r"(\d)x", tok)
    if m:
        return "", int(m.group(1))
    return tok, 1


def parse_line(chunks: list[str], masks: list[str] | None = None) -> list[Event]:
    """Convert one notated line (list of chunks) into events, expanding repeats.

    A repeat marker on its own repeats the whole line so far; one glued to a
    chunk repeats that chunk. ``masks`` (one '0'/'1' string per chunk, one char
    per digit) marks underlined digits.
    """
    events: list[Event] = []
    line_repeat = 1
    for ci, raw in enumerate(chunks):
        mask = masks[ci] if masks and ci < len(masks) else ""
        core, rep = _split_repeat(raw)
        core = re.sub(r"[^\d\-]", "", core)  # drop Amharic labels etc.
        core = re.sub(r"[^1-5\-]", "", core)
        if not core:
            if rep > 1:
                line_repeat = max(line_repeat, min(rep, 4))
            continue
        chunk_events = []
        di = 0
        for ch in core:
            if ch == "-":
                chunk_events.append(Event("hold"))
            else:
                held = di < len(mask) and mask[di] == "1"
                chunk_events.append(Event("pluck", int(ch), held))
                di += 1
        for _ in range(min(rep, 4)):
            events.extend(chunk_events)
            events.append(Event("chunk"))
    out: list[Event] = []
    for _ in range(line_repeat):
        out.extend(events)
    if out:
        out.append(Event("line"))
    return out


def string_sequence(events: list[Event]) -> list[int]:
    return [e.string for e in events if e.kind == "pluck"]


DATA_DIR = Path(__file__).resolve().parent / "data"


def load_notated_songs(underlines: bool = True, variants: bool = True) -> list[dict]:
    """Return songs that carry string notation, with parsed events per line.

    ``events``: lines of the app's JSON version (underline marks attached when
    ``data/underlines.json`` exists). ``variant_events``: other books' notation
    of the same hymn when it differs (``data/notation_variants.json``).
    """
    data = json.loads(HYMNS_JSON.read_text(encoding="utf-8"))
    ul_path, var_path = DATA_DIR / "underlines.json", DATA_DIR / "notation_variants.json"
    ul = json.loads(ul_path.read_text(encoding="utf-8")) if underlines and ul_path.exists() else {}
    fix_path = DATA_DIR / "kignit_fixes.json"
    fixes = json.loads(fix_path.read_text(encoding="utf-8"))["fixes"] if fix_path.exists() else {}
    var = json.loads(var_path.read_text(encoding="utf-8")) if variants and var_path.exists() else {}
    songs = []
    for s in data["songs"]:
        if not s.get("strings"):
            continue
        masks = ul.get(s["id"]) or [None] * len(s["strings"])
        lines = [parse_line(l, m) for l, m in zip(s["strings"], masks)]
        lines = [l for l in lines if string_sequence(l)]
        if not lines:
            continue
        alt = []
        for v in var.get(s["id"], []):
            vl = [l for l in (parse_line(x) for x in v["strings"]) if string_sequence(l)]
            if vl:
                alt.append(vl)
        if s["id"] in fixes:
            s = {**s, "kignit": fixes[s["id"]]["kignit"]}
        songs.append({**s, "events": lines, "variant_events": alt})
    return songs


def transition_counts(songs: list[dict]) -> dict:
    """Bigram counts over string numbers (for sampling extra random phrases)."""
    import numpy as np

    c = np.ones((6, 6))  # index 0 = line start; add-one smoothing
    for s in songs:
        for line in s["events"]:
            prev = 0
            for st in string_sequence(line):
                c[prev, st] += 1
                prev = st
    return c


if __name__ == "__main__":
    import sys

    sys.stdout.reconfigure(encoding="utf-8")  # Amharic on a Windows console
    songs = load_notated_songs()
    n_plucks = sum(len(string_sequence(l)) for s in songs for l in s["events"])
    print(f"{len(songs)} notated songs, {sum(len(s['events']) for s in songs)} lines, {n_plucks} plucks (repeats expanded)")
    s = songs[0]
    print(s["id"], s["strings"][0], "->", string_sequence(s["events"][0]))
    for t in ["(2x)", "2(2x)", "33-3(4x)", "/2x/አዝማች", "423111-422-2（2x）", "5/2/", "2x", "መሸጋገሪያ135-5"]:
        print(repr(t), _split_repeat(t), string_sequence(parse_line([t])))
