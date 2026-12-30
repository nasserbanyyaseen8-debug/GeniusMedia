"""Genius Media Extractor API.

FastAPI + yt-dlp + FFmpeg backend used by the Genius Media iOS app.

Endpoints
---------
GET  /health    -> {"status": "ok", "version": ..., "yt_dlp": ..., "ffmpeg": true}
POST /extract   -> {"url": "..."} returns metadata + 16 quality/format variants
GET  /download  -> ?url=&quality=&format=&mode= streams the processed media file

The server never bypasses logins, paywalls, DRM or age gates. When a platform
demands authentication the API answers with a clear error code such as
`private_or_login_required` or `age_restricted`.

Environment variables
---------------------
GENIUS_API_KEY            Optional shared secret. When set, every /extract and
                          /download call must send it in the `X-API-Key` header.
GENIUS_PUBLIC_BASE_URL    Optional public base URL used to build the absolute
                          `download_url` values (useful behind a reverse proxy).
GENIUS_ALLOW_PRIVATE_URLS Set to `1` to allow localhost/LAN URLs (disabled by
                          default to protect the server from SSRF).
GENIUS_COOKIES_FILE       Optional path to a Netscape cookies.txt file exported
                          from your own account (for your own content only).
GENIUS_TEMP_DIR           Optional directory for temporary download files.
FFMPEG_PATH/FFPROBE_PATH  Optional explicit FFmpeg binary paths.
"""

from __future__ import annotations

import ipaddress
import json
import os
import re
import secrets
import shutil
import socket
import subprocess
import tempfile
import time
import urllib.error
import urllib.parse
import urllib.request
import uuid
from typing import Any, Optional

import yt_dlp
from fastapi import FastAPI, Header, Request
from fastapi.concurrency import run_in_threadpool
from fastapi.exceptions import RequestValidationError
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import FileResponse, JSONResponse
from pydantic import BaseModel, Field
from starlette.background import BackgroundTask

APP_VERSION = "1.0.0"

try:  # yt-dlp exposes its version in yt_dlp.version.__version__
    from yt_dlp.version import __version__ as YTDLP_VERSION
except Exception:  # pragma: no cover - very old or unusual yt-dlp builds
    YTDLP_VERSION = getattr(getattr(yt_dlp, "version", None), "__version__", "unknown")

QUALITIES = ["4K", "1080p", "720p", "480p"]
QUALITY_HEIGHTS = {"4K": 2160, "1080p": 1080, "720p": 720, "480p": 480}
VIDEO_FORMATS = ["MP4", "MKV"]
AUDIO_FORMATS = ["M4A", "MP3"]
FORMATS = VIDEO_FORMATS + AUDIO_FORMATS
ALLOWED_FORMATS = {"mp4", "mkv", "m4a", "mp3"}

MEDIA_TYPES = {
    "mp4": "video/mp4",
    "mkv": "video/x-matroska",
    "m4a": "audio/mp4",
    "mp3": "audio/mpeg",
}

DIRECT_MEDIA_EXTENSIONS = {
    "mp4", "m4v", "mov", "mkv", "webm", "mp3", "m4a", "aac", "wav", "flac",
    "ogg", "oga", "opus", "mpg", "mpeg", "3gp", "aiff", "aif", "caf", "ts", "m2ts",
}

USER_AGENT = (
    "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 "
    "(KHTML, like Gecko) Chrome/124.0 Safari/537.36"
)

FFMPEG_TIMEOUT_SECONDS = 45 * 60
DOWNLOAD_SOCKET_TIMEOUT = 30


# ---------------------------------------------------------------------------
# Errors
# ---------------------------------------------------------------------------


class ExtractionError(Exception):
    """Error surfaced to clients using the standard JSON error envelope."""

    def __init__(self, code: str, message: str, status: int = 422):
        super().__init__(message)
        self.code = code
        self.message = message
        self.status = status


FRIENDLY_MESSAGES = {
    "private_or_login_required": "This content is private or requires login. Genius Media cannot access it without credentials — try a public link.",
    "members_only": "This content is available to channel members only.",
    "age_restricted": "This content is age-restricted and needs a signed-in account. Genius Media does not bypass protections.",
    "geo_blocked": "This content is blocked in the Extractor server's region.",
    "login_required": "The platform requires a signed-in session for this content (login or bot check).",
    "copyright": "This content was removed after a copyright claim.",
    "unsupported_url": "This URL is not supported by the Extractor server.",
    "unsupported_site": "This platform is not supported.",
    "content_unavailable": "This content is unavailable, removed or not yet aired.",
    "not_found": "The content was not found (HTTP 404).",
    "protected_content": "The platform refused access to this content (HTTP 401/403).",
    "format_unavailable": "The requested quality/format is not available for this content.",
    "no_video": "This link has no video stream. Choose audio only (M4A/MP3).",
    "no_audio": "This link has no audio stream.",
    "timeout": "The platform took too long to respond. Try again.",
    "ffmpeg_unavailable": "FFmpeg is not installed on the Extractor server.",
    "invalid_format": "Invalid quality/format/mode combination.",
    "download_failed": "The downloader did not produce a media file for this link.",
    "processing_failed": "FFmpeg could not process this media.",
    "extraction_failed": "Could not extract media from this link.",
    "unauthorized": "Missing or invalid X-API-Key header.",
    "invalid_request": "Invalid request body or query parameters.",
}

