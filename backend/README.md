# Genius Media Extractor API

FastAPI + **yt-dlp** + **FFmpeg** backend for the Genius Media iOS app. It resolves
links from YouTube, Instagram, TikTok, X and other yt-dlp supported sites, and
prepares the requested quality/format (4K / 1080p / 720p / 480p × MP4 / MKV / M4A / MP3)
before streaming it back to the app.

> The server never bypasses logins, paywalls, DRM, age gates or region blocks.
> When a platform demands authentication it answers with a clear error code
> (for example `private_or_login_required`, `age_restricted`, `geo_blocked`).
> Only download content you own or that you are allowed to save.

## Endpoints

### `GET /health`

```json
{ "status": "ok", "version": "1.0.0", "yt_dlp": "2025.x.x", "ffmpeg": true }
```

### `POST /extract`

Request (optional header `X-API-Key` when `GENIUS_API_KEY` is configured):

```json
{ "url": "https://www.youtube.com/watch?v=..." }
```

Response:

```json
{
  "ok": true,
  "title": "Video title",
  "duration": 212.0,
  "thumbnail": "https://...",
  "uploader": "Channel name",
  "webpage_url": "https://www.youtube.com/watch?v=...",
  "is_direct": false,
  "qualities": ["1080p", "720p", "480p"],
  "formats": ["MP4", "MKV", "M4A", "MP3"],
  "variants": [
    {
      "quality": "1080p",
      "format": "MP4",
      "mode": "video",
      "label": "MP4 · 1080p",
      "filesize": 48234496,
      "available": true,
      "download_url": "https://your-server.com/download?url=...&quality=1080p&format=mp4&mode=video"
    }
  ]
}
```

`variants` always contains 16 rows (4 qualities × 4 formats). Audio rows
(`M4A`, `MP3`) have `mode: "audio"` and ignore the quality value. `filesize` is
an estimate and may be `null`.

Errors use a consistent envelope with a non-2xx status:

```json
{ "ok": false, "error": { "code": "private_or_login_required", "message": "..." } }
```

Error codes: `private_or_login_required`, `login_required`, `private_content`,
`members_only`, `protected_content`, `age_restricted`, `geo_blocked`,
`content_unavailable`, `video_unavailable`, `not_found`, `removed`, `copyright`,
`unsupported_url`, `unsupported_site`, `format_unavailable`, `no_video`,
`no_audio`, `ffmpeg_unavailable`, `processing_failed`, `timeout`,
`unauthorized`, `invalid_request`.

### `GET /download`

Query: `url`, `quality` (`4K|1080p|720p|480p`), `format` (`mp4|mkv|m4a|mp3`),
`mode` (`video|audio`). Optional `X-API-Key` header. The server downloads with
yt-dlp, merges/remuxes/converts with FFmpeg and streams the finished file
(`Content-Disposition: attachment`, Range requests supported). Temporary files
are removed as soon as the response finishes.

Processing summary:

| Format | Mode  | What happens |
|--------|-------|--------------|
| MP4    | video | Prefers H.264 + AAC up to the selected height; copies H.264/AAC, otherwise transcodes to H.264/AAC with `+faststart` |
| MKV    | video | Streams merged into Matroska (copy, no re-encode) |
| M4A    | audio | Extracts audio, copies AAC or encodes AAC 192 kbps |
| MP3    | audio | Extracts audio, encodes MP3 192 kbps (libmp3lame) |

## Run with Docker (recommended)

```bash
cd backend
docker build -t geniusmedia-extractor .
docker run -d --name geniusmedia-extractor -p 8000:8000 \
  -e GENIUS_API_KEY="change-me" \
  geniusmedia-extractor
```

or

```bash
docker compose up -d --build
```

Test it:

```bash
curl http://localhost:8000/health
curl -X POST http://localhost:8000/extract \
  -H "Content-Type: application/json" \
  -H "X-API-Key: change-me" \
  -d '{"url":"https://www.youtube.com/watch?v=dQw4w9WgXcQ"}'
```

## Run locally (Python 3.10+)

FFmpeg/ffprobe must be installed and available in `PATH`.

```bash
cd backend
python -m venv .venv
# Windows: .venv\Scripts\activate
source .venv/bin/activate
pip install -r requirements.txt
uvicorn main:app --host 0.0.0.0 --port 8000
```

## Configuration (environment variables)

| Variable | Default | Purpose |
|----------|---------|---------|
| `PORT` | `8000` | Listen port |
| `GENIUS_API_KEY` | empty | When set, `/extract` and `/download` require `X-API-Key` |
| `GENIUS_PUBLIC_BASE_URL` | request base URL | Public base URL used inside `download_url` (set it when behind a reverse proxy, e.g. `https://media.example.com`) |
| `GENIUS_ALLOW_PRIVATE_URLS` | `0` | Set `1` to allow localhost/LAN URLs (blocked by default as SSRF protection) |
| `GENIUS_COOKIES_FILE` | empty | Path to a Netscape `cookies.txt` exported from **your own** account to access **your own** content (private videos, subscriptions). Never share this file. |
| `GENIUS_TEMP_DIR` | system temp `/geniusmedia` | Where temporary downloads are staged |
| `FFMPEG_PATH` / `FFPROBE_PATH` | from `PATH` | Explicit FFmpeg binaries |

## Connect the iOS app

1. Deploy the server on an HTTPS URL (recommended; e.g. behind Caddy/Nginx or a
   platform such as Render/Fly.io/Railway).
2. Open **Genius Media → Settings → Extractor server**.
3. Enter the base URL (for example `https://media.example.com`), the API key if
   configured, tap **Save URL**, then **Test connection**.
4. Paste a YouTube / Instagram / TikTok / X link in Home. Direct media links
   (`.mp4`, `.m4a`, …) keep working without any server.

## Notes & limits

- 4K downloads that are not already H.264 may be transcoded to H.264 for iOS
  compatibility, which is CPU intensive on small servers. Prefer H.264/AVC
  sources or the MKV format for pure stream copies.
- Long downloads run inside the request; use a reverse proxy with a generous
  read timeout (e.g. `proxy_read_timeout 3600s;`).
- Platforms change frequently; keep `yt-dlp` up to date by rebuilding the image.
- Respect each platform's terms of service and local copyright law.
