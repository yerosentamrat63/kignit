#!/usr/bin/env python3
"""
Parse all 4 Begena PDF books in Mezmurs/ into assets/data/begena_hymns.json.
Handles:
  1. Begena (1).pdf — TOC + body with string tabs
  2. ቤተ-ዕንዚራ የበገና መዝሙሮች ጥራዝ-1.pdf — TOC with Zemari/Kignit/Ge'ez pages + body
  3. የበገና መዝሙር ቁጥር (3).pdf — numbered songs + string tabs
  4. የበገና_መዝሙሮች_ከቁጥሮቻቸውና_ከቅኝታቸው_ጋር.pdf — Visual-Ge'ez codepoint repair + tabs
"""

import collections
import glob
import json
import os
import re
import sys
import fitz  # PyMuPDF

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MEZMUR_DIR = os.path.join(ROOT, "Mezmurs")
OUT_PATH = os.path.join(ROOT, "assets", "data", "begena_hymns.json")

# ---------------------------------------------------------------------------
# Visual-Ge'ez ToUnicode fix for PDF 4 (Nyala shifted font mapping)
# ---------------------------------------------------------------------------
def fix_pdf4_text(text: str) -> str:
    # Protect rare legitimately-unshifted words if present before range shift
    # (verified across the entire PDF: 0x1207..0x120F, 0x12D7..0x12DE,
    #  0x12EF..0x12F6, 0x1347..0x134D, 0x12CF, 0x130F, 0x12AF, 0x12E7).
    placeholders = {
        "መዝሙር": "\uE001",
        "ተዋሕዶት": "\uE002",
        "አንዶን": "\uE003",
        "ከጎኑ": "\uE004",
        "ጎኑን": "\uE005",
    }
    for k, v in placeholders.items():
        text = text.replace(k, v)

    out = []
    for ch in text:
        cp = ord(ch)
        if 0x1207 <= cp <= 0x120F:
            out.append(chr(cp + 1))
        elif cp == 0x12AF:
            out.append("ኵ")
        elif cp == 0x12CF:
            out.append("ዐ")
        elif 0x12D7 <= cp <= 0x12DE:
            out.append(chr(cp + 1))
        elif cp == 0x12E7:
            out.append("ዥ")
        elif 0x12EF <= cp <= 0x12F6:
            out.append(chr(cp + 1))
        elif cp == 0x130F:
            out.append("ጐ")
        elif 0x1347 <= cp <= 0x134D:
            out.append(chr(cp + 1))
        else:
            out.append(ch)
    res = "".join(out)
    # Restore protected tokens (and refine አንዷን)
    res = res.replace("\uE001", "መዝሙር")
    res = res.replace("\uE002", "ተዋሕዶት")
    res = res.replace("\uE003", "አንዷን")
    res = res.replace("\uE004", "ከጎኑ")
    res = res.replace("\uE005", "ጎኑን")
    return res


# ---------------------------------------------------------------------------
# Ge'ez numeral parser
# ---------------------------------------------------------------------------
GEEZ_VALS = {
    "፩": 1, "፪": 2, "፫": 3, "፬": 4, "፭": 5,
    "፮": 6, "፯": 7, "፰": 8, "፱": 9,
    "፲": 10, "፳": 20, "፴": 30, "፵": 40, "፶": 50,
    "፷": 60, "፸": 70, "፹": 80, "፺": 90,
    "፻": 100, "፼": 10000,
}


def parse_geez_numeral(s: str):
    s = s.strip()
    if not s or not all(c in GEEZ_VALS for c in s):
        return None
    total = 0
    cur = 0
    for ch in s:
        v = GEEZ_VALS[ch]
        if v == 100 or v == 10000:
            total += (cur if cur else 1) * v
            cur = 0
        else:
            cur += v
    return total + cur


# ---------------------------------------------------------------------------
# Ethiopic transliteration (Amharic -> clean English phonetics)
# ---------------------------------------------------------------------------
ETHIOPIC_BASE = {
    0x1200: "h",  # ሀ
    0x1208: "l",  # ለ
    0x1210: "h",  # ሐ
    0x1218: "m",  # መ
    0x1220: "s",  # ሠ
    0x1228: "r",  # ረ
    0x1230: "s",  # ሰ
    0x1238: "sh", # ሸ
    0x1240: "q",  # ቀ
    0x1260: "b",  # በ
    0x1268: "v",  # ቨ
    0x1270: "t",  # ተ
    0x1278: "ch", # ቸ
    0x1280: "h",  # ኀ
    0x1290: "n",  # ነ
    0x1298: "gn", # ኘ
    0x12A0: "",   # አ
    0x12A8: "k",  # ከ
    0x12B8: "h",  # ኸ
    0x12C8: "w",  # ወ
    0x12D0: "",   # ዐ
    0x12D8: "z",  # ዘ
    0x12E0: "zh", # ዠ
    0x12E8: "y",  # የ
    0x12F0: "d",  # ደ
    0x1300: "j",  # ጀ
    0x1308: "g",  # ገ
    0x1320: "t",  # ጠ
    0x1328: "ch", # ጨ
    0x1330: "p",  # ጰ
    0x1338: "ts", # ጸ
    0x1340: "ts", # ፀ
    0x1348: "f",  # ፈ
    0x1350: "p",  # ፐ
}
ORDER_VOWELS = ["e", "u", "i", "a", "e", "", "o", "wa"]
GLOTTAL_VOWELS = ["a", "u", "i", "a", "e", "e", "o", "wa"]