# Order matters: more specific rules must come before generic ones
# (e.g. "Sign in to confirm your age" is age_restricted, not login_required).
_ERROR_RULES: list[tuple[tuple[str, ...], str]] = [
    (("private video", "this video is private", "private content", "is a private account", "this account is private", "only shared with"), "private_or_login_required"),
    (("members-only", "members only", "join this channel", "channel membership", "subscriber-only"), "members_only"),
    (("age-restricted", "age restricted", "confirm your age", "inappropriate for some users"), "age_restricted"),
    (("not available in your country", "not available in your region", "not available from your location", "geo restricted", "geo-restricted", "blocked it in your country", "blocked in your country", "in your country"), "geo_blocked"),
    (("login required", "sign in to", "you need to log in", "requires authentication", "only available for registered users", "registered users", "please log in", "cookies", "logged-in", "logged in"), "login_required"),
    (("copyright", "copyrighted"), "copyright"),
    (("unsupported url", "is not a valid url", "no suitable extractor"), "unsupported_url"),
    (("http error 404", "404: not found", "not found"), "not_found"),
    (("http error 401", "http error 403", "access denied"), "protected_content"),
    (("requested format is not available",), "format_unavailable"),
    (("timed out", "timeout"), "timeout"),
    (
        (
            "video unavailable", "this video is unavailable", "video has been removed",
            "has been deleted", "account associated with this video has been terminated",
            "this content is not available", "post is unavailable", "no video formats found",
            "this live event will begin", "premieres in", "content is not available",
            "this post is not available", "video is not available", "media is not available",
            "unable to find video", "no media found",
        ),
        "content_unavailable",
    ),
]


def _clean_error_text(raw: str) -> str:
    text = re.sub(r"\x1b\[[0-9;]*m", "", raw or "").strip()
    text = re.sub(r"^ERROR:\s*", "", text)
    lines = [line.strip() for line in text.splitlines() if line.strip()]
    return (lines[0] if lines else "Extraction failed")[:280]


def map_ytdlp_error(raw: str) -> tuple[str, str]:
    """Maps a raw yt-dlp / downloader error to (code, friendly message)."""
    lowered = (raw or "").lower()
    for needles, code in _ERROR_RULES:
        if any(needle in lowered for needle in needles):
            return code, FRIENDLY_MESSAGES.get(code, _clean_error_text(raw))
    return "extraction_failed", _clean_error_text(raw)


def _error_json(status: int, code: str, message: str) -> JSONResponse:
    return JSONResponse(
        status_code=status,
        content={"ok": False, "error": {"code": code, "message": message}},
    )


# ---------------------------------------------------------------------------
# Small helpers
# ---------------------------------------------------------------------------


def _require_api_key(provided: Optional[str]) -> None:
    expected = os.environ.get("GENIUS_API_KEY", "").strip()
    if not expected:
        return
    if not provided or not secrets.compare_digest(str(provided).strip(), expected):
        raise ExtractionError("unauthorized", FRIENDLY_MESSAGES["unauthorized"], 401)


def _is_private_host(host: str) -> bool:
    if os.environ.get("GENIUS_ALLOW_PRIVATE_URLS", "").strip() == "1":
        return False
    if host.lower() in ("localhost", "localhost.localdomain") or host.lower().endswith(".local"):
        return True
    try:
        infos = socket.getaddrinfo(host, None)
    except socket.gaierror:
        return False  # Let the downloader surface a proper DNS error.
    except UnicodeError:
        return False
    for info in infos:
        try:
            address = ipaddress.ip_address(info[4][0])
        except ValueError:
            continue
        if (
            address.is_private
            or address.is_loopback
            or address.is_link_local
            or address.is_reserved
            or address.is_multicast
            or address.is_unspecified
        ):
            return True
    return False


