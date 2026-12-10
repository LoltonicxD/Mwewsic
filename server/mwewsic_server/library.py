"""Indexation de la bibliothèque musicale (dossier de fichiers audio)."""

from __future__ import annotations

import hashlib
import threading
from dataclasses import asdict, dataclass
from pathlib import Path

import mutagen

AUDIO_EXTENSIONS = {".mp3", ".flac", ".ogg", ".opus", ".m4a", ".aac", ".wav"}


@dataclass
class Track:
    id: str
    title: str
    artist: str
    album: str
    duration: float | None
    path: str  # chemin relatif à la racine de la bibliothèque

    def to_json(self) -> dict:
        data = asdict(self)
        data.pop("path")
        return data


def _first(tags, *keys: str) -> str | None:
    """Renvoie la première valeur non vide parmi les clés (tags « easy » de mutagen)."""
    if not tags:
        return None
    for key in keys:
        values = tags.get(key) or []
        for value in values:
            if str(value).strip():
                return str(value).strip()
    return None


def read_track(root: Path, file: Path) -> Track:
    rel = file.relative_to(root).as_posix()
    track_id = hashlib.sha1(rel.encode("utf-8")).hexdigest()[:16]
    title = artist = album = None
    duration = None
    try:
        audio = mutagen.File(file, easy=True)
        if audio is not None:
            tags = audio.tags
            title = _first(tags, "title")
            artist = _first(tags, "artist", "albumartist")
            album = _first(tags, "album")
            if audio.info is not None and getattr(audio.info, "length", None):
                duration = round(float(audio.info.length), 2)
    except Exception:  # fichier corrompu ou format exotique : on garde le nom
        pass
    return Track(
        id=track_id,
        title=title or file.stem,
        artist=artist or "Artiste inconnu",
        album=album or (file.parent.name if file.parent != root else "Album inconnu"),
        duration=duration,
        path=rel,
    )


class Library:
    def __init__(self, root: Path):
        self.root = root.resolve()
        self._tracks: dict[str, Track] = {}
        self._lock = threading.Lock()

    def scan(self) -> int:
        tracks: dict[str, Track] = {}
        if self.root.is_dir():
            for file in sorted(self.root.rglob("*")):
                if file.is_file() and file.suffix.lower() in AUDIO_EXTENSIONS:
                    track = read_track(self.root, file)
                    tracks[track.id] = track
        with self._lock:
            self._tracks = tracks
        return len(tracks)

    def all(self) -> list[Track]:
        with self._lock:
            tracks = list(self._tracks.values())
        return sorted(tracks, key=lambda t: (t.artist.lower(), t.album.lower(), t.title.lower()))

    def search(self, query: str) -> list[Track]:
        q = query.lower().strip()
        if not q:
            return self.all()
        return [t for t in self.all() if q in t.title.lower() or q in t.artist.lower() or q in t.album.lower()]

    def get(self, track_id: str) -> Track | None:
        with self._lock:
            return self._tracks.get(track_id)

    def file_of(self, track: Track) -> Path:
        path = (self.root / track.path).resolve()
        if not path.is_relative_to(self.root):
            raise ValueError("chemin hors de la bibliothèque")
        return path