def transliterate(text: str) -> str:
    if not text:
        return ""
    # Replace Ethiopic punctuation
    text = text.replace("፡", " ").replace("።", " ").replace("፣", " ").replace("፤", " ")
    out = []
    for ch in text:
        cp = ord(ch)
        if 0x1200 <= cp <= 0x1357:
            base = cp & ~0x7
            order = cp & 0x7
            # Labiovelars like ቈ, ኰ, ጐ
            if cp in (0x1248, 0x12B0, 0x1310):
                out.append({0x1248: "qwe", 0x12B0: "kwe", 0x1310: "gwe"}[cp])
                continue
            if cp in (0x124A, 0x12B2, 0x1312):
                out.append({0x124A: "qwi", 0x12B2: "kwi", 0x1312: "gwi"}[cp])
                continue
            if cp in (0x124B, 0x12B3, 0x1313):
                out.append({0x124B: "qwa", 0x12B3: "kwa", 0x1313: "gwa"}[cp])
                continue
            if cp in (0x124D, 0x12B5, 0x1315):
                out.append({0x124D: "qwe", 0x12B5: "kwe", 0x1315: "gwe"}[cp])
                continue
            cons = ETHIOPIC_BASE.get(base)
            if cons is not None:
                v = GLOTTAL_VOWELS[order] if cons == "" else ORDER_VOWELS[order]
                if base in (0x1200, 0x1210, 0x1280) and order == 0:
                    v = "ha"
                    cons = ""
                if cp == 0x12ED:  # ይ -> yi
                    v = "i"
                out.append(cons + v)
                continue
        out.append(ch)
    raw = re.sub(r"\s+", " ", "".join(out)).strip()
    # Title-case words nicely
    return " ".join(w[:1].upper() + w[1:] if w else "" for w in raw.split(" "))


# ---------------------------------------------------------------------------
# Normalization helpers: Kignit, Zemari, Strings detection, Dedupe keys
# ---------------------------------------------------------------------------
def map_kignit(raw: str) -> str:
    """The kignit named in `raw`, or "unknown". Never guess one."""
    s = raw.strip().lower()
    # Tizita & Wanen are the same Begena kignit; Anchihoye & Sile Chernetih are the same.
    if "ሰላምታ" in s or "ሠላምታ" in s or "selamta" in s:
        return "selamta"
    minor = "ንዑስ" in s
    if "ትዝታ" in s or "ትዜታ" in s or "ዋኔን" in s or "tizita" in s or "wanen" in s:
        return "tizitaMinor" if minor else "tizita"
    if (
        "አንቺሆዬ" in s
        or "አንቺ ሆዬ" in s
        or "ቸርነት" in s
        or "ስለ ቸርነት" in s
        or "ስለቸርነት" in s
        or "anchihoye" in s
        or "chernet" in s
    ):
        return "anchihoye"
    if "አምባሰል" in s or "ambassel" in s:
        return "ambassel"
    if "ባቲ" in s or "bati" in s:
        return "batiMinor" if minor else "bati"
    return "unknown"