def _validate_url(url: str) -> None:
    if not url or len(url) > 4096:
        raise ExtractionError("unsupported_url", "A valid http(s) URL is required.", 400)
    parsed = urllib.parse.urlsplit(url)
    if parsed.scheme.lower() not in ("http", "https"):
        raise ExtractionError("unsupported_url", "Only http:// and https:// links are supported.", 400)
    host = parsed.hostname
    if not host:
        raise ExtractionError("unsupported_url", "The URL has no host.", 400)
    if _is_private_host(host):
        raise ExtractionError(
            "unsupported_url",
            "Local and private network addresses are blocked. Set GENIUS_ALLOW_PRIVATE_URLS=1 to allow them.",
            400,
        )


def _public_base(request: Request) -> str:
    override = os.environ.get("GENIUS_PUBLIC_BASE_URL", "").strip()
    if override:
        return override.rstrip("/")
    return str(request.base_url).rstrip("/")


def _temp_root() -> str:
    root = os.environ.get("GENIUS_TEMP_DIR", "").strip() or os.path.join(tempfile.gettempdir(), "geniusmedia")
    os.makedirs(root, exist_ok=True)
    return root


def _cleanup_stale_dirs(max_age_seconds: int = 6 * 3600) -> None:
    try:
        root = _temp_root()
        now = time.time()
        for name in os.listdir(root):
            path = os.path.join(root, name)
            try:
                if os.path.isdir(path) and now - os.path.getmtime(path) > max_age_seconds:
                    shutil.rmtree(path, ignore_errors=True)
            except OSError:
                continue
    except Exception:
        pass


def _ffmpeg_paths() -> tuple[Optional[str], Optional[str]]:
    ffmpeg = os.environ.get("FFMPEG_PATH", "").strip() or shutil.which("ffmpeg")
    ffprobe = os.environ.get("FFPROBE_PATH", "").strip() or shutil.which("ffprobe")
    if ffmpeg and not ffprobe:
        sibling = os.path.join(
            os.path.dirname(ffmpeg),
            "ffprobe.exe" if ffmpeg.lower().endswith(".exe") else "ffprobe",
        )
        if os.path.isfile(sibling):
            ffprobe = sibling
    if ffprobe and not ffmpeg:
        sibling = os.path.join(
            os.path.dirname(ffprobe),
            "ffmpeg.exe" if ffprobe.lower().endswith(".exe") else "ffmpeg",
        )
        if os.path.isfile(sibling):
            ffmpeg = sibling
    return ffmpeg, ffprobe


def _safe_stem(title: str) -> str:
    cleaned = re.sub(r'[\\/:*?"<>|\x00-\x1f]+', " ", title or "")
    cleaned = re.sub(r"\s+", " ", cleaned).strip().strip(".")
    cleaned = cleaned[:90].strip()
    return cleaned or "Genius Media"


def _download_url(public_base: str, url: str, quality: str, fmt: str, mode: str) -> str:
    query = urllib.parse.urlencode(
        {"url": url, "quality": quality, "format": fmt, "mode": mode}
    )
    return f"{public_base}/download?{query}"


# ---------------------------------------------------------------------------
# Direct media probe
# ---------------------------------------------------------------------------


def _probe_direct_media(url: str) -> Optional[dict]:
    """Returns metadata when `url` points straight at a media file, else None."""

    def fetch(method: str, extra: Optional[dict] = None) -> tuple[str, dict, bool]:
        headers = {"User-Agent": USER_AGENT, "Accept": "*/*"}
        if extra:
            headers.update(extra)
        request = urllib.request.Request(url, method=method, headers=headers)
        with urllib.request.urlopen(request, timeout=8) as response:
            final_url = response.geturl()
            header_map = {k.lower(): v for k, v in response.headers.items()}
            return final_url, header_map, bool(extra)

    final_url: Optional[str] = None
    headers: dict = {}
    used_range = False
    try:
        final_url, headers, _ = fetch("HEAD")
    except urllib.error.HTTPError as exc:
        if exc.code in (400, 403, 405, 416, 501):
            try:
                final_url, headers, used_range = fetch("GET", {"Range": "bytes=0-0"})
            except Exception:
                final_url = None
        else:
            final_url = None
    except Exception:
        final_url = None

    if not final_url:
        return None

    ctype = headers.get("content-type", "").split(";")[0].strip().lower()
    if ctype.startswith(("text/", "image/")) or "json" in ctype or "html" in ctype or "xml" in ctype:
        return None
    if "mpegurl" in ctype:
        return None  # HLS playlists are handled by yt-dlp.

    disposition = headers.get("content-disposition", "")
    disposition_name = ""
    match = re.search(r"filename\*\s*=\s*UTF-8''([^;]+)", disposition, re.IGNORECASE)
    if match:
        disposition_name = urllib.parse.unquote(match.group(1).strip().strip('"\''))
    if not disposition_name:
        match = re.search(r'filename\s*=\s*"?([^";]+)"?', disposition, re.IGNORECASE)
        if match:
            disposition_name = match.group(1).strip()

    url_path = urllib.parse.urlsplit(final_url).path
    url_name = os.path.basename(urllib.parse.unquote(url_path))
    name = (disposition_name or url_name or "").strip()
    ext = os.path.splitext(name)[1].lower().lstrip(".")

    is_media_type = ctype.startswith("video/") or ctype.startswith("audio/") or ctype in (
        "application/ogg",
        "application/octet-stream",
    )
    if ctype == "application/octet-stream":
        is_media_type = ext in DIRECT_MEDIA_EXTENSIONS
    if not is_media_type and ext not in DIRECT_MEDIA_EXTENSIONS:
        return None

    total_size: Optional[int] = None
    content_range = headers.get("content-range", "")
    range_match = re.search(r"/(\d+)\s*$", content_range)
    if range_match:
        total_size = int(range_match.group(1))
    elif not used_range:
        try:
            length = int(headers.get("content-length", ""))
            if length > 0:
                total_size = length
        except ValueError:
            total_size = None

    return {
        "final_url": final_url,
        "content_type": ctype,
        "filename": name,
        "ext": ext,
        "size": total_size,
    }


