import time
import wave
from pathlib import Path

from fastapi.testclient import TestClient

from mwewsic_server.main import create_app


class FakeYDL:
    """Imite yt_dlp.YoutubeDL : renvoie des résultats et « télécharge » un fichier wav."""

    calls: list = []

    def __init__(self, options):
        self.options = options

    def __enter__(self):
        return self

    def __exit__(self, *exc):
        return False

    def extract_info(self, url, download=False):
        FakeYDL.calls.append((url, download))
        if url.startswith("ytsearch"):
            return {
                "entries": [
                    {"id": "dQw4w9WgXcQ", "title": "Une chanson", "channel": "Artiste", "duration": 213,
                     "thumbnails": [{"url": "https://i.ytimg.com/a.jpg"}]},
                    {"id": "pas-valide", "title": "ignoré"},
                ]
            }
        if "fail" in url:
            raise RuntimeError("vidéo indisponible")
        for hook in self.options["progress_hooks"]:
            hook({"status": "downloading", "downloaded_bytes": 50, "total_bytes": 100})
            hook({"status": "finished"})
        out = Path(self.options["outtmpl"].replace("%(artist,uploader)s - %(track,title)s.%(ext)s", "Artiste - Une chanson.wav"))
        with wave.open(str(out), "wb") as w:
            w.setnchannels(1)
            w.setsampwidth(2)
            w.setframerate(8000)
            w.writeframes(b"\x00\x00" * 800)
        return {"title": "Une chanson"}


def _client(tmp_path):
    return TestClient(create_app(tmp_path, ydl_factory=FakeYDL))


def _wait(client, job_id):
    for _ in range(100):
        job = client.get(f"/api/downloads/{job_id}").json()
        if job["status"] in ("termine", "erreur"):
            return job
        time.sleep(0.02)
    raise AssertionError("téléchargement bloqué")


def test_search_filters_invalid_ids(tmp_path):
    c = _client(tmp_path)
    results = c.get("/api/online/search", params={"q": "chanson"}).json()
    assert results == [{"id": "dQw4w9WgXcQ", "title": "Une chanson", "channel": "Artiste",
                        "duration": 213, "thumbnail": "https://i.ytimg.com/a.jpg"}]


def test_download_adds_track_to_library(tmp_path):
    c = _client(tmp_path)
    job = c.post("/api/downloads", json={"video_id": "dQw4w9WgXcQ", "title": "Une chanson"}).json()
    done = _wait(c, job["id"])
    assert done["status"] == "termine" and done["progress"] == 1.0
    assert (tmp_path / "Téléchargements" / "Artiste - Une chanson.wav").exists()
    titles = [t["title"] for t in c.get("/api/tracks").json()]
    assert "Artiste - Une chanson" in titles
    assert c.get("/api/downloads").json()[0]["id"] == job["id"]


def test_download_error_is_reported(tmp_path):
    c = _client(tmp_path)
    job = c.post("/api/downloads", json={"video_id": "fail0000000"}).json()
    done = _wait(c, job["id"])
    assert done["status"] == "erreur" and "indisponible" in done["error"]


def test_rejects_arbitrary_urls(tmp_path):
    c = _client(tmp_path)
    r = c.post("/api/downloads", json={"video_id": "https://exemple.com/x"})
    assert r.status_code == 400