ZEMARI_ALIASES = [
    ("አለሙ አጋ", "መጋቤ ስብሐት ዓለሙ አጋ"),
    ("አለሙአጋ", "መጋቤ ስብሐት ዓለሙ አጋ"),
    ("ዓለሙ አጋ", "መጋቤ ስብሐት ዓለሙ አጋ"),
    ("ተሰማ", "አለቃ ተሰማ ወልደ አማኑኤል"),
    ("ይልማ ኃይሉ", "ሊቀ መዘምራን ይልማ ኃይሉ"),
    ("ይልማኃይሉ", "ሊቀ መዘምራን ይልማ ኃይሉ"),
    ("ይልማ ኃይለ", "ሊቀ መዘምራን ይልማ ኃይሉ"),
    ("ኪነጥበብ", "ሊቀ መዘምራን ኪነጥበብ ወ/ቂርቆስ"),
    ("ኪ/ጥበብ", "ሊቀ መዘምራን ኪነጥበብ ወ/ቂርቆስ"),
    ("ዘርፉ ደምሴ", "ዘማሪ ዘርፉ ደምሴ"),
    ("አቤል ተስፋዬ", "ዘማሪ አቤል ተስፋዬ"),
    ("አቤል", "ዘማሪ አቤል ተስፋዬ"),
    ("ሶስና", "ዘማሪት ሶስና ገ/ኢየሱስ"),
    ("ገነት አለማየሁ", "ዘማሪት ገነት አለማየሁ"),
    ("ታደለ", "ዘማሪ ታደለ"),
    ("ታፈሰ", "ዘማሪ ታፈሰ ተስፋዬ"),
    ("ፋንታሁን", "ዘማሪ ፋንታሁን"),
    ("እንግዳወርቅ", "ዘማሪ እንግዳወርቅ በቀለ"),
    ("የትምወርቅ", "ዘማሪት የትምወርቅ"),
    ("ትምወርቅ", "ዘማሪት የትምወርቅ"),
    ("ቴዎድሮስ ዮሴፍ", "ሊቀ መዘምራን ቴዎድሮስ ዮሴፍ"),
    ("መቅደላዊት ንጋቱ", "ዘማሪት መቅደላዊት ንጋቱ"),
    ("ሰሎሞን ምንውየለት", "ዘማሪ ዲ/ን ሰሎሞን ምንውየለት"),
    ("ዳግማዊ ደርቤ", "ዘማሪ ዲ/ን ዳግማዊ ደርቤ"),
    ("ዮሐንስ", "ዘማሪ ዲ/ን ዮሐንስ"),
    ("ቴዎድሮስ ቦጋለ", "ዘማሪ ቴዎድሮስ ቦጋለ"),
    ("ማርታ", "ዘማሪት ማርታ ኃ/ሥላሴ"),
    ("ዘውዱ", "ዘማሪ ዘውዱ ጌታቸው"),
    ("ሲሳይ ደምሴ", "ዘማሪ ሲሳይ ደምሴ"),
    ("አለማየሁ ፋንታ", "ዘማሪ አለማየሁ ፋንታ"),
    ("አለማየሁ ፈንታ", "ዘማሪ አለማየሁ ፋንታ"),
    ("አዳነች አስፋው", "ዘማሪት አዳነች አስፋው"),
    ("መገርሳ በቀለ", "ዘማሪ ዲ/ን መገርሳ በቀለ"),
    ("በሱፍቃድ አንዳርጋቸው", "ዘማሪ ዲ/ን በሱፍቃድ አንዳርጋቸው"),
    ("ማኅበረ ቅዱሳን", "ማኅበረ ቅዱሳን"),
    ("ማኅበረቅዱሳን", "ማኅበረ ቅዱሳን"),
    ("ማ.ቅዱሳን", "ማኅበረ ቅዱሳን"),
    ("ማ/ቅ", "ማኅበረ ቅዱሳን"),
    ("ተዋሕዶ", "ተዋሕዶ ዝማሬ"),
]


def normalize_zemari(raw: str) -> str:
    if not raw:
        return ""
    s = raw.strip("()[]/\\ \t-:")
    if "ቅኝት" in s or s in ("የሠርግ", "ሠርግ", "በእንተ", "ዘዘወትር"):
        return ""
    s = re.sub(r"[\s.\-]*?(ቁጥር|ቁ)[\s.\-]*?[፩-፼0-9]+", "", s)
    s = re.sub(r"\bበገና\b", "", s)
    s = re.sub(r"^የ", "", s)
    s = re.sub(r"መዝሙሮ?ች$", "", s)
    s = re.sub(r"\s+", " ", s).strip()
    if not s:
        return ""
    for needle, canon in ZEMARI_ALIASES:
        if needle in s:
            return canon
    # Prefix cleanup
    s = re.sub(r"^(መ/ስብሐት|ሉ/መ|ሊ/መ|ሊቀ መዘምራን|ዘማሪት|ዘማሪ|ዲ/ን)\s*", r"\1 ", s).strip()
    if len(s) < 3 or s in ("የሠርግ", "ሠርግ", "በእንተ", "ዘዘወትር"):
        return ""
    return s


def is_string_line(line: str) -> bool:
    s = line.strip()
    if not s:
        return False
    # Remove known labels like መሸጋገሪያ / አዝ / መግቢያ
    cleaned = re.sub(r"(መሸጋገሪያ|መግቢያ|አዝማች|ድግግሞሽ|[\s\-–—:,.*()\[\]/\\xX×፪፫፬፭፩])", "", s)
    # Must be only digits 1-5 (and maybe '0' or '6' rarely, allow 1-5) and len >= 3
    if len(cleaned) >= 3 and re.fullmatch(r"[1-5]+", cleaned):
        return True
    # Also allow "33 22" style with prefix
    digits = re.findall(r"[1-5]", s)
    alpha_eth = re.findall(r"[\u1200-\u1357]", re.sub(r"(መሸጋገሪያ|መግቢያ|ድግግሞሽ|ቁ|ቁጥር|ቅኝት|በገና|አዝ)", "", s))
    if len(digits) >= 4 and len(alpha_eth) == 0:
        return True
    return False


def parse_string_tokens(line: str):
    s = line.strip()
    # Keep prefix label like መሸጋገሪያ if present as first token? Better strip colon/dash
    s = re.sub(r"^(መሸጋገሪያ|መግቢያ)\s*[-–—:]\s*", "", s)
    tokens = [t.strip() for t in re.split(r"\s+", s) if t.strip()]
    return tokens