# ---------------------------------------------------------------------------
# yt-dlp extraction
# ---------------------------------------------------------------------------


def _ydl_common_opts() -> dict:
    opts: dict[str, Any] = {
        "quiet": True,
        "no_warnings": True,
        "noprogress": True,
        "noplaylist": True,
        "skip_download": True,
        "cachedir": False,
        "socket_timeout": DOWNLOAD_SOCKET_TIMEOUT,
        "retries": 3,
        "fragment_retries": 3,
        "extractor_retries": 2,
        "overwrites": True,
    }
    cookies = os.environ.get("GENIUS_COOKIES_FILE", "").strip()
    if cookies and os.path.isfile(cookies):
        opts["cookiefile"] = cookies
    return opts


def _first_entry(info: Any) -> Optional[dict]:
    if not isinstance(info, dict):
        return None
    entries = info.get("entries")
    if entries is not None and info.get("_type") in ("playlist", "multi_video"):
        for entry in entries:
            resolved = _first_entry(entry)
            if resolved:
                return resolved
        return None
    return info


def _extract_info_sync(url: str) -> dict:
    opts = _ydl_common_opts()
    with yt_dlp.YoutubeDL(opts) as ydl:
        info = ydl.extract_info(url, download=False)
    entry = _first_entry(info)
    if not entry:
        raise ExtractionError("content_unavailable", FRIENDLY_MESSAGES["content_unavailable"], 422)
    return entry


def _number(value: Any) -> Optional[float]:
    if isinstance(value, bool):
        return None
    if isinstance(value, (int, float)):
        return float(value)
    return None


def _positive_int(value: Any) -> Optional[int]:
    number = _number(value)
    if number is None or number <= 0:
        return None
    return int(number)


def _is_video_format(fmt: dict) -> bool:
    vcodec = fmt.get("vcodec")
    if vcodec == "none":
        return False
    if vcodec:
        return True
    height = fmt.get("height")
    return isinstance(height, (int, float)) and height > 0


def _is_audio_format(fmt: dict) -> bool:
    acodec = fmt.get("acodec")
    if acodec == "none":
        return False
    if acodec:
        return True
    return isinstance(fmt.get("abr"), (int, float)) and fmt.get("abr", 0) > 0


def _format_has_audio(fmt: dict) -> bool:
    acodec = fmt.get("acodec")
    return acodec not in (None, "none")


def _format_size(fmt: dict) -> Optional[int]:
    size = _positive_int(fmt.get("filesize")) or _positive_int(fmt.get("filesize_approx"))
    return size


def _normalized_formats(info: dict) -> list[dict]:
    formats = [f for f in (info.get("formats") or []) if isinstance(f, dict)]
    if not formats and info.get("url"):
        synthesized = {key: info.get(key) for key in (
            "url", "ext", "vcodec", "acodec", "height", "width", "filesize",
            "filesize_approx", "tbr", "abr", "format_note", "protocol",
        )}
        formats = [synthesized]
    return formats


def _audio_size_estimate(formats: list[dict]) -> Optional[int]:
    audio_only = [
        f for f in formats
        if _is_audio_format(f) and not _is_video_format(f) and _format_size(f)
    ]
    if not audio_only:
        audio_only = [f for f in formats if _is_audio_format(f) and _format_size(f)]
    if not audio_only:
        return None
    best = max(audio_only, key=lambda f: (_number(f.get("abr")) or 0, _number(f.get("tbr")) or 0, _format_size(f) or 0))
    return _format_size(best)


