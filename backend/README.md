# Kignit YouTube Audio Microservice

Lightweight FastAPI + `yt-dlp` service that searches Begena Mezmurs and extracts time-bounded audio sections (`yt-dlp --download-sections "*START-END"`) so mobile clients only download the selected chorus/verse slice.

The Flutter app automatically uses this service when `KIGNIT_YT_API_URL` is configured, and gracefully falls back to on-device `youtube_explode_dart` + Android `MediaExtractor` time-range slicing if unset or offline.

## Endpoints
- `GET /health`
- `GET /yt/search?q=<query>&limit=12`
- `GET /yt/stream?id=<videoId>`
- `GET /yt/clip?id=<videoId>&start=<sec>&end=<sec>`

## Local Development
```bash
pip install -r requirements.txt
uvicorn main:app --host 0.0.0.0 --port 8000
```

## Docker / Render Deploy
```bash
docker build -t kignit-yt-dlp .
docker run -p 8000:8000 kignit-yt-dlp
```

Then build the Flutter app with:
```bash
flutter build apk --release --dart-define=KIGNIT_YT_API_URL=https://your-service.onrender.com
```