HOMOPHONE_MAP = str.maketrans({
    "ሐ": "ሀ", "ሑ": "ሁ", "ሒ": "ሂ", "ሓ": "ሃ", "ሔ": "ሄ", "ሕ": "ህ", "ሖ": "ሆ",
    "ኀ": "ሀ", "ኁ": "ሁ", "ኂ": "ሂ", "ኃ": "ሃ", "ኄ": "ሄ", "ኅ": "ህ", "ኾ": "ሆ",
    "ሠ": "ሰ", "ሡ": "ሱ", "ሢ": "ሲ", "ሣ": "ሳ", "ሤ": "ሴ", "ሥ": "ስ", "ሦ": "ሶ",
    "ዐ": "አ", "ዑ": "ኡ", "ዒ": "ኢ", "ዓ": "ኣ", "ዔ": "ኤ", "ዕ": "እ", "ዖ": "ኦ",
    "ፀ": "ጸ", "ፁ": "ጹ", "ፂ": "ጺ", "ጻ": "ጻ", "ፄ": "ጼ", "ፅ": "ጽ", "ጾ": "ጾ",
    "ኣ": "አ",
})


def norm_key(text: str) -> str:
    s = re.sub(r"\([^)]*\)|/[^/]*/", "", text)
    s = re.sub(r"\b(ቁጥር|ቁ)\s*[፩-፼0-9]+", "", s)
    s = re.sub(r"[\s\d፩-፼.,:;!?\-–—/\\()'\"“”‘’]+", "", s)
    return s.translate(HOMOPHONE_MAP)


def compute_level(strings_lines, lyrics_lines) -> int:
    if strings_lines:
        n = len(strings_lines)
        dashes = sum(tok.count("-") for row in strings_lines for tok in row)
        if n <= 3 and dashes <= 3:
            return 1
        if n <= 6 and dashes <= 10:
            return 2
        return 3
    n_lyr = len(lyrics_lines)
    if n_lyr <= 12:
        return 1
    if n_lyr <= 24:
        return 2
    return 3


def clean_lyric_line(line: str) -> str:
    s = re.sub(r"\s+", " ", line).strip()
    return s


def filter_meta_lines(lines):
    out = []
    for l in lines:
        s = l.strip()
        if not s:
            continue
        # Skip standalone page numbers (digits or single Ge'ez page numbers if tiny)
        if re.fullmatch(r"\d{1,3}", s):
            continue
        if s in ("የበገና መዝሙሮች", "ማውጫ", "Contents"):
            continue
        out.append(s)
    return out


# ---------------------------------------------------------------------------
# PARSER 1: Begena (1).pdf
# ---------------------------------------------------------------------------
def parse_book1(path: str):
    doc = fitz.open(path)
    # 1. Parse TOC on pages 0..3
    toc_entries = []  # (title, zemari, book_page)
    cur_zemari = ""
    pending_line = ""
    for pno in range(4):
        for raw in doc[pno].get_text("text").splitlines():
            line = raw.strip()
            if not line or line in ("i", "ii", "iii", "iv", "Contents"):
                continue
            m = re.match(r"^(.*?)\s*\.{3,}\s*(\d+)\s*$", line)
            if not m:
                # Track multi-line or standalone section headers
                if "ቅኝት" in line:
                    pass
                elif "ዘማሪ" in line and not re.search(r"\.{3,}", line):
                    cur_zemari = normalize_zemari(line)
                else:
                    pending_line = line
                continue
            label = (pending_line + " " + m.group(1)).strip() if pending_line else m.group(1).strip()
            pending_line = ""
            page = int(m.group(2))
            # The first sections are kignits, the later ones singers, so a
            # section's kignit must not carry on. Each hymn has its own label.
            if "ቅኝት" in label:
                continue
            if re.match(r"^(ዘማሪ|ዘማሪት|ሊቀ)\s+", label) and "(" not in label and "/" not in label:
                cur_zemari = normalize_zemari(label)
                continue
            # Extract inline (Zemari) or /Zemari/
            zem = cur_zemari
            title = label
            pm = re.search(r"\(([^)]+)\)\s*$|/([^/]+)/\s*$", title)
            if pm:
                zraw = pm.group(1) or pm.group(2)
                nz = normalize_zemari(zraw)
                if nz:
                    zem = nz
                title = title[:pm.start()].strip()
            toc_entries.append({
                "title": title,
                "heading": re.sub(r"\s", "", label),
                "zemari": zem,
                "book_page": page,
            })

    # Build continuous line stream from pages 4..len-1 (PDF idx = 3 + book_page)
    page_lines = []  # (book_page, line_text)
    for idx in range(4, len(doc)):
        bpage = idx - 3
        lines = [l.strip() for l in doc[idx].get_text("text").splitlines() if l.strip()]
        # Skip leading page number
        if lines and re.fullmatch(r"\d{1,3}", lines[0]):
            lines = lines[1:]
        for l in lines:
            page_lines.append((bpage, l))

    # Locate each TOC entry in page_lines around its book_page
    hits = []
    cursor = 0
    for entry in toc_entries:
        tkey = norm_key(entry["title"])
        bpage = entry["book_page"]
        # The whole heading first: a title alone also matches lyric lines.
        found_idx = next(
            (
                i
                for i in range(cursor, len(page_lines))
                if abs(page_lines[i][0] - bpage) <= 1
                and re.sub(r"\s", "", page_lines[i][1]) == entry["heading"]
            ),
            None,
        )
        for i in range(cursor, len(page_lines)):
            if found_idx is not None:
                break
            lp, lt = page_lines[i]
            if lp < bpage - 1:
                continue
            if lp > bpage + 2:
                break
            lkey = norm_key(lt)
            if tkey and (lkey.startswith(tkey) or tkey in lkey) and len(lt) < 95:
                found_idx = i
                break
        if found_idx is None:
            # Widen search slightly from cursor
            for i in range(cursor, min(cursor + 250, len(page_lines))):
                lp, lt = page_lines[i]
                lkey = norm_key(lt)
                if tkey and len(tkey) >= 4 and lkey.startswith(tkey) and len(lt) < 95:
                    found_idx = i
                    break
        if found_idx is not None:
            hits.append((found_idx, entry))
            cursor = found_idx + 1

    songs = []
    for k, (start_i, entry) in enumerate(hits):
        end_i = hits[k + 1][0] if k + 1 < len(hits) else len(page_lines)
        block = [page_lines[j][1] for j in range(start_i + 1, end_i)]
        kignit = "unknown"
        strings = []
        lyrics = []
        for ln in filter_meta_lines(block):
            if "ቅኝት" in ln and not strings and not lyrics:
                kignit = map_kignit(ln)  # often printed with nothing after it
                continue
            if re.match(r"^(ዘማሪ|ዘማሪት|ሊቀ መዘምራን|አዘጋጅ|ማኅበረ)\b", ln) and len(ln) < 40 and not strings and not lyrics:
                continue
            if re.fullmatch(r"\S+(\s*/\s*\S+)?\s*ቅኝት", ln):
                continue  # heading of the next section
            if is_string_line(ln):
                strings.append(parse_string_tokens(ln))
            else:
                lyrics.append(clean_lyric_line(ln))
        if not lyrics and not strings:
            continue
        songs.append({
            "title": entry["title"].strip(),
            "zemari": entry["zemari"],
            "kignit": kignit,
            "book": "begena1",
            "page": entry["book_page"],
            "strings": strings,
            "lyrics": lyrics,
        })
    return songs


