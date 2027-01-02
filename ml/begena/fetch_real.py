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
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

HERE = Path(__file__).resolve().parent
RANK = {"high": 2, "medium": 1, "low": 0}


def ffmpeg_exe() -> str:
    try:  # full build from pip; the one on PATH may be another app's cut-down copy
        import imageio_ffmpeg

        return imageio_ffmpeg.get_ffmpeg_exe()
    except ImportError:
        return "ffmpeg"


def is_audio(wav: Path) -> bool:
    return wav.exists() and wav.stat().st_size > 1_000_000  # > ~20 s


def source_of(wav: Path) -> Path | None:
    """The finished download that ``wav`` is made from, if it is there."""
    return next((f for e in ("webm", "m4a", "opus", "mp4") if (f := wav.with_suffix("." + e)).exists()), None)


def to_wav(src: Path, wav: Path) -> bool:
    """Convert to 22.05 kHz mono; removes ``src`` only once the WAV is good."""
    tmp = wav.with_suffix(".tmp.wav")
    subprocess.run([ffmpeg_exe(), "-y", "-loglevel", "error", "-i", str(src), "-ac", "1", "-ar", "22050", str(tmp)], check=False)
    if not is_audio(tmp):
        tmp.unlink(missing_ok=True)
        return False
    tmp.replace(wav)
    src.unlink()
    return True


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--cookies", help="Netscape cookies.txt from a signed-in browser")
    ap.add_argument("--cookies-from-browser", dest="browser", help="chrome | firefox | edge | safari | brave ...")
    ap.add_argument("--out", required=True)
    ap.add_argument("--min_conf", default="medium", choices=list(RANK))
    ap.add_argument("--limit", type=int, default=100)
    ap.add_argument("--jobs", type=int, default=3, help="parallel downloads; keep low, YouTube rate-limits")
    a = ap.parse_args()
    sys.stdout.reconfigure(encoding="utf-8")  # Amharic titles on a Windows console
    out = Path(a.out)
    out.mkdir(parents=True, exist_ok=True)
    manifest = json.loads((HERE / "data" / "real_manifest.json").read_text(encoding="utf-8"))
    todo = [m for m in manifest if RANK[m["confidence"]] >= RANK[a.min_conf]][: a.limit]
    auth = ["--cookies", a.cookies] if a.cookies else (["--cookies-from-browser", a.browser] if a.browser else [])

    def fetch(m):
        target = out / f"{m['song_id']}__{m['youtube_id']}.wav"
        if not is_audio(target):
            src = source_of(target)
            if src is None:
                cmd = [
                    # this interpreter's yt-dlp; an outdated one on PATH gets HTTP 403
                    sys.executable, "-m", "yt_dlp", *auth, "--retries", "20", "--socket-timeout", "30", "-f", "bestaudio",
                    "--sleep-requests", "1", "--sleep-interval", "2",
                    "-o", str(out / f"{m['song_id']}__%(id)s.%(ext)s"), f"https://www.youtube.com/watch?v={m['youtube_id']}",
                ]
                r = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8", errors="replace")
                src = source_of(target)
                if r.returncode != 0 or src is None:
                    print("failed", m["song_id"], r.stderr.strip().splitlines()[-1:], flush=True)
                    return None
            if not to_wav(src, target):
                print("failed to convert", m["song_id"], flush=True)
                return None
        print("ok", m["song_id"], m["youtube_title"][:60], flush=True)
        return {**m, "file": target.as_posix(), "downloaded": True}

    with ThreadPoolExecutor(a.jobs) as ex:
        done = [d for d in ex.map(fetch, todo) if d]
    (out / "manifest.json").write_text(json.dumps(done, ensure_ascii=False, indent=1), encoding="utf-8")
    print(f"{len(done)}/{len(todo)} downloaded")


if __name__ == "__main__":
    main()
