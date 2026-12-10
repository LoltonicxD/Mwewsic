"""Recherche de musique en ligne et téléchargement de l'audio sur le Pi, avec yt-dlp.

L'audio est extrait en MP3 par ffmpeg (paquet système) dans <musique>/Téléchargements,
puis la bibliothèque est réindexée.
"""

from __future__ import annotations

import re
import threading
import uuid
from collections.abc import Callable
from dataclasses import asdict, dataclass, field
from pathlib import Path
from typing import Any

VIDEO_ID = re.compile(r"^[A-Za-z0-9_-]{11}$")
DOWNLOAD_SUBDIR = "Téléchargements"


def _default_ydl_factory(options: dict) -> Any:
    from yt_dlp import YoutubeDL

    return YoutubeDL(options)


@dataclass
class SearchResult:
    id: str
    title: str
    channel: str
    duration: float | None
    thumbnail: str | None


@dataclass
class DownloadJob:
    id: str
    video_id: str
    title: str
    status: str = "en_attente"  # en_attente, telechargement, conversion, termine, erreur
    progress: float = 0.0  # 0 à 1
    error: str | None = None
    file: str | None = field(default=None, repr=False)

    def to_json(self) -> dict:
        data = asdict(self)
        data.pop("file")
        return data


class Downloader:
    def __init__(
        self,
        music_dir: Path,
        on_finished: Callable[[], Any],
        ydl_factory: Callable[[dict], Any] = _default_ydl_factory,
        max_jobs: int = 50,
    ):
        self.target_dir = music_dir / DOWNLOAD_SUBDIR
        self._on_finished = on_finished
        self._ydl_factory = ydl_factory
        self._jobs: dict[str, DownloadJob] = {}
        self._lock = threading.Lock()
        self._queue_lock = threading.Lock()  # un téléchargement à la fois pour ménager le Pi
        self._max_jobs = max_jobs

    # --- Recherche -------------------------------------------------------

    def search(self, query: str, limit: int = 15) -> list[SearchResult]:
        query = query.strip()
        if not query:
            return []
        options = {"quiet": True, "no_warnings": True, "extract_flat": "in_playlist", "skip_download": True}
        with self._ydl_factory(options) as ydl:
            info = ydl.extract_info(f"ytsearch{limit}:{query}", download=False)
        results = []
        for entry in (info or {}).get("entries") or []:
            video_id = entry.get("id")
            if not video_id or not VIDEO_ID.match(video_id):
                continue
            thumbnails = entry.get("thumbnails") or []
            results.append(
                SearchResult(
                    id=video_id,
                    title=entry.get("title") or video_id,
                    channel=entry.get("channel") or entry.get("uploader") or "",
                    duration=entry.get("duration"),
                    thumbnail=thumbnails[-1]["url"] if thumbnails else entry.get("thumbnail"),
                )
            )
        return results

    # --- Téléchargements -------------------------------------------------

    def jobs(self) -> list[DownloadJob]:
        with self._lock:
            return list(reversed(self._jobs.values()))

    def get(self, job_id: str) -> DownloadJob | None:
        with self._lock:
            return self._jobs.get(job_id)

    def start(self, video_id: str, title: str = "") -> DownloadJob:
        if not VIDEO_ID.match(video_id):
            raise ValueError("identifiant de vidéo invalide")
        job = DownloadJob(id=uuid.uuid4().hex[:12], video_id=video_id, title=title or video_id)
        with self._lock:
            self._jobs[job.id] = job
            # On oublie les plus anciens téléchargements terminés.
            while len(self._jobs) > self._max_jobs:
                oldest = next(iter(self._jobs))
                if self._jobs[oldest].status not in ("termine", "erreur"):
                    break
                del self._jobs[oldest]
        threading.Thread(target=self._run, args=(job,), daemon=True).start()
        return job

    def _run(self, job: DownloadJob) -> None:
        with self._queue_lock:
            try:
                self._download(job)
                job.status, job.progress = "termine", 1.0
            except Exception as exc:  # noqa: BLE001 - on remonte le message à l'appli
                job.status, job.error = "erreur", str(exc)
                return
        self._on_finished()

    def _download(self, job: DownloadJob) -> None:
        self.target_dir.mkdir(parents=True, exist_ok=True)

        def hook(d: dict) -> None:
            if d.get("status") == "downloading":
                job.status = "telechargement"
                total = d.get("total_bytes") or d.get("total_bytes_estimate")
                if total:
                    job.progress = min(0.95, 0.95 * d.get("downloaded_bytes", 0) / total)
            elif d.get("status") == "finished":
                job.status, job.progress = "conversion", 0.95

        options = {
            "quiet": True,
            "no_warnings": True,
            "noplaylist": True,
            "format": "bestaudio/best",
            "outtmpl": str(self.target_dir / "%(artist,uploader)s - %(track,title)s.%(ext)s"),
            "restrictfilenames": False,
            "windowsfilenames": True,
            "noprogress": True,
            "progress_hooks": [hook],
            "postprocessors": [
                {"key": "FFmpegExtractAudio", "preferredcodec": "mp3", "preferredquality": "192"},
                {"key": "FFmpegMetadata"},
            ],
        }
        job.status = "telechargement"
        with self._ydl_factory(options) as ydl:
            info = ydl.extract_info(f"https://www.youtube.com/watch?v={job.video_id}", download=True)
        if info and info.get("title"):
            job.title = info["title"]