# ---------------------------------------------------------------------------
# PARSER 2: ቤተ-ዕንዚራ የበገና መዝሙሮች ጥራዝ-1.pdf
# ---------------------------------------------------------------------------
def parse_book2(path: str):
    doc = fitz.open(path)
    toc_entries = []
    cur_zemari = ""
    for pno in range(6, 23):
        lines = [l.strip() for l in doc[pno].get_text("text").splitlines() if l.strip()]
        i = 0
        while i < len(lines):
            ln = lines[i]
            if ln.startswith("\uf09a") or (ln.startswith("የ") and ("መዝሙር" in ln or "መዝሙሮች" in ln) and "---" not in ln):
                zraw = ln.lstrip("\uf09a ").strip()
                nz = normalize_zemari(zraw)
                if nz:
                    cur_zemari = nz
                i += 1
                continue
            m = re.match(r"^([፩-፼0-9]+)\)\s*(.+?)\s*-{2,}\s*(.+)$", ln)
            if m:
                title = m.group(2).strip()
                kignit = map_kignit(m.group(3).strip())
                page_num = None
                if i + 1 < len(lines):
                    p = parse_geez_numeral(lines[i + 1])
                    if p is not None:
                        page_num = p
                        i += 1
                if page_num is not None:
                    toc_entries.append({
                        "num": m.group(1),
                        "title": title,
                        "zemari": cur_zemari,
                        "kignit": kignit,
                        "book_page": page_num,
                    })
            i += 1

    # Flatten body pages from index 23..end (book_page = idx - 22)
    page_lines = []
    for idx in range(23, len(doc)):
        bpage = idx - 22
        lines = [l.strip() for l in doc[idx].get_text("text").splitlines() if l.strip()]
        for l in lines:
            if l == "የበገና መዝሙሮች":
                continue
            # Drop page footer Ge'ez numeral
            if parse_geez_numeral(l) == bpage:
                continue
            page_lines.append((bpage, l))

    hits = []
    cursor = 0
    for entry in toc_entries:
        tkey = norm_key(entry["title"])
        bpage = entry["book_page"]
        found_idx = None
        for i in range(cursor, len(page_lines)):
            lp, lt = page_lines[i]
            if lp < bpage - 1:
                continue
            if lp > bpage + 2:
                break
            m = re.match(r"^[፩-፼0-9]+[\.)]\s*(.+)$", lt)
            cand = m.group(1) if m else lt
            ckey = norm_key(cand)
            if tkey and (ckey.startswith(tkey) or tkey in ckey) and len(lt) < 90:
                found_idx = i
                break
        if found_idx is None:
            # Fallback: start of bpage first numbered heading
            for i in range(cursor, len(page_lines)):
                lp, lt = page_lines[i]
                if lp == bpage and re.match(r"^[፩-፼0-9]+\.\s+", lt):
                    found_idx = i
                    break
        if found_idx is not None:
            hits.append((found_idx, entry))
            cursor = found_idx + 1

    songs = []
    for k, (start_i, entry) in enumerate(hits):
        end_i = hits[k + 1][0] if k + 1 < len(hits) else len(page_lines)
        block = [page_lines[j][1] for j in range(start_i + 1, end_i)]
        lyrics = []
        strings = []
        for ln in filter_meta_lines(block):
            if ln.startswith("☝") or (ln.startswith("የ") and ln.endswith("መዝሙሮች") and len(ln) < 60):
                continue
            if is_string_line(ln):
                strings.append(parse_string_tokens(ln))
            else:
                lyrics.append(clean_lyric_line(ln))
        if not lyrics:
            continue
        songs.append({
            "title": entry["title"].strip(),
            "zemari": entry["zemari"],
            "kignit": entry["kignit"],
            "book": "beteEnzira",
            "page": entry["book_page"],
            "strings": strings,
            "lyrics": lyrics,
        })
    return songs


