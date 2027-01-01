"""Download real begena recordings of notated hymns for evaluation (not training).

YouTube may ask for sign-in. On your own computer the simplest way is to let
yt-dlp read the YouTube sign-in of a browser you are already logged into
(nothing is exported or shared); in the cloud, pass an exported cookies.txt.
Audio is kept out of git.

    python fetch_real.py --cookies-from-browser chrome --out real_audio   # or firefox, edge, safari
    python fetch_real.py --cookies cookies.txt --out real_audio
    python fetch_real.py --out real_audio                                  # try without sign-in

The candidate list (data/real_manifest.json) was built by searching YouTube
for each notated hymn title: confidence 'high' = title + begena keyword +
zemari match, 'medium' = title + begena keyword, 'low' = fuzzy title match.
"""
from __future__ import annotations

import argparse
import json
import subprocess
from pathlib import Path

HERE = Path(__file__).resolve().parent
RANK = {"high": 2, "medium": 1, "low": 0}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--cookies", help="Netscape cookies.txt from a signed-in browser")
    ap.add_argument("--cookies-from-browser", dest="browser", help="chrome | firefox | edge | safari | brave ...")
    ap.add_argument("--out", required=True)
    ap.add_argument("--min_conf", default="medium", choices=list(RANK))
    ap.add_argument("--limit", type=int, default=40)
    a = ap.parse_args()
    out = Path(a.out)
    out.mkdir(parents=True, exist_ok=True)
    manifest = json.loads((HERE / "data" / "real_manifest.json").read_text(encoding="utf-8"))
    todo = [m for m in manifest if RANK[m["confidence"]] >= RANK[a.min_conf]][: a.limit]
    done = []
    for m in todo:
        target = out / f"{m['song_id']}__{m['youtube_id']}.wav"
        if not target.exists():
            auth = ["--cookies", a.cookies] if a.cookies else (["--cookies-from-browser", a.browser] if a.browser else [])
            cmd = [
                "yt-dlp", *auth, "-f", "bestaudio", "-x", "--audio-format", "wav",
                "--postprocessor-args", "ffmpeg:-ac 1 -ar 22050", "--sleep-requests", "1", "--sleep-interval", "2",
                "-o", str(out / f"{m['song_id']}__%(id)s.%(ext)s"), f"https://www.youtube.com/watch?v={m['youtube_id']}",
            ]
            r = subprocess.run(cmd, capture_output=True, text=True)
            if r.returncode != 0:
                print("failed", m["song_id"], r.stderr.strip().splitlines()[-1:])
                continue
        done.append({**m, "file": str(target), "downloaded": True})
        print("ok", m["song_id"], m["youtube_title"][:60])
    (out / "manifest.json").write_text(json.dumps(done, ensure_ascii=False, indent=1), encoding="utf-8")
    print(f"{len(done)}/{len(todo)} downloaded")


if __name__ == "__main__":
    main()
