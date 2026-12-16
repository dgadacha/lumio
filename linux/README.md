# Lumio pour Linux

La version Linux de [Lumio](../README.md), pour Ubuntu 24.04 et Debian 13 ou plus récents :
interface GTK 4 et libadwaita en Python, lecteur mpv, moteur yt-dlp.

L'installation, ce que fait cette version et ce qui a été vérifié sont décrits dans le manuel :
[Lumio sous Linux](https://dgadacha.github.io/lumio/fr/wiki/linux/) (source : `docs/fr/wiki/linux.md`).

```bash
./build-deb.sh --install
```

## Organisation

| Fichier | Rôle |
|---|---|
| `lumio/models.py` | Modèles, et traduction des options en arguments yt-dlp (suit `Models.swift`) |
| `lumio/engine.py` | Appels yt-dlp : recherche, formats, installation et mise à jour du moteur (suit `Engine.swift`) |
| `lumio/stores.py` | Réglages, bibliothèque, historique, file de téléchargements (suit `Stores.swift`) |
| `lumio/paths.py`, `lumio/fmt.py` | Emplacements XDG, mise en forme en français |
| `lumio/ui/app.py` | L'application : état, fenêtre, navigation |
| `lumio/ui/pages.py` | Accueil, recherche, bibliothèque, téléchargements, réglages |
| `lumio/ui/detail.py` | Fiche d'une vidéo et options de téléchargement |
| `lumio/ui/player.py` | Lecteur : mpv dessine dans une zone OpenGL de GTK |
| `lumio/ui/widgets.py`, `lumio/ui/util.py`, `lumio/ui/style.css` | Composants communs, images, direction artistique |
| `lumio/debug.py` | Pilote de test, inactif sans la variable `LUMIO_DEBUG` |
| `build-deb.sh` | Construit le paquet `.deb` |
| `tools/verify.sh` | Rejoue les essais dans un conteneur Docker (Ubuntu ou Debian) |

`models.py`, `engine.py` et `stores.py` n'importent pas GTK. Leurs tests se lancent partout où il
y a Python 3.11 :

```bash
python3 -m unittest discover -s tests
```

## Vérifier dans un conteneur

```bash
tools/verify.sh debian:13
```

Le script construit le paquet, l'installe avec `apt` dans une image vierge, lance les tests, puis
pilote l'app sous un écran virtuel avec les parcours `tools/smoke.txt` et `tools/gestes.txt`.
Les captures d'écran et le paquet arrivent dans `build/`. Les parcours appellent vraiment
YouTube : ils demandent une connexion, et leur résultat dépend de ce que YouTube répond ce jour-là.

Chaque passage envoie plusieurs dizaines de demandes à YouTube. Répété de nombreuses fois dans la
même soirée, il finit par déclencher sa vérification anti-robot (« Sign in to confirm you're not a
bot ») sur toute la connexion, pour quelques heures : espacez les passages.