KIGNIT_LABEL = re.compile(r"ቅኝት\s*[-–—:]\s*(.*)$")
KIGNIT_NAME_ONLY = re.compile(
    r"^[\s()/\-–—]*(ሰላምታ|ሠላምታ|ትዝታ|ትዜታ|ዋኔን|አንቺ\s*ሆዬ|(ስለ\s*)?ቸርነት|አምባሰል|ባቲ)[\s()/\-–—]*$"
)
# Words the numbered books print after the title: occasion, not title.
TITLE_OCCASION = re.compile(r"\s*[-–—]?\s*(መዝሙር(\s+ዘ\S+)?|መዝሙረ\s*ንስሐ.*|በእንተ(\s+\S+.*)?|ዘዘወትር.*)$")


def strip_title_occasion(title: str) -> str:
    while True:
        short = TITLE_OCCASION.sub("", title).strip()
        if not short or short == title:
            return title
        title = short


def header_end(lines, start: int) -> int:
    """Index after the header that begins at `start`.

    A long title can spill onto one or two more lines before the
    "(singer) ቅኝት - ..." line, so look a little ahead for that line.
    """
    for i in range(start, min(start + 4, len(lines))):
        if re.match(r"^\d{1,3}\.\s", lines[i]) or is_string_line(lines[i]):
            break
        if KIGNIT_LABEL.search(lines[i]):
            end = i + 1
            # The kignit's name can itself be pushed to the next line.
            if not KIGNIT_LABEL.search(lines[i]).group(1).strip() and end < len(lines):
                end += 1
            return end
    if start < len(lines) and KIGNIT_NAME_ONLY.match(lines[start]):
        return start + 1
    return start


# ---------------------------------------------------------------------------
# PARSER 3 & 4: Numbered body books (ቁጥር 3 and ከቁጥሮቻቸው PDF 4)
# ---------------------------------------------------------------------------
def parse_numbered_book(path: str, book_id: str, body_start_idx: int, fix_fn=None):
    doc = fitz.open(path)
    lines_all = []
    for idx in range(body_start_idx, len(doc)):
        bpage = idx - body_start_idx + 1
        txt = doc[idx].get_text("text")
        if fix_fn:
            txt = fix_fn(txt)
        raw_lines = [l.strip() for l in txt.splitlines() if l.strip()]
        if raw_lines and re.fullmatch(r"\d{1,3}", raw_lines[0]):
            raw_lines = raw_lines[1:]
        for l in raw_lines:
            lines_all.append((bpage, l))

    # Merge stray lines that are ONLY "<N>." followed by title on the next line
    merged = []
    i = 0
    while i < len(lines_all):
        bp, ln = lines_all[i]
        if re.fullmatch(r"\d{1,3}\.", ln) and i + 1 < len(lines_all):
            merged.append((bp, f"{ln} {lines_all[i + 1][1]}"))
            i += 2
        else:
            merged.append((bp, ln))
            i += 1

    songs = []
    cur = None
    in_meta = False
    header_until = 0

    def flush():
        nonlocal cur
        if cur and (cur["lyrics"] or cur["strings"]):
            songs.append(cur)
        cur = None

    texts = [ln for _, ln in merged]
    for at, (bp, ln) in enumerate(merged):
        # Category divider like ፩. መዝሙርዘዘወትር
        if re.match(r"^[፩-፼]+\.\s*.*መዝሙር", ln):
            continue
        hm = re.match(r"^(\d{1,3})\.\s*(.+)$", ln)
        if hm and len(hm.group(2)) < 75 and not is_string_line(hm.group(2)):
            flush()
            title = hm.group(2).strip()
            header_until = header_end(texts, at + 1)
            title_kignit = KIGNIT_LABEL.search(title)
            if title_kignit:
                title = title[: title_kignit.start()].strip(" (/-–—")
            if book_id == "kignitBook":
                title = re.sub(
                    r"\s*[-–—]?\s*(መዝሙር\s*በእንተ.*|መዝሙረ\s*ንስሐ.*|በእንተ\s+\S+.*|ዘዘወትር.*)$",
                    "",
                    title,
                ).strip()
                title = strip_title_occasion(title)
            cur = {
                "title": title,
                "zemari": "",
                "kignit": map_kignit(title_kignit.group(1)) if title_kignit else "unknown",
                "book": book_id,
                "page": bp,
                "strings": [],
                "lyrics": [],
            }
            in_meta = True
            continue
        if cur is None:
            continue

        # Parse meta line right below header: e.g. "(ዘማሪ ...) ቅኝት - ትዝታ"
        if in_meta:
            if at < header_until and "ቅኝት" not in ln:
                if KIGNIT_NAME_ONLY.match(ln):
                    cur["kignit"] = map_kignit(ln)
                continue
            if "ቅኝት" in ln or (ln.startswith("(") and ")" in ln) or (ln.startswith("/") and "/" in ln):
                pm = re.search(r"\(([^)]+)\)|/([^/]+)/", ln)
                if pm:
                    nz = normalize_zemari(pm.group(1) or pm.group(2))
                    if nz:
                        cur["zemari"] = nz
                km = re.search(r"ቅኝት\s*[-–—:]?\s*(.+)$", ln)
                if km:
                    cur["kignit"] = map_kignit(km.group(1))
                continue
            in_meta = False

        if ln.startswith("ቅኝት"):
            km = re.search(r"ቅኝት\s*[-–—:]?\s*(.+)$", ln)
            if km:
                cur["kignit"] = map_kignit(km.group(1))
            continue

        if is_string_line(ln):
            cur["strings"].append(parse_string_tokens(ln))
        elif not re.fullmatch(r"\d{1,3}", ln):
            cur["lyrics"].append(clean_lyric_line(ln))

    flush()
    return songs