def _video_size_estimate(formats: list[dict], max_height: int, audio_size: Optional[int]) -> Optional[int]:
    candidates = []
    for fmt in formats:
        if not _is_video_format(fmt):
            continue
        height = _positive_int(fmt.get("height"))
        size = _format_size(fmt)
        if height is None or height > max_height or not size:
            continue
        candidates.append(fmt)
    if not candidates:
        return None
    best = max(candidates, key=lambda f: (_positive_int(f.get("height")) or 0, _number(f.get("tbr")) or 0))
    total = _format_size(best) or 0
    if not _format_has_audio(best) and audio_size:
        total += audio_size
    return total or None


def _build_variants(
    url: str,
    public_base: str,
    quality_available: dict[str, bool],
    video_available: bool,
    audio_available: bool,
    video_sizes: dict[str, Optional[int]],
    audio_size: Optional[int],
    allow_processing: bool,
) -> list[dict]:
    variants: list[dict] = []
    for quality in QUALITIES:
        for fmt in FORMATS:
            is_audio = fmt in AUDIO_FORMATS
            mode = "audio" if is_audio else "video"
            if is_audio:
                available = audio_available and allow_processing
                label = f"{fmt} · Audio"
                size = audio_size
            else:
                available = video_available and quality_available.get(quality, False) and allow_processing
                label = f"{fmt} · {quality}"
                size = video_sizes.get(quality)
            variants.append({
                "quality": quality,
                "format": fmt,
                "mode": mode,
                "label": label,
                "filesize": size,
                "available": bool(available),
                "download_url": _download_url(public_base, url, quality, fmt.lower(), mode),
            })
    return variants


def _build_extract_payload(info: dict, original_url: str, public_base: str, ffmpeg_ok: bool) -> dict:
    formats = _normalized_formats(info)

    heights = sorted({
        h for h in (_positive_int(f.get("height")) for f in formats if _is_video_format(f)) if h
    })
    max_height = heights[-1] if heights else (_positive_int(info.get("height")) or 0)
    has_video = any(_is_video_format(f) for f in formats) or bool(_positive_int(info.get("height")))
    has_audio = any(_format_has_audio(f) for f in formats)

    if max_height > 0:
        quality_available = {q: max_height >= QUALITY_HEIGHTS[q] for q in QUALITIES}
    else:
        # Unknown resolution: let the user pick any bucket below 4K.
        quality_available = {q: has_video and q != "4K" for q in QUALITIES}

    audio_size = _audio_size_estimate(formats) if has_audio else None
    video_sizes = {
        q: _video_size_estimate(formats, QUALITY_HEIGHTS[q], audio_size) if has_video else None
        for q in QUALITIES
    }

    webpage_url = info.get("webpage_url") or original_url
    if not isinstance(webpage_url, str) or not webpage_url:
        webpage_url = original_url

    thumbnail = info.get("thumbnail")
    if not thumbnail:
        thumbnails = info.get("thumbnails") or []
        if isinstance(thumbnails, list):
            urls = [t.get("url") for t in thumbnails if isinstance(t, dict) and t.get("url")]
            thumbnail = urls[-1] if urls else None

    uploader = info.get("uploader") or info.get("channel") or info.get("uploader_id") or None
    duration = _number(info.get("duration"))

    variants = _build_variants(
        url=original_url,
        public_base=public_base,
        quality_available=quality_available,
        video_available=has_video,
        audio_available=has_audio,
        video_sizes=video_sizes,
        audio_size=audio_size,
        allow_processing=ffmpeg_ok,
    )

    available_formats = [
        fmt for fmt in FORMATS
        if any(v["format"] == fmt and v["available"] for v in variants)
    ]
    available_qualities = [q for q in QUALITIES if quality_available.get(q) and has_video]

    return {
        "ok": True,
        "title": info.get("title") or "Genius Media",
        "duration": duration,
        "thumbnail": thumbnail,
        "uploader": uploader,
        "webpage_url": webpage_url,
        "is_direct": False,
        "qualities": available_qualities,
        "formats": available_formats,
        "variants": variants,
    }


