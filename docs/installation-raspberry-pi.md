# Installer le serveur Mwewsic sur un Raspberry Pi

Ce guide part d'un Raspberry Pi neuf et va jusqu'à l'écoute de ta musique dans l'appli Windows ou Android. Compte environ 30 minutes.

## 1. Ce qu'il te faut

- Un Raspberry Pi 3, 4 ou 5 (un Pi 4 ou 5 est plus confortable, surtout pour les téléchargements), avec son alimentation officielle. Le système doit être en **64 bits** (le téléchargeur en a besoin).
- Une carte microSD de 16 Go ou plus, et un lecteur de carte sur ton PC.
- Une connexion réseau : un câble Ethernet branché sur ta box est le plus fiable, le Wi-Fi marche aussi.
- Ta musique en fichiers (mp3, flac, ogg, opus, m4a, aac ou wav).

## 2. Installer le système sur la carte SD

1. Sur ton PC, télécharge et installe **Raspberry Pi Imager** depuis https://www.raspberrypi.com/software/.
2. Mets la carte microSD dans le PC et lance Raspberry Pi Imager.
3. Choisis ton modèle de Raspberry Pi, puis le système **Raspberry Pi OS Lite (64-bit)** (dans « Raspberry Pi OS (other) »). La version Lite n'a pas d'écran de bureau, ce qui est parfait pour un serveur.
4. Choisis ta carte SD.
5. Quand Imager propose de personnaliser le système, remplis :
   - **Nom d'hôte** : `raspberrypi` (tu peux mettre autre chose, mais retiens-le).
   - **Nom d'utilisateur et mot de passe** : choisis-les et note-les.
   - **Wi-Fi** : le nom et le mot de passe de ton Wi-Fi, si tu n'utilises pas de câble.
   - **Pays / fuseau horaire** : France, Europe/Paris.
   - **SSH** : active-le, avec authentification par mot de passe.
6. Lance l'écriture et attends la fin.
7. Mets la carte dans le Pi, branche le câble réseau si tu en as un, puis l'alimentation. Attends 2 minutes au premier démarrage.

## 3. Se connecter au Pi depuis Windows

Ouvre **PowerShell** (touche Windows, tape « PowerShell ») et tape, en remplaçant `ton_nom` par ton nom d'utilisateur :

```powershell
ssh ton_nom@raspberrypi.local
```

Réponds `yes` à la première question, puis tape ton mot de passe (rien ne s'affiche quand tu tapes, c'est normal).

Si `raspberrypi.local` ne répond pas, trouve l'adresse IP du Pi dans l'interface de ta box (liste des appareils connectés, souvent un nom comme « raspberrypi ») et utilise-la : `ssh ton_nom@192.168.1.42`.

Toutes les commandes suivantes se tapent dans cette fenêtre, connectée au Pi.

## 4. Mettre le système à jour et installer git

```bash
sudo apt update
sudo apt full-upgrade -y
sudo apt install -y git
```

## 5. Installer Mwewsic

```bash
cd ~
git clone https://github.com/LoltonicxD/Mwewsic.git
cd Mwewsic/server
sudo ./deploy/install.sh
```

Le script installe Python et ffmpeg, crée le dossier `~/Musique`, installe le serveur dans `/opt/mwewsic` et le déclare comme service : il démarre tout seul à chaque allumage du Pi. À la fin, il affiche l'adresse à mettre dans l'appli, par exemple :

```
Mwewsic tourne. Adresse à mettre dans l'appli : http://192.168.1.42:8080
```

Note cette adresse.

Si ta musique est ailleurs (par exemple sur un disque USB), donne le dossier au script : `sudo ./deploy/install.sh /media/ton_nom/MonDisque/Musique`.

Pour vérifier que le serveur tourne :

```bash
systemctl status mwewsic
```

Tu dois voir `active (running)`. Sur ton PC, ouvre aussi `http://<adresse-du-pi>:8080/docs` dans un navigateur : la page de l'API doit s'afficher.

## 6. Copier ta musique sur le Pi