# ---------------------------------------------------------------------------
# Kignits a book leaves out
# ---------------------------------------------------------------------------
def borrow_kignits(songs, sources):
    """Fill unknown kignits from the same singer's same hymn in another book.

    The same title wins; titles can differ between books, so mostly equal words
    also count. If the matches disagree, the kignit stays unknown.
    Returns {song id: matching source song}.
    """
    def pieces(song):
        text = norm_key("".join(song["lyrics"]))
        return {text[i : i + 4] for i in range(len(text) - 3)}

    def title_key(song):
        return norm_key(re.sub(r"\s*ቁ\s*[፩-፼0-9]+\s*$", "", song["title"]))

    known = [
        (s, title_key(s), norm_key(s["zemari"]), pieces(s))
        for s in sources
        if s["kignit"] != "unknown" and s["zemari"]
    ]
    filled = {}
    for song in songs:
        if song["kignit"] != "unknown" or not song["zemari"]:
            continue
        title, singer, own = title_key(song), norm_key(song["zemari"]), pieces(song)
        same_title, same_words = [], []
        for other, otitle, osinger, theirs in known:
            if other["book"] == song["book"] or osinger != singer:
                continue
            if otitle == title:
                same_title.append(other)
            elif len(own & theirs) >= 0.48 * max(1, len(own | theirs)):
                same_words.append(other)
        matches = same_title or same_words
        if len({m["kignit"] for m in matches}) == 1:
            filled[song["id"]] = matches[0]
    for song in songs:
        if song["id"] in filled:
            song["kignit"] = filled[song["id"]]["kignit"]
    return filled


# No book names these. Worked out from recordings of the same singer: two
# recordings agree, and the sung notes are the five of this kignit and no other.
# Tizita, Selamta and minor Bati share their notes, so a hymn on those stays
# unknown until someone who plays it says which one it is.
HEARD_KIGNITS = {
    ("ሊቀ መዘምራን ይልማ ኃይሉ", "የአብ ቃል አክብሮሽ"): "anchihoye",
}


