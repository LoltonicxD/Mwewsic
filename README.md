<p align="center"><img src="client/assets/logo/logo.png" width="128" alt="Logo Mwewsic"></p>

# Mwewsic

Transforme un Raspberry Pi en serveur de musique, et écoute ta bibliothèque depuis une appli Windows et Android.

```
┌──────────────────────┐   HTTP (réseau local)   ┌──────────────────────────┐
│  Raspberry Pi        │ ◄────────────────────── │  Appli Mwewsic (Flutter) │
│  server/  (Python)   │   liste + streaming     │  client/  Windows/Android│
│  ~/Musique/*.mp3…    │                         └──────────────────────────┘
└──────────────────────┘                                     │
                                                             ▼
                                         Releases GitHub (bouton « mises à jour »)
```

## Le serveur (Raspberry Pi)

Un petit serveur Python (FastAPI) qui indexe un dossier de musique (mp3, flac, ogg, opus, m4a, aac, wav), lit les tags (titre, artiste, album, durée) et diffuse les fichiers en streaming, avec la possibilité d'avancer dans un morceau.

**Tutoriel complet pas à pas (carte SD, installation, copie de la musique, connexion de l'appli) : [docs/installation-raspberry-pi.md](docs/installation-raspberry-pi.md).**

En résumé, sur le Pi :

```bash
git clone https://github.com/LoltonicxD/Mwewsic.git
cd Mwewsic/server
sudo ./deploy/install.sh            # ou : sudo ./deploy/install.sh /chemin/vers/ta/musique
```

Le script installe le service `mwewsic` sur le port 8080 (pour en changer : `sudo MWEWSIC_PORT=9000 ./deploy/install.sh`), pour ton utilisateur, avec la musique dans `~/Musique` par défaut.

Pour le lancer à la main (pour tester) :

```bash
cd server
python3 -m venv .venv && .venv/bin/pip install -r requirements.txt
MWEWSIC_MUSIC_DIR=~/Musique .venv/bin/uvicorn mwewsic_server.main:app --host 0.0.0.0 --port 8080
```

API :

| Méthode | Chemin | Rôle |
|---|---|---|
| GET | `/api/info` | Version du serveur et nombre de morceaux |
| GET | `/api/tracks?q=…` | Liste des morceaux, avec recherche optionnelle |
| GET | `/api/tracks/{id}/stream` | Fichier audio (gère `Range`) |
| POST | `/api/rescan` | Relit le dossier après ajout de musique |
| GET | `/api/online/search?q=…` | Recherche de musique en ligne (YouTube, via yt-dlp) |
| POST | `/api/downloads` | Télécharge l'audio d'un résultat (`{"video_id": "…"}`) en MP3 dans `Téléchargements/` |
| GET | `/api/downloads` | Suivi des téléchargements (statut et progression) |

La documentation interactive est sur `http://<ip-du-pi>:8080/docs`.

## L'appli (Windows et Android)

Une seule base de code Flutter dans `client/`. Au premier lancement, l'appli demande l'adresse du serveur (par exemple `http://raspberrypi.local:8080` ou `http://192.168.1.20:8080`). Elle affiche ensuite la bibliothèque, permet de chercher un morceau, et de le lire avec pause, précédent, suivant et barre de progression.

Le bouton **Ajouter** ouvre une recherche en ligne : choisis un morceau et le Pi le télécharge en MP3 (avec yt-dlp et ffmpeg) dans `~/Musique/Téléchargements`, puis l'ajoute à la bibliothèque. La progression s'affiche dans l'appli. Ne télécharge que de la musique que tu as le droit de copier, pour ton usage personnel.

Le bouton **Rechercher les mises à jour** (icône en haut à droite) interroge les [releases GitHub](https://github.com/LoltonicxD/Mwewsic/releases) du dépôt. Si une version plus récente que celle installée existe, l'appli propose d'ouvrir la page de téléchargement.

Développement :

```bash
cd client
flutter pub get
flutter run -d windows   # ou un téléphone Android branché
```

## Publier une nouvelle version

1. Monter la version dans `client/pubspec.yaml` (par exemple `version: 0.2.0+2`).
2. Créer et pousser un tag correspondant : `git tag v0.2.0 && git push origin v0.2.0`.
3. Le workflow `Release` construit l'APK Android et le zip Windows, puis publie la release. Les applis déjà installées la verront avec le bouton de mise à jour.
