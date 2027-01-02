"""Recover the underline marks in the hymn books' string notation.

Plain text extraction (tool/parse_begena_pdfs.py) drops underlines, but the
books underline some digit groups (e.g. ``4245 3̲1̲3̲ 15423 312 4̲5̲``), consistently
across books. This reads the PDFs' vector drawings, marks every digit that sits
on a thin horizontal rule, and writes one mask per notated line of
``assets/data/begena_hymns.json``:

    data/underlines.json  {song_id: [[chunk_mask, ...], ...]}   # '1' = underlined digit

Lines that cannot be matched to the PDFs get ``null``.

    python3 extract_underlines.py MEZMURS_DIR
"""
from __future__ import annotations

import collections
import glob
import json
import re
import sys
from pathlib import Path

import fitz  # PyMuPDF

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[1]
BOOK_FILES = {
    "begena1": "Begena (1).pdf",
    "qutr3": "የበገና መዝሙር ቁጥር (3).pdf",
    "kignitBook": "የበገና_መዝሙሮች_ከቁጥሮቻቸውና_ከቅኝታቸው_ጋር.pdf",
}


def page_rules(page):
    segs = []
    for dr in page.get_drawings():
        for it in dr["items"]:
            if it[0] == "l" and abs(it[1].y - it[2].y) < 0.6:
                segs.append((min(it[1].x, it[2].x), max(it[1].x, it[2].x), it[1].y))
            elif it[0] == "re" and it[1].height < 2 and it[1].width < 250:
                segs.append((it[1].x0, it[1].x1, it[1].y1))
    return segs


def digit_lines(pdf_path: str):
    """Yield (digits_only, mask) for every notation line in the PDF."""
    doc = fitz.open(pdf_path)
    for page in doc:
        segs = page_rules(page)
        for b in page.get_text("rawdict")["blocks"]:
            for line in b.get("lines", []):
                chars = [c for s in line["spans"] for c in s["chars"]]
                txt = "".join(c["c"] for c in chars)
                if len(re.findall(r"[1-5]", txt)) < 3 or len(re.findall(r"[\u1200-\u137F]", txt)) > 8:
                    continue
                digs, mask = "", ""
                for c in chars:
                    if c["c"] not in "12345":
                        continue
                    x0, _, x1, y1 = c["bbox"]
                    cx = (x0 + x1) / 2
                    ul = any(a - 0.5 <= cx <= b_ + 0.5 and y1 - 4 <= y <= y1 + 4 for a, b_, y in segs)
                    digs += c["c"]
                    mask += "1" if ul else "0"
                if len(digs) >= 3:
                    yield digs, mask


def main():
    mez = Path(sys.argv[1] if len(sys.argv) > 1 else REPO / "Mezmurs")
    maps = {}
    for book, fn in BOOK_FILES.items():
        m = collections.defaultdict(collections.Counter)
        for digs, mask in digit_lines(str(mez / fn)):
            m[digs][mask] += 1
        maps[book] = {k: v.most_common(1)[0][0] for k, v in m.items()}
        n_ul = sum(1 for v in maps[book].values() if "1" in v)
        print(f"{book}: {len(maps[book])} distinct notation lines, {n_ul} with underlines")

    songs = json.loads((REPO / "assets" / "data" / "begena_hymns.json").read_text(encoding="utf-8"))["songs"]
    out, matched, total = {}, 0, 0
    for s in songs:
        if not s["strings"]:
            continue
        lines = []
        for chunks in s["strings"]:
            digs = "".join(re.sub(r"\(\d+x?\)|/\d+x?/|[（(]\d+x?[)）]", "", c) for c in chunks)
            digs = re.sub(r"[^1-5]", "", digs)
            total += 1
            mask = maps.get(s["book"], {}).get(digs) or next((maps[b][digs] for b in maps if digs in maps[b]), None)
            if mask is None:
                lines.append(None)
                continue
            matched += 1
            # split the line mask back into per-chunk masks
            per, k = [], 0
            for c in chunks:
                n = len(re.sub(r"[^1-5]", "", re.sub(r"\(\d+x?\)|/\d+x?/|[（(]\d+x?[)）]", "", c)))
                per.append(mask[k : k + n])
                k += n
            lines.append(per)
        out[s["id"]] = lines
    (HERE / "data" / "underlines.json").write_text(json.dumps(out, ensure_ascii=False, indent=0), encoding="utf-8")
    print(f"matched {matched}/{total} notated lines to the PDFs -> data/underlines.json")


if __name__ == "__main__":
    main()
