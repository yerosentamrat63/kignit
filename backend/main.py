import os
import re
import subprocess
import time
from collections import OrderedDict
from pathlib import Path
from typing import Any

import yt_dlp
from fastapi import FastAPI, HTTPException, Query
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import FileResponse

VIDEO_ID_RE = re.compile(r"^[a-zA-Z0-9_-]{6,20}$")
MAX_CLIP_SECONDS = 180.0
CACHE_DIR = Path(os.getenv("KIGNIT_CACHE_DIR", "/tmp/kignit_yt_cache"))
CACHE_DIR.mkdir(parents=True, exist_ok=True)
MAX_CACHE_FILES = int(os.getenv("KIGNIT_MAX_CACHE_FILES", "64"))

app = FastAPI(title="Kignit YouTube Audio Microservice", version="1.0.0")
app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_methods=["GET", "OPTIONS"],
    allow_headers=["*"],
)

# Simple in-memory LRU tracking cached clip filenames on disk.
_clip_lru: OrderedDict[str, Path] = OrderedDict()


def _validate_video_id(video_id: str) -> str:
    cleaned = video_id.strip()
    if not VIDEO_ID_RE.match(cleaned):
        raise HTTPException(status_code=400, detail="Invalid YouTube video id")
    return cleaned


def _format_ts(seconds: float) -> str:
    total = max(0, int(round(seconds)))
    hrs, rem = divmod(total, 3600)
    mins, secs = divmod(rem, 60)
    if hrs > 0:
        return f"{hrs:02d}:{mins:02d}:{secs:02d}"
    return f"{mins:02d}:{secs:02d}"


def _evict_cache_if_needed() -> None:
    while len(_clip_lru) > MAX_CACHE_FILES:
        _, old_path = _clip_lru.popitem(last=False)
        try:
            old_path.unlink(missing_ok=True)
        except OSError:
            pass


@app.get("/health")
def health() -> dict[str, Any]:
    return {"status": "ok", "service": "kignit-yt-dlp", "ts": int(time.time())}


@app.get("/yt/search")
def search_youtube(
    q: str = Query(..., min_length=1, max_length=120),
    limit: int = Query(12, ge=1, le=25),
) -> dict[str, Any]:
    query = q.strip()
    if not query:
        raise HTTPException(status_code=400, detail="Query is required")

    ydl_opts = {
        "quiet": True,
        "no_warnings": True,
        "extract_flat": True,
        "skip_download": True,
    }
    try:
        with yt_dlp.YoutubeDL(ydl_opts) as ydl:
            info = ydl.extract_info(f"ytsearch{limit}:{query}", download=False)
    except Exception as exc:
        raise HTTPException(status_code=502, detail=f"YouTube search failed: {exc}")

    entries = info.get("entries") or []
    results = []
    for entry in entries:
        if not isinstance(entry, dict):
            continue
        vid = entry.get("id")
        if not vid or not VIDEO_ID_RE.match(str(vid)):
            continue
        thumbnails = entry.get("thumbnails") or []
        thumb_url = (
            entry.get("thumbnail")
            or (thumbnails[-1].get("url") if thumbnails else None)
            or f"https://i.ytimg.com/vi/{vid}/hqdefault.jpg"
        )
        duration = entry.get("duration")
        results.append(
            {
                "id": vid,
                "title": entry.get("title") or "Untitled Mezmur",
                "channel": entry.get("channel") or entry.get("uploader") or "YouTube",
                "durationSec": int(duration) if duration else 0,
                "thumbnailUrl": thumb_url,
                "viewCount": int(entry.get("view_count") or 0),
            }
        )
    return {"query": query, "results": results}


@app.get("/yt/stream")
def get_stream_info(id: str = Query(...)) -> dict[str, Any]:
    vid = _validate_video_id(id)
    url = f"https://www.youtube.com/watch?v={vid}"
    ydl_opts = {
        "quiet": True,
        "no_warnings": True,
        "format": "bestaudio[ext=m4a]/bestaudio/best",
        "skip_download": True,
    }
    try:
        with yt_dlp.YoutubeDL(ydl_opts) as ydl:
            info = ydl.extract_info(url, download=False)
    except Exception as exc:
        raise HTTPException(status_code=502, detail=f"Failed to resolve stream: {exc}")

    stream_url = info.get("url")
    if not stream_url:
        raise HTTPException(status_code=404, detail="No playable audio stream found")

    return {
        "id": vid,
        "title": info.get("title") or "",
        "channel": info.get("channel") or info.get("uploader") or "",
        "durationSec": int(info.get("duration") or 0),
        "streamUrl": stream_url,
        "mimeType": f"audio/{info.get('ext') or 'm4a'}",
    }


@app.get("/yt/clip")
def download_clip(
    id: str = Query(...),
    start: float = Query(0.0, ge=0.0),
    end: float = Query(..., gt=0.0),
) -> FileResponse:
    vid = _validate_video_id(id)
    if end <= start:
        raise HTTPException(status_code=400, detail="end must be greater than start")
    if (end - start) > MAX_CLIP_SECONDS:
        raise HTTPException(
            status_code=400,
            detail=f"Selected clip exceeds max {int(MAX_CLIP_SECONDS)}s limit",
        )

    cache_key = f"{vid}_{int(round(start))}_{int(round(end))}"
    cached = CACHE_DIR / f"{cache_key}.m4a"
    if cached.exists() and cached.stat().st_size > 1024:
        _clip_lru[cache_key] = cached
        _clip_lru.move_to_end(cache_key)
        return FileResponse(
            path=cached,
            media_type="audio/mp4",
            filename=f"{cache_key}.m4a",
        )

    section_spec = f"*{_format_ts(start)}-{_format_ts(end)}"
    output_template = str(CACHE_DIR / f"{cache_key}.%(ext)s")
    url = f"https://www.youtube.com/watch?v={vid}"

    cmd = [
        "yt-dlp",
        "--no-playlist",
        "--quiet",
        "--no-warnings",
        "--download-sections",
        section_spec,
        "--force-keyframes-at-cuts",
        "-f",
        "bestaudio/best",
        "-x",
        "--audio-format",
        "m4a",
        "--audio-quality",
        "4",
        "-o",
        output_template,
        url,
    ]
    proc = subprocess.run(cmd, capture_output=True, text=True, timeout=120)
    if proc.returncode != 0 or not cached.exists():
        err = (proc.stderr or proc.stdout or "yt-dlp failed").strip()
        raise HTTPException(status_code=502, detail=f"Clip extraction failed: {err}")

    _clip_lru[cache_key] = cached
    _clip_lru.move_to_end(cache_key)
    _evict_cache_if_needed()

    return FileResponse(
        path=cached,
        media_type="audio/mp4",
        filename=f"{cache_key}.m4a",
    )
