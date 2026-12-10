"""API HTTP du serveur Mwewsic.

Lancement : MWEWSIC_MUSIC_DIR=/chemin/vers/musique uvicorn mwewsic_server.main:app --host 0.0.0.0 --port 8080
"""

from __future__ import annotations

import mimetypes
import os
from pathlib import Path

from fastapi import FastAPI, HTTPException, Query
from fastapi.responses import FileResponse

from . import __version__
from .library import Library

mimetypes.add_type("audio/flac", ".flac")
mimetypes.add_type("audio/ogg", ".opus")
mimetypes.add_type("audio/mp4", ".m4a")


def create_app(music_dir: Path | None = None) -> FastAPI:
    music_dir = music_dir or Path(os.environ.get("MWEWSIC_MUSIC_DIR", "~/Musique")).expanduser()
    library = Library(music_dir)
    library.scan()

    app = FastAPI(title="Mwewsic", version=__version__)
    app.state.library = library

    @app.get("/api/info")
    def info():
        return {"name": "Mwewsic", "version": __version__, "tracks": len(library.all())}

    @app.get("/api/tracks")
    def tracks(q: str = Query("", description="Recherche par titre, artiste ou album")):
        return [t.to_json() for t in library.search(q)]

    @app.get("/api/tracks/{track_id}")
    def track(track_id: str):
        t = library.get(track_id)
        if t is None:
            raise HTTPException(404, "Morceau introuvable")
        return t.to_json()

    @app.get("/api/tracks/{track_id}/stream")
    def stream(track_id: str):
        t = library.get(track_id)
        if t is None:
            raise HTTPException(404, "Morceau introuvable")
        path = library.file_of(t)
        if not path.is_file():
            raise HTTPException(404, "Fichier absent, relance un scan")
        media_type = mimetypes.guess_type(path.name)[0] or "application/octet-stream"
        # FileResponse gère les requêtes Range : le client peut avancer dans le morceau.
        return FileResponse(path, media_type=media_type)

    @app.post("/api/rescan")
    def rescan():
        return {"tracks": library.scan()}

    return app


app = create_app()