def _build_direct_payload(url: str, meta: dict, public_base: str, ffmpeg_ok: bool) -> dict:
    title = meta.get("filename") or os.path.basename(urllib.parse.urlsplit(url).path) or "Genius Media"
    stem = os.path.splitext(title)[0] or title
    ext = (meta.get("ext") or "").lower()
    size = meta.get("size")

    quality_available = {q: True for q in QUALITIES}
    sizes = {q: size for q in QUALITIES}
    variants = _build_variants(
        url=url,
        public_base=public_base,
        quality_available=quality_available,
        video_available=True,
        audio_available=True,
        video_sizes=sizes,
        audio_size=size,
        allow_processing=ffmpeg_ok,
    )
    if not ffmpeg_ok:
        # Only the format identical to the source works without FFmpeg.
        for variant in variants:
            variant["available"] = variant["format"].lower() == ext
    available_formats = [fmt for fmt in FORMATS if any(v["format"] == fmt and v["available"] for v in variants)]
    return {
        "ok": True,
        "title": stem,
        "duration": None,
        "thumbnail": None,
        "uploader": urllib.parse.urlsplit(meta.get("final_url") or url).hostname,
        "webpage_url": url,
        "is_direct": True,
        "qualities": [q for q in QUALITIES if any(v["quality"] == q and v["mode"] == "video" and v["available"] for v in variants)],
        "formats": available_formats,
        "variants": variants,
    }


# ---------------------------------------------------------------------------
# Download + FFmpeg processing
# ---------------------------------------------------------------------------


def _video_selector(height: int) -> str:
    h = height
    return (
        f"bestvideo[height<={h}][vcodec^=avc1][ext=mp4]+bestaudio[ext=m4a]/"
        f"bestvideo[height<={h}][ext=mp4]+bestaudio[ext=m4a]/"
        f"bestvideo[height<={h}][vcodec^=avc1]+bestaudio/"
        f"bestvideo[height<={h}]+bestaudio/"
        f"best[height<={h}]/best"
    )


AUDIO_SELECTOR = "bestaudio[ext=m4a]/bestaudio/best"


def _find_downloaded(workdir: str) -> Optional[str]:
    candidates: list[str] = []
    for name in os.listdir(workdir):
        if name.startswith(".") or name.startswith("final."):
            continue
        if name.endswith((".part", ".ytdl", ".temp", ".tmp", ".json", ".jpg", ".jpeg", ".png", ".webp", ".vtt", ".srt")):
            continue
        path = os.path.join(workdir, name)
        try:
            if os.path.isfile(path) and os.path.getsize(path) > 0:
                candidates.append(path)
        except OSError:
            continue
    if not candidates:
        return None
    return max(candidates, key=lambda p: os.path.getsize(p))


def _probe_media(path: str, ffprobe: str) -> dict:
    try:
        proc = subprocess.run(
            [ffprobe, "-v", "error", "-print_format", "json", "-show_streams", path],
            capture_output=True,
            text=True,
            timeout=90,
        )
        if proc.returncode != 0:
            return {}
        data = json.loads(proc.stdout or "{}")
    except Exception:
        return {}

    video: Optional[str] = None
    audio: Optional[str] = None
    for stream in data.get("streams", []):
        if not isinstance(stream, dict):
            continue
        kind = stream.get("codec_type")
        codec = (stream.get("codec_name") or "").lower() or None
        if kind == "video" and video is None:
            disposition = stream.get("disposition") or {}
            if isinstance(disposition, dict) and disposition.get("attached_pic") == 1:
                continue  # cover art, not a real video stream
            video = codec
        elif kind == "audio" and audio is None:
            audio = codec
    return {"video": video, "audio": audio}


def _run_ffmpeg(cmd: list[str]) -> subprocess.CompletedProcess:
    return subprocess.run(
        cmd,
        capture_output=True,
        text=True,
        timeout=FFMPEG_TIMEOUT_SECONDS,
    )


def _choose_codec_args(fmt: str, probe: dict, force_transcode: bool) -> list[str]:
    video_codec = probe.get("video")
    audio_codec = probe.get("audio")
    has_audio = audio_codec is not None
    args: list[str] = []

    if fmt == "mp4":
        if video_codec == "h264" and not force_transcode:
            args += ["-c:v", "copy"]
        else:
            args += ["-c:v", "libx264", "-preset", "veryfast", "-crf", "21", "-pix_fmt", "yuv420p"]
        if has_audio:
            if audio_codec == "aac" and not force_transcode:
                args += ["-c:a", "copy"]
            else:
                args += ["-c:a", "aac", "-b:a", "192k", "-ac", "2"]
        args += ["-movflags", "+faststart", "-max_muxing_queue_size", "2048", "-f", "mp4"]
    elif fmt == "mkv":
        args += ["-c", "copy", "-sn", "-dn", "-max_muxing_queue_size", "2048", "-f", "matroska"]
    elif fmt == "m4a":
        if audio_codec == "aac" and not force_transcode:
            args += ["-c:a", "copy"]
        else:
            args += ["-c:a", "aac", "-b:a", "192k", "-ac", "2"]
        args += ["-movflags", "+faststart", "-f", "ipod"]
    elif fmt == "mp3":
        args += ["-c:a", "libmp3lame", "-b:a", "192k", "-ac", "2", "-id3v2_version", "3", "-f", "mp3"]
    return args