# ---------------------------------------------------------------------------
# Main pipeline + deduplication + quality post-processing
# ---------------------------------------------------------------------------
def main():
    pdfs = sorted(glob.glob(os.path.join(MEZMUR_DIR, "*.pdf")))
    if len(pdfs) != 4:
        print("Expected 4 PDFs in", MEZMUR_DIR, "found", len(pdfs))
        sys.exit(1)

    b1 = parse_book1(pdfs[0])
    b2 = parse_book2(pdfs[1])
    b3 = parse_numbered_book(pdfs[2], "qutr3", body_start_idx=3)
    b4 = parse_numbered_book(pdfs[3], "kignitBook", body_start_idx=3, fix_fn=fix_pdf4_text)

    print(f"Raw parsed counts: b1={len(b1)}, b2={len(b2)}, b3={len(b3)}, b4={len(b4)} (total={len(b1)+len(b2)+len(b3)+len(b4)})")

    # Combine & deduplicate while preserving distinct Zemari interpretations
    # Priority order for cleanest text + string numbers:
    #   has_strings first -> fewer spacing issues (begena1, kignitBook, qutr3, beteEnzira)
    all_raw = b1 + b4 + b3 + b2
    deduped = []
    seen = {}  # (tkey, zkey) -> index in deduped

    def has_spaced_title(s):
        return " " in s["title"]

    for s in all_raw:
        # Clean stray trailing slashes / spacing in title
        title = re.sub(r"\s+", " ", s["title"]).strip(" .:-/")
        if len(title) < 2 or len(s["lyrics"]) == 0:
            continue
        s["title"] = title
        tk = norm_key(title)
        if not tk:
            continue
        zk = norm_key(s["zemari"]) if s["zemari"] else ""

        # Check exact (tk, zk) or fallback match if one has empty zemari
        match_idx = seen.get((tk, zk))
        if match_idx is None and zk:
            match_idx = seen.get((tk, ""))
        elif match_idx is None and not zk:
            # Find any existing song with same tk
            for (etk, ezk), idx in seen.items():
                if etk == tk:
                    match_idx = idx
                    break

        if match_idx is None:
            idx = len(deduped)
            deduped.append(s)
            seen[(tk, zk)] = idx
        else:
            existing = deduped[match_idx]
            # Prefer whichever has string numbers, better spacing, or richer Zemari
            ex_score = (10 if existing["strings"] else 0) + (2 if has_spaced_title(existing) else 0) + (1 if existing["zemari"] else 0)
            nw_score = (10 if s["strings"] else 0) + (2 if has_spaced_title(s) else 0) + (1 if s["zemari"] else 0)
            if nw_score > ex_score:
                # Preserve Zemari/kignit if the winning one lacks zemari
                if not s["zemari"] and existing["zemari"]:
                    s["zemari"] = existing["zemari"]
                if s["kignit"] == "unknown":
                    s["kignit"] = existing["kignit"]
                deduped[match_idx] = s
                seen[(tk, norm_key(s["zemari"]))] = match_idx
            else:
                if not existing["zemari"] and s["zemari"]:
                    existing["zemari"] = s["zemari"]
                    seen[(tk, norm_key(existing["zemari"]))] = match_idx
                if existing["kignit"] == "unknown":
                    existing["kignit"] = s["kignit"]

    # Finalize fields
    final_songs = []
    for idx, s in enumerate(deduped, 1):
        zem = s["zemari"]
        final_songs.append({
            "id": f"h{idx}",
            "title": s["title"],
            "titleEn": transliterate(s["title"]),
            "zemari": zem,
            "zemariEn": transliterate(zem) if zem else "",
            "kignit": s["kignit"],
            "level": compute_level(s["strings"], s["lyrics"]),
            "book": s["book"],
            "page": s["page"],
            "strings": s["strings"],
            "lyrics": s["lyrics"],
        })

    borrow_kignits(final_songs, all_raw)
    for s in final_songs:
        heard = HEARD_KIGNITS.get((s["zemari"], s["title"]))
        if heard and s["kignit"] == "unknown":
            s["kignit"] = heard

    # Sort canonically by title (Amharic order)
    final_songs.sort(key=lambda x: x["title"])

    payload = {
        "version": 1,
        "books": [
            {"id": "begena1", "nameAm": "በገና መዝሙሮች ቁ.1", "nameEn": "Begena Book 1"},
            {"id": "beteEnzira", "nameAm": "ቤተ-ዕንዚራ ጥራዝ 1", "nameEn": "Bete Enzira Vol. 1"},
            {"id": "qutr3", "nameAm": "የበገና መዝሙር ቁጥር 3", "nameEn": "Begena Numbers Book 3"},
            {"id": "kignitBook", "nameAm": "የበገና መዝሙሮች ከቁጥሮቻቸው", "nameEn": "Begena Hymns & Strings"},
        ],
        "songs": final_songs,
    }

    os.makedirs(os.path.dirname(OUT_PATH), exist_ok=True)
    with open(OUT_PATH, "w", encoding="utf-8") as f:
        json.dump(payload, f, ensure_ascii=False, separators=(",", ":"))

    # Diagnostics
    import gzip
    raw_bytes = os.path.getsize(OUT_PATH)
    gz_bytes = len(gzip.compress(open(OUT_PATH, "rb").read(), compresslevel=9))
    with_strings = sum(1 for s in final_songs if s["strings"])
    kcounts = collections.Counter(s["kignit"] for s in final_songs)
    bcounts = collections.Counter(s["book"] for s in final_songs)
    zcounts = collections.Counter(s["zemari"] for s in final_songs if s["zemari"])
    print(f"Final deduped songs: {len(final_songs)} (with strings: {with_strings})")
    print(f"JSON size: {raw_bytes/1024:.1f} KB raw | {gz_bytes/1024:.1f} KB gzipped (APK asset)")
    print("Kignits:", dict(kcounts))
    print("Books:", dict(bcounts))
    print("Top Zemaris:", zcounts.most_common(12))
    print("Sample with strings:", json.dumps(next(s for s in final_songs if s["strings"]), ensure_ascii=False)[:320])
    print("Sample PDF4 song:", json.dumps(next(s for s in final_songs if s["book"] == "kignitBook"), ensure_ascii=False)[:320])
    print("Sample BeteEnzira song:", json.dumps(next(s for s in final_songs if s["book"] == "beteEnzira"), ensure_ascii=False)[:320])


if __name__ == "__main__":
    main()
