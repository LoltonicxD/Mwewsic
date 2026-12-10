import shutil
import wave
from pathlib import Path

import pytest
from fastapi.testclient import TestClient

from mwewsic_server.main import create_app


def _make_wav(path: Path, seconds: float = 1.0):
    path.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(path), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(8000)
        w.writeframes(b"\x00\x00" * int(8000 * seconds))


@pytest.fixture
def client(tmp_path):
    _make_wav(tmp_path / "Artiste" / "Album" / "Chanson.wav")
    _make_wav(tmp_path / "Autre.wav")
    (tmp_path / "notes.txt").write_text("pas de la musique")
    return TestClient(create_app(tmp_path)), tmp_path


def test_lists_tracks(client):
    c, _ = client
    tracks = c.get("/api/tracks").json()
    assert {t["title"] for t in tracks} == {"Chanson", "Autre"}
    assert all("path" not in t for t in tracks)
    assert c.get("/api/info").json()["tracks"] == 2


def test_search(client):
    c, _ = client
    assert [t["title"] for t in c.get("/api/tracks", params={"q": "chan"}).json()] == ["Chanson"]


def test_stream_supports_range(client):
    c, _ = client
    track = c.get("/api/tracks", params={"q": "Autre"}).json()[0]
    full = c.get(f"/api/tracks/{track['id']}/stream")
    assert full.status_code == 200
    assert full.headers["content-type"].startswith("audio/")
    part = c.get(f"/api/tracks/{track['id']}/stream", headers={"Range": "bytes=0-99"})
    assert part.status_code == 206
    assert len(part.content) == 100


def test_unknown_track(client):
    c, _ = client
    assert c.get("/api/tracks/inconnu/stream").status_code == 404


def test_rescan(client):
    c, root = client
    _make_wav(root / "Nouveau.wav")
    assert c.post("/api/rescan").json() == {"tracks": 3}