def _process_media(source: str, fmt: str, mode: str, workdir: str, ffmpeg: str, ffprobe: str) -> str:
    probe = _probe_media(source, ffprobe)
    video_codec = probe.get("video")
    audio_codec = probe.get("audio")

    if mode == "video" and not video_codec:
        raise ExtractionError("no_video", FRIENDLY_MESSAGES["no_video"], 422)
    if mode == "audio" and not audio_codec:
        raise ExtractionError("no_audio", FRIENDLY_MESSAGES["no_audio"], 422)

    # Already in the exact requested container? Nothing to do for MKV.
    if fmt == "mkv" and source.lower().endswith(".mkv") and video_codec:
        return source

    out_path = os.path.join(workdir, f"final.{fmt}")

    def build_cmd(force_transcode: bool) -> list[str]:
        cmd = [ffmpeg, "-y", "-hide_banner", "-loglevel", "error", "-nostdin", "-i", source]
        if fmt in ("mp4", "mkv"):
            cmd += ["-map", "0:v:0"]
            if audio_codec:
                cmd += ["-map", "0:a:0"]
        else:
            cmd += ["-map", "0:a:0"]
        cmd += _choose_codec_args(fmt, probe, force_transcode)
        cmd += [out_path]
        return cmd

    attempts = [False]
    uses_copy = (fmt in ("mp4", "m4a")) and (
        (fmt == "mp4" and video_codec == "h264" and (audio_codec is None or audio_codec == "aac"))
        or (fmt == "m4a" and audio_codec == "aac")
    )
    if uses_copy:
        attempts.append(True)

    last_error = ""
    for force_transcode in attempts:
        try:
            proc = _run_ffmpeg(build_cmd(force_transcode))
        except subprocess.TimeoutExpired:
            raise ExtractionError("processing_failed", "FFmpeg timed out while processing this media.", 504)
        if proc.returncode == 0 and os.path.isfile(out_path) and os.path.getsize(out_path) > 0:
            return out_path
        last_error = (proc.stderr or "").strip().splitlines()[-1] if (proc.stderr or "").strip() else "ffmpeg failed"
        try:
            if os.path.exists(out_path):
                os.remove(out_path)
        except OSError:
            pass

    raise ExtractionError("processing_failed", f"FFmpeg could not process this media: {last_error[:200]}", 500)


def _download_and_process(
    url: str,
    quality: str,
    fmt: str,
    mode: str,
    workdir: str,
    ffmpeg: str,
    ffprobe: str,
) -> tuple[str, str, str]:
    height = QUALITY_HEIGHTS[quality]
    opts = _ydl_common_opts()
    opts.update({
        "skip_download": False,
        "outtmpl": {"default": os.path.join(workdir, "source.%(ext)s")},
        "merge_output_format": "mkv",
        "format": _video_selector(height) if mode == "video" else AUDIO_SELECTOR,
        "writethumbnail": False,
        "writesubtitles": False,
        "writeinfojson": False,
        "concurrent_fragment_downloads": 1,
    })

    with yt_dlp.YoutubeDL(opts) as ydl:
        info = ydl.extract_info(url, download=True)
    entry = _first_entry(info) or {}
    title = entry.get("title") or "Genius Media"

    source = _find_downloaded(workdir)
    if not source:
        raise ExtractionError("download_failed", FRIENDLY_MESSAGES["download_failed"], 502)

    final_path = _process_media(source, fmt, mode, workdir, ffmpeg, ffprobe)
    download_name = f"{_safe_stem(title)}.{fmt}"
    return final_path, download_name, MEDIA_TYPES.get(fmt, "application/octet-stream")


# ---------------------------------------------------------------------------
# FastAPI app
# ---------------------------------------------------------------------------

app = FastAPI(
    title="Genius Media Extractor API",
    description="Extractor backend for the Genius Media iOS app (yt-dlp + FFmpeg).",
    version=APP_VERSION,
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=False,
    allow_methods=["*"],
    allow_headers=["*"],
)


@app.exception_handler(ExtractionError)
async def _handle_extraction_error(request: Request, exc: ExtractionError) -> JSONResponse:
    return _error_json(exc.status, exc.code, exc.message)


@app.exception_handler(RequestValidationError)
async def _handle_validation_error(request: Request, exc: RequestValidationError) -> JSONResponse:
    return _error_json(422, "invalid_request", FRIENDLY_MESSAGES["invalid_request"])


class ExtractRequest(BaseModel):
    url: str = Field(..., min_length=4, max_length=4096, description="Public media page or direct file URL")