**Option simple, avec WinSCP :** installe WinSCP (https://winscp.net), connecte-toi en SFTP avec l'adresse du Pi, ton nom d'utilisateur et ton mot de passe, puis glisse tes dossiers de musique dans `/home/ton_nom/Musique`.

**Option en ligne de commande :** dans un PowerShell **sur ton PC** (pas connecté au Pi) :

```powershell
scp -r "C:\Users\TonNom\Music\*" ton_nom@raspberrypi.local:~/Musique/
```

Tu peux ranger la musique en dossiers `Artiste/Album/morceau.mp3` : le serveur lit d'abord les tags des fichiers, et utilise le nom du dossier pour l'album si les tags manquent.

Après avoir ajouté de la musique, demande au serveur de relire le dossier (dans la fenêtre connectée au Pi) :

```bash
curl -X POST http://localhost:8080/api/rescan
```

Il répond avec le nombre de morceaux trouvés, par exemple `{"tracks":245}`. Redémarrer le Pi fait aussi un nouveau scan.

**Depuis l'appli :** touche le bouton **Ajouter**, cherche un titre ou un artiste, puis touche l'icône de téléchargement à côté du résultat. Le Pi télécharge l'audio en MP3 dans `~/Musique/Téléchargements` et l'ajoute tout seul à la bibliothèque (pas besoin de rescan). Compte quelques dizaines de secondes par morceau sur un Pi 4. Ne télécharge que de la musique que tu as le droit de copier.

## 7. Donner une adresse fixe au Pi (conseillé)

Ta box peut changer l'adresse IP du Pi après un redémarrage, et l'appli ne le trouverait plus. Dans l'interface de ta box, cherche « bail DHCP statique » ou « réservation d'adresse IP » et réserve l'adresse actuelle pour le Raspberry Pi.

## 8. Connecter l'appli

1. Télécharge l'appli sur la [page des releases](https://github.com/LoltonicxD/Mwewsic/releases/latest) :
   - **Android** : le fichier `.apk`. Ouvre-le sur le téléphone et autorise l'installation d'applis de source inconnue quand on te le demande.
   - **Windows** : le fichier `.zip`. Décompresse-le et lance `mwewsic.exe`.
2. Au premier lancement, l'appli demande l'adresse du serveur : tape celle notée à l'étape 5, par exemple `http://192.168.1.42:8080`. Tu peux la changer plus tard avec l'icône serveur en haut à droite.
3. Ta bibliothèque s'affiche. Touche un morceau pour l'écouter.

Le téléphone ou le PC doit être sur le **même réseau** (même box, même Wi-Fi) que le Pi.

## 9. Mettre à jour

- **L'appli** : bouton « Rechercher les mises à jour » en haut à droite.
- **Le serveur** : connecte-toi au Pi et lance :

  ```bash
  cd ~/Mwewsic && git pull
  cd server && sudo ./deploy/install.sh
  ```

  Si tu avais donné un autre dossier de musique, redonne-le au script.

- **Le téléchargeur (yt-dlp)** : il se met à jour tout seul chaque lundi à 4 h. YouTube change souvent, donc si les téléchargements se mettent à échouer, force la mise à jour :

  ```bash
  sudo /opt/mwewsic/server/deploy/update-yt-dlp.sh
  ```

## En cas de problème

| Symptôme | À essayer |
|---|---|
| `ssh` ne trouve pas `raspberrypi.local` | Utilise l'adresse IP du Pi trouvée dans ta box. |
| L'appli dit « Impossible de joindre le serveur » | Vérifie l'adresse (avec `http://` et `:8080`), que tu es sur le même Wi-Fi, et `systemctl status mwewsic` sur le Pi. |
| Aucun morceau affiché | Vérifie que les fichiers sont bien dans `~/Musique`, puis lance le `curl -X POST …/api/rescan`. |
| La recherche ou le téléchargement en ligne échoue | Mets à jour yt-dlp (`sudo /opt/mwewsic/server/deploy/update-yt-dlp.sh`) et vérifie que le Pi a accès à Internet. |
| Voir ce que fait le serveur | `journalctl -u mwewsic -f` (Ctrl+C pour quitter). |
| Redémarrer le serveur | `sudo systemctl restart mwewsic` |

Écouter en dehors de chez toi n'est pas prévu pour l'instant : le serveur n'a pas de mot de passe, donc ne l'ouvre pas sur Internet depuis ta box.
