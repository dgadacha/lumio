# Lumio sous Linux (Ubuntu et Debian)

[Accueil](../index.md) › Prise en main

Lumio existe aussi pour Linux. Ce n'est pas l'app du Mac recompilée : c'est une seconde
application, écrite pour le bureau Linux, qui reprend le même moteur (yt-dlp), les mêmes options
de téléchargement et la même présentation. Son code est dans le dossier `linux/` du dépôt.

![Fiche d'une vidéo dans Lumio pour Linux : formats proposés, résolution, codec](../../screenshots/linux-fiche.jpg)

!!! note "Une première version"
    Cette version couvre le cœur de Lumio. Les abonnements, la file « Lire ensuite », les films
    et séries du disque, le mode TV et la télécommande sur le téléphone n'y sont pas encore :
    voir [Ce qui n'y est pas encore](#ce-qui-ny-est-pas-encore).

## Ce qu'il faut

- **Ubuntu 24.04 LTS** ou plus récent, ou **Debian 13** ou plus récent. Les versions plus anciennes
  n'ont pas les bibliothèques nécessaires (GTK 4.12, libadwaita 1.5).
- Une connexion au premier lancement : Lumio y installe sa propre copie de yt-dlp.

Le paquet ne contient que du Python : le même fichier `.deb` s'installe sur un PC (amd64) comme
sur une machine ARM (arm64).

## Installation

<ol class="lu-steps" markdown>
<li markdown>
**Installez de quoi récupérer les sources et construire le paquet.**

```bash
sudo apt install git dpkg-dev
```
</li>
<li markdown>
**Récupérez les sources.**

```bash
git clone https://github.com/dgadacha/lumio.git
```
</li>
<li markdown>
**Construisez le paquet et installez-le.**

```bash
cd lumio/linux && ./build-deb.sh --install
```

Le script assemble `build/lumio_0.1.0_all.deb`, puis le confie à `apt`, qui installe avec lui tout
ce dont Lumio a besoin. Sans `--install`, le paquet reste dans `build/` ; vous l'installez alors
avec `sudo apt install ./build/lumio_0.1.0_all.deb`.
</li>
<li markdown>
**Lancez Lumio** depuis le menu des applications, ou avec la commande `lumio`.
</li>
</ol>

### Ce que le paquet installe avec lui

`apt` s'en charge ; la liste est là pour savoir ce qui arrive sur la machine.

| Paquet | Rôle |
|---|---|
| `python3`, `python3-gi`, `python3-gi-cairo` | Le langage de l'app et son lien avec GTK |
| `gir1.2-gtk-4.0`, `gir1.2-adw-1`, `gir1.2-graphene-1.0` | L'interface : GTK 4 et libadwaita |
| `libmpv2`, `python3-mpv` | Le lecteur vidéo, mpv |
| `ffmpeg` | Assemble la vidéo et l'audio des téléchargements |
| `python3-venv` | L'environnement isolé où Lumio range son yt-dlp |
| `adwaita-icon-theme`, `librsvg2-common` | Les icônes de l'interface |
| `ca-certificates` | Les connexions sécurisées |

Pour essayer sans rien installer, installez ces paquets vous-même puis lancez l'app depuis les
sources :

```bash
sudo apt install python3-gi python3-gi-cairo gir1.2-gtk-4.0 gir1.2-adw-1 gir1.2-graphene-1.0 libmpv2 python3-mpv python3-venv ffmpeg adwaita-icon-theme librsvg2-common
```

```bash
./lumio.sh
```

## Premier lancement

Lumio installe sa copie de yt-dlp dans `~/.local/share/lumio/engine/`, avec le moteur JavaScript
dont yt-dlp a besoin pour YouTube (deno, absent des dépôts d'Ubuntu et de Debian). Un bandeau
l'annonce sur l'accueil ; comptez une minute. Rien d'autre n'est modifié sur le système.

Le moteur est ensuite **mis à jour une fois par jour**, au lancement ou pendant que l'app est
ouverte, quand aucun téléchargement n'est en cours.
L'interrupteur et le bouton « Mettre à jour » sont dans **Réglages → Moteur de téléchargement**.

## Ce que fait cette version

- **Accueil en rangées**, avec une vidéo à la une et une rangée « Reprendre la lecture ». Les
  rangées se modifient dans les Réglages : une ligne « Titre | recherche » par rangée.
- **Recherche** par mots-clés, ou en collant le lien d'une vidéo, d'une playlist ou d'une chaîne.
- **Fiche d'une vidéo** avec les formats réellement proposés : vidéo ou audio seul, résolution,
  codec (H.264, AV1, VP9), format audio (M4A, MP3, Opus, FLAC), piste doublée, sous-titres,
  chapitres, retrait des segments sponsorisés.
- **Lecture en streaming** avec reprise là où vous vous étiez arrêté, choix de la définition,
  sous-titres chargés à la demande, piste audio, vitesse.
- **Bibliothèque** : ce qui est téléchargé se lit sans connexion. Un clic droit sur une carte
  ouvre le dossier ou met le titre à la corbeille.
- **Téléchargements** : progression, débit, temps restant, annulation, deux à la fois.

Le lecteur étant mpv, deux limites du Mac disparaissent : le **streaming n'est pas plafonné à
1080p** (réglez le plafond dans **Réglages → Lecture**, jusqu'à la 4K), et les fichiers **VP9 et
AV1 se lisent dans l'app**.

### Raccourcis du lecteur

| Touche | Action |
|---|---|
| ++space++ ou ++k++ | Lecture / pause |
| ++left++ ++right++ ou ++j++ ++l++ | Reculer / avancer de 10 secondes |
| ++up++ ++down++, molette | Volume |
| ++m++ | Couper ou rétablir le son |
| ++f++, double-clic | Plein écran |
| ++1++ à ++9++, ++0++ | Sauter à 10–90 % de la vidéo, ou revenir au début |
| ++esc++ | Quitter le plein écran, puis le lecteur |

Dans le reste de l'app : ++ctrl+f++ place le curseur dans la recherche, ++esc++ ou ++alt+left++
referme une fiche, ++ctrl+q++ quitte.

## Ce qui n'y est pas encore

Par rapport à la version macOS, il manque : les abonnements et « À regarder plus tard », la file
d'attente « Lire ensuite », l'onglet Catégories et les pages de chaînes, les films et séries du
disque, le mode TV, la télécommande sur le téléphone, la palette de commandes, le lecteur réduit,
l'aperçu au survol, l'enchaînement automatique, et les options Claude et TMDB.

## Où sont les données

| Quoi | Où |
|---|---|
| Vidéos, miniatures et sous-titres `.vtt` | `Lumio/` dans votre dossier Vidéos (modifiable dans les réglages) |
| Index de la bibliothèque, historique et positions de lecture, réglages | `~/.local/share/lumio/` |
| Copie privée de yt-dlp | `~/.local/share/lumio/engine/` |
| Vignettes gardées en cache, accueil gardé six heures | `~/.cache/lumio/` |

## Mettre à jour ou désinstaller

Pour mettre à jour, récupérez les sources et reconstruisez :

```bash
cd lumio && git pull && cd linux && ./build-deb.sh --install
```

Pour désinstaller :

```bash
sudo apt remove lumio
```

Vos vidéos et vos données restent en place. Pour les effacer aussi, supprimez les dossiers du
tableau ci-dessus.

## Problèmes fréquents

### « Le moteur n'a pas pu être installé »

Vérifiez la connexion, puis relancez depuis **Réglages → Moteur de téléchargement → Mettre à
jour**. Si le message cite `python3-venv`, installez-le :

```bash
sudo apt install python3-venv
```

### L'accueil reste vide, ou une vidéo est refusée

YouTube change souvent. Mettez le moteur à jour depuis les Réglages, puis réessayez.

### « Sign in to confirm you're not a bot »

YouTube limite les connexions qui lui envoient beaucoup de demandes en peu de temps. Le blocage se
lève de lui-même, en général en quelques heures : réessayez plus tard.

### Image noire ou saccadée dans le lecteur

Le lecteur dessine avec OpenGL. Mettez à jour le pilote graphique ; dans une machine virtuelle,
activez l'accélération 3D. En dernier recours, baissez la qualité maximale en streaming dans les
Réglages.

### Certaines vignettes restent grises

Quelques vignettes de YouTube sont au format WebP. Le paquet qui les lit est installé avec Lumio,
sauf si vous avez désactivé les paquets recommandés :

```bash
sudo apt install webp-pixbuf-loader
```

## Ce qui a été vérifié

Cette version a été construite et essayée dans des conteneurs **Debian 13**, **Ubuntu 24.04** et
**Ubuntu 26.04**, sur processeur ARM, avec un écran virtuel et un rendu logiciel. Le paquet est
construit, installé par `apt` dans une image vierge, puis l'app est pilotée de bout en bout : installation du moteur, accueil, recherche, fiche, streaming, téléchargement vidéo et
audio, lecture depuis la bibliothèque, sous-titres, changement de définition, vrais clics et
vraies touches. Le script `linux/tools/verify.sh` rejoue ces essais.

Elle n'a **pas** été essayée sur un vrai bureau : ni sur un PC (amd64), ni sous Wayland, ni avec
une carte graphique, une sortie son ou un gestionnaire de fenêtres (donc pas le plein écran, ni
le choix d'un dossier dans les Réglages). La lecture AV1 n'a pas été essayée non plus. Si quelque chose cloche chez vous,
[ouvrez un ticket](https://github.com/dgadacha/lumio/issues).