@app.get("/")
async def root() -> dict:
    ffmpeg, ffprobe = _ffmpeg_paths()
    return {
        "name": "Genius Media Extractor API",
        "version": APP_VERSION,
        "docs": "/docs",
        "health": "/health",
        "endpoints": ["POST /extract", "GET /download", "GET /health"],
        "ffmpeg": bool(ffmpeg and ffprobe),
    }


@app.get("/health")
async def health() -> dict:
    ffmpeg, ffprobe = _ffmpeg_paths()
    return {
        "status": "ok",
        "version": APP_VERSION,
        "yt_dlp": YTDLP_VERSION,
        "ffmpeg": bool(ffmpeg and ffprobe),
    }


@app.post("/extract")
async def extract(payload: ExtractRequest, request: Request, x_api_key: Optional[str] = Header(default=None, alias="X-API-Key")) -> dict:
    _require_api_key(x_api_key)
    url = payload.url.strip()
    await run_in_threadpool(_validate_url, url)
    public_base = _public_base(request)
    ffmpeg, ffprobe = _ffmpeg_paths()
    ffmpeg_ok = bool(ffmpeg and ffprobe)

    direct_meta = await run_in_threadpool(_probe_direct_media, url)
    if direct_meta:
        return _build_direct_payload(url, direct_meta, public_base, ffmpeg_ok)

    try:
        info = await run_in_threadpool(_extract_info_sync, url)
    except ExtractionError:
        raise
    except Exception as exc:  # yt_dlp.utils.DownloadError and friends
        code, message = map_ytdlp_error(str(exc))
        status = 422 if code not in ("timeout",) else 504
        raise ExtractionError(code, message, status) from exc

    return _build_extract_payload(info, url, public_base, ffmpeg_ok)


@app.get("/download")
async def download(
    request: Request,
    url: str,
    quality: str = "1080p",
    format: str = "mp4",
    mode: str = "video",
    x_api_key: Optional[str] = Header(default=None, alias="X-API-Key"),
) -> FileResponse:
    _require_api_key(x_api_key)
    url = (url or "").strip()
    await run_in_threadpool(_validate_url, url)

    fmt = (format or "").strip().lower()
    requested_mode = (mode or "").strip().lower()
    if fmt not in ALLOWED_FORMATS:
        raise ExtractionError("invalid_format", "format must be one of: mp4, mkv, m4a, mp3.", 400)
    if fmt in ("m4a", "mp3"):
        requested_mode = "audio"
    if requested_mode not in ("video", "audio"):
        raise ExtractionError("invalid_format", "mode must be 'video' or 'audio'.", 400)
    if requested_mode == "audio" and fmt not in ("m4a", "mp3"):
        raise ExtractionError("invalid_format", "Audio mode requires format=m4a or format=mp3.", 400)
    if requested_mode == "video" and fmt not in ("mp4", "mkv"):
        raise ExtractionError("invalid_format", "Video mode requires format=mp4 or format=mkv.", 400)
    if quality not in QUALITY_HEIGHTS:
        quality = "1080p"

    ffmpeg, ffprobe = _ffmpeg_paths()
    if not (ffmpeg and ffprobe):
        raise ExtractionError("ffmpeg_unavailable", FRIENDLY_MESSAGES["ffmpeg_unavailable"], 500)

    workdir = os.path.join(_temp_root(), uuid.uuid4().hex)
    os.makedirs(workdir, exist_ok=True)

    try:
        final_path, download_name, media_type = await run_in_threadpool(
            _download_and_process, url, quality, fmt, requested_mode, workdir, ffmpeg, ffprobe
        )
    except ExtractionError:
        shutil.rmtree(workdir, ignore_errors=True)
        raise
    except Exception as exc:
        shutil.rmtree(workdir, ignore_errors=True)
        code, message = map_ytdlp_error(str(exc))
        status = 422 if code not in ("timeout",) else 504
        raise ExtractionError(code, message, status) from exc

    try:
        if not os.path.isfile(final_path) or os.path.getsize(final_path) == 0:
            raise ExtractionError("download_failed", FRIENDLY_MESSAGES["download_failed"], 502)
    except ExtractionError:
        shutil.rmtree(workdir, ignore_errors=True)
        raise

    # FileResponse supports Range requests (resumable downloads on iOS) and
    # removes the whole temporary work directory once the response completes.
    return FileResponse(
        path=final_path,
        media_type=media_type,
        filename=download_name,
        background=BackgroundTask(shutil.rmtree, workdir, True),
        headers={"Cache-Control": "no-store"},
    )


_cleanup_stale_dirs()


if __name__ == "__main__":  # pragma: no cover
    import uvicorn

    uvicorn.run("main:app", host="0.0.0.0", port=int(os.environ.get("PORT", "8000")))
