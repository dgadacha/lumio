<div align="center">

<img src="docs/icon.png" width="128" alt="Icône de Lumio">

<h1><img src="docs/wordmark.png" width="340" alt="Lumio"></h1>

**Un client YouTube local pour macOS, pensé comme une plateforme de streaming.**

Parcourez un catalogue en rangées, regardez tout de suite en streaming ou téléchargez
dans le format de votre choix pour regarder hors ligne.

![macOS 14+](https://img.shields.io/badge/macOS-14%2B-111111?logo=apple&logoColor=white)
![Swift 5.9](https://img.shields.io/badge/Swift-5.9-FA3C20?logo=swift&logoColor=white)
![SwiftUI](https://img.shields.io/badge/SwiftUI-natif-1E1E22)
![Moteur yt-dlp](https://img.shields.io/badge/moteur-yt--dlp-FA3C20)
![Licence MIT](https://img.shields.io/badge/licence-MIT-1E1E22)

<img src="docs/screenshots/home.jpg" alt="Accueil de Lumio : bannière à la une et rangées de vidéos">

**[Manuel : installer et prendre en main Lumio](https://dgadacha.github.io/lumio/fr/)**

</div>

[English](README.md) · **Français**

L'interface existe en français et en anglais : elle suit la langue de votre Mac.

## Fonctionnalités

| | |
|---|---|
| **Accueil en rangées** | Une bannière « À la une », puis des rangées horizontales par thème, modifiables dans les réglages, que vous réordonnez ou masquez à votre goût. |
| **Navigation** | Retour et suivant comme dans un navigateur, palette de commandes (`⌘K`), parcours des cartes aux flèches, pages de chaînes avec bannière et avatar. |
| **Catégories** | Un onglet pour explorer par thème (documentaires, histoire, musique live…) ou par chaîne (ARTE, France Culture, CNRS…). |
| **Recherche** | Par mots-clés, ou en collant le lien d'une vidéo, d'une playlist ou d'une chaîne. |
| **Films et séries du disque** | Lumio analyse vos dossiers, range vos fichiers par série et par saison, et les lit, MKV compris. Chaque œuvre a sa fiche, avec synopsis et genres. |
| **Lecture immédiate** | Un bouton « Regarder » lit la vidéo en streaming, sans rien télécharger, avec reprise là où vous vous êtes arrêté. |
| **Téléchargement à la carte** | Vidéo ou audio seul, résolution jusqu'à la 4K/8K, codec, piste audio doublée, sous-titres, chapitres. |
| **Bibliothèque hors ligne** | Tout ce qui est téléchargé se lit sans connexion, avec reprise là où vous vous êtes arrêté. |
| **Lecteur intégré** | Commandes épurées, panneaux Audio et Sous-titres, choix de l'épisode, enchaînement automatique, vitesse, qualité en streaming, plein écran, lecteur réduit et raccourcis clavier. |
| **Lire ensuite** | Une file d'attente : ajoutez des vidéos depuis une carte, une fiche ou le téléphone, elles s'enchaînent toutes seules dans l'ordre choisi. |
| **Mode TV et télécommande** | L'interface s'agrandit pour un téléviseur, et un téléphone la pilote après avoir scanné un QR code, sans rien installer. |
| **Abonnements et « À regarder plus tard »** | Suivez des chaînes pour retrouver leurs dernières vidéos sur l'accueil, et mettez des vidéos de côté. |
| **Affiches (TMDB), en option** | Avec une clé TMDB gratuite : affiches, images de fond et résumés d'épisodes pour vos films et séries. |
| **Claude, en option** | Avec votre clé API : des rangées « Pour vous » d'après ce que vous regardez, et les synopsis de vos films et séries. |
| **Espace disque** | Ce que Lumio occupe, vidéos triées par taille, suppression des vidéos déjà vues, vidage du cache. |
| **Téléchargements en file** | Progression, débit, temps restant et annulation, deux téléchargements à la fois. |

### Choisir le format, la résolution et les sous-titres

<img src="docs/screenshots/detail.jpg" alt="Fiche d'une vidéo avec les options de téléchargement">

Lumio lit les formats réellement proposés pour chaque vidéo et n'affiche que ceux qui existent.

| Option | Choix |
|---|---|
| Type | Vidéo, ou audio seul |
| Résolution | Toutes celles de la vidéo, de 144p à la 4K/8K |
| Codec vidéo | H.264 (MP4), AV1 (MP4), VP9 (MKV) |
| Format audio | M4A, MP3, Opus, FLAC |
| Piste audio | Originale ou doublée, quand la vidéo en propose plusieurs |
| Sous-titres | Pistes manuelles et automatiques, plusieurs langues à la fois |
| Extras | Miniature et métadonnées intégrées, chapitres, retrait des segments sponsorisés |

### Regarder, en streaming ou hors ligne

Le bouton **Regarder** lance la lecture immédiatement : Lumio demande à YouTube son flux adaptatif
et le confie au lecteur système. La qualité s'ajuste au débit, jusqu'en 1080p, et se plafonne depuis
le lecteur. Les sous-titres se chargent à la demande. Une vidéo téléchargée se lit, elle, sans
connexion et dans la résolution choisie, 4K comprise.

<img src="docs/screenshots/player.jpg" alt="Écran de pause du lecteur : titre, chaîne, temps restant et vidéo à suivre">

| Touche | Action |
|---|---|
| `Espace` | Lecture / pause |
| `←` `→` | Reculer / avancer de 10 secondes |
| `↑` `↓` | Volume |
| `F` | Plein écran |
| `K` | Lecture / pause |
| `J` `L` | Reculer / avancer de 10 secondes |
| `M` | Couper ou rétablir le son |
| `1` à `9`, `0` | Sauter à 10–90 % de la vidéo, ou revenir au début (touches de la rangée du haut) |
| Molette | Volume |
| Double-clic | Plein écran |
| `Échap` | Fermer le panneau ouvert, puis quitter le plein écran, puis le lecteur |

Chaque action s'accompagne d'un bref retour visuel au centre de l'image.

- **Bandeau d'informations** : dès que le pointeur bouge, le haut de l'image affiche la chaîne (avatar,
  abonnés, bouton d'abonnement), le titre, les vues, l'année et la définition affichée, avec les
  raccourcis « À regarder plus tard » et « Télécharger ». Un clic sur la chaîne ouvre sa page sans
  couper la vidéo, qui passe dans le lecteur réduit.
- **Écran de pause** : après un instant de pause, la vidéo se présente : titre, chaîne, chapitre en
  cours, description, temps restant et heure de fin, et la vidéo suivante en un clic.
- **Chapitres** : ils sont marqués sur la barre de progression et nommés au survol.
- **Langue d'origine** : une vidéo YouTube démarre toujours dans la langue où elle a été tournée,
  jamais sur un doublage automatique. Les doublages restent disponibles dans le menu des pistes.
- **Vidéo suivante** : en fin de vidéo, la suivante de la liste d'où vous venez (résultats, catégorie,
  abonnements, « À regarder plus tard ») démarre après un compte à rebours annulable. Réglable.
  Si la file d'attente n'est pas vide, c'est elle qui passe d'abord.
- **Sponsors passés d'office** : les passages sponsorisés, l'autopromotion, les rappels d'abonnement,
  les intros et les génériques de fin signalés par la communauté sont sautés pendant la lecture, en
  streaming comme hors ligne. Ils sont teintés en vert sur la barre de progression, et un bouton
  « Revenir » (ou `Entrée`) ramène au passage si vous vouliez le voir ; pendant qu'il joue, le même
  bouton propose de le passer. Lumio ne transmet que le début
  d'une empreinte de l'identifiant de la vidéo : le service ne peut pas savoir laquelle vous regardez.
  Réglable, intros et génériques à part.

### Lire ensuite : la file d'attente

<img src="docs/screenshots/queue.jpg" alt="Panneau de la file d'attente : trois vidéos, boutons pour réordonner et retirer">

- **Ajouter** : le bouton de la fiche d'une vidéo, le bouton qui apparaît au survol d'une carte, ou un
  clic droit (« Ajouter à la file d'attente », ou « Lire juste après » pour la placer en tête). Depuis
  le téléphone, le bouton **+** de chaque vidéo fait la même chose. Chaque ajout s'annule.
- **Enchaîner** : la tête de la file passe avant toute autre suite, épisode suivant compris. Elle
  s'affiche dans la carte « À suivre » de l'écran de pause et du compte à rebours, et le bouton
  « suivant » du lecteur ou de la télécommande la lance tout de suite. Une vidéo qui démarre quitte la
  file ; une vidéo que YouTube ne sert plus est écartée, et la suivante prend sa place.
- **Organiser** : le bouton **File d'attente** du menu latéral (ou la palette) ouvre le panneau :
  monter, descendre, retirer, lire une vidéo tout de suite, tout lire ou tout vider. Il se parcourt
  aux flèches comme une fiche.
- La file est gardée d'un lancement à l'autre, sur votre Mac.

### Naviguer

- **Menu latéral** : les pages de l'app et vos chaînes suivies sont à gauche. Le bouton en tête du
  menu, ou `⌃⌘S`, le plie en une colonne d'icônes ; l'app retient votre choix. Les avatars des chaînes sont gardés sur le disque
  (rafraîchis tous les quatorze jours) : ils s'affichent dès le lancement, sans rien redemander.
- **Mode TV** : pour un Mac branché sur un téléviseur. Toute l'interface (textes, cartes, boutons,
  commandes du lecteur, sous-titres) grandit d'un même facteur, calculé d'après la taille de
  l'écran, et la fenêtre passe en plein écran. Il s'active par le bouton « Mode TV » du menu latéral,
  `⌃⌘T`, la palette ou les Réglages ; les flèches, Entrée et Échap suffisent ensuite pour tout parcourir.
- **À la une, d'après ce que vous regardez** : la vidéo mise en avant sur l'accueil est choisie parmi
  les nouveautés de vos abonnements, les suggestions tirées de votre historique, les chaînes que vous
  regardez souvent et votre dernière recherche, en écartant ce que vous avez déjà vu et les formats
  courts. La raison s'affiche à côté de « À la une ». Le choix se fait sur ce Mac, sans requête de plus.
<img src="docs/screenshots/remote.jpg" width="320" alt="La télécommande sur un téléphone : vidéo en cours, croix directionnelle">

- **Télécommande sur le téléphone** : Lumio affiche un QR code (bouton « Télécommande » du menu
  latéral, palette ou Réglages) ; le téléphone le scanne et ouvre une page qui pilote l'app, sans
  rien installer. Lecture et pause, avance, volume, vidéo suivante, croix directionnelle, pages,
  mode TV, et une recherche dont les résultats se lancent sur l'écran. Elle est éteinte par défaut.
  Une fois activée, Lumio écoute sur le réseau local (port 8642, HTTP simple) : chaque appel porte
  un lien secret transmis par le QR code, seules les adresses d'un réseau privé sont servies, et la
  page ne donne accès ni aux fichiers, ni aux réglages, ni aux téléchargements. À réserver au réseau
  de la maison ; « Nouveau lien » révoque les téléphones déjà reliés.
- **Retour et suivant** : les flèches de la barre du haut, `⌘[` / `⌘]`, `⌘←` / `⌘→`, les boutons
  latéraux de la souris ou le balayage à trois doigts ramènent à la page précédente, fiche ouverte
  et position de défilement comprises.
- **Palette de commandes** (`⌘K`) : un seul champ pour aller à une page, une chaîne suivie, une
  catégorie, un film ou une série du disque, une vidéo déjà croisée, ou lancer une recherche.
- **Au clavier** : les flèches parcourent les cartes, `Entrée` ouvre la fiche, `Espace` lance la
  lecture, `Échap` ferme. `⌘F` ou `/` place le curseur dans la recherche ; la flèche bas en ressort.
  Les flèches parcourent aussi les boutons, les fiches ouvertes (épisodes, saisons, options de
  téléchargement) et les Réglages : tout ce qui se fait au clavier se fait depuis la télécommande.
- **Cartes** : après un court survol, la vidéo joue quelques secondes dans la vignette, sans le son,
  et trois boutons apparaissent (regarder, mettre de côté, télécharger). Le nom de la chaîne, sous la
  carte, mène à sa page. Une pastille « Vu » marque les vidéos regardées jusqu'au bout. L'aperçu se
  désactive dans les réglages.
- **Annulation** : retirer une vidéo mise de côté, se désabonner ou mettre un téléchargement à la
  corbeille affiche un message avec « Annuler ».

### Réglages

<img src="docs/screenshots/settings.jpg" alt="Réglages de Lumio, rubrique Lecture">

Les réglages sont rangés en cinq rubriques : **Lecture** (enchaînement, aperçus, mode TV,
télécommande), **Accueil** (suggestions de Claude, rangées), **Films et séries** (dossiers analysés,
affiches, descriptions), **Téléchargements** (dossier, résolution par défaut, moteur) et **Stockage**
(répartition de l'espace, téléchargements les plus lourds, cache, historique).

### Abonnements et vidéos mises de côté

<img src="docs/screenshots/subscriptions.jpg" alt="Onglet Mes abonnements : chaînes suivies et leurs dernières vidéos">

- **Abonnements** : depuis la fiche d'une vidéo ou par un clic droit sur une carte, abonnez-vous à sa
  chaîne. L'onglet **Mes abonnements** réunit vos chaînes (un clic ouvre leur page, un clic droit
  désabonne) et leurs dernières vidéos rangées par date, avec un filtre « Non vues » ; l'accueil en
  garde une rangée. Aucun compte YouTube n'est nécessaire : la liste reste sur votre Mac.
- **Catégories d'abonnements** : rangez vos chaînes par catégorie (clic droit sur une chaîne →
  « Ranger dans », bouton `+` pour en créer une). Les catégories filtrent l'onglet et regroupent les
  chaînes dans le menu de gauche. Avec les suggestions par Claude activées, « Ranger avec Claude »
  classe d'un coup les chaînes sans catégorie (ou toutes, s'il n'y en a encore aucune), avec un bouton
  pour annuler.
- **Chaînes à découvrir** (avec les suggestions par Claude activées) : sur la page d'une chaîne, le
  bouton « Chaînes similaires » propose des chaînes proches ; l'onglet **Mes abonnements** en suggère
  d'après celles que vous suivez. Chaque nom proposé est vérifié sur YouTube avant d'être affiché.
- **À regarder plus tard** : le signet de la fiche, ou le clic droit sur une carte, met une vidéo de
  côté. Elle apparaît dans une rangée dédiée de l'accueil.

### Lecteur réduit

Le bouton à gauche du plein écran détache la vidéo dans une petite fenêtre flottante, qui reste
au-dessus des autres. La fenêtre principale redevient alors utilisable pour parcourir l'app. Au survol,
la petite fenêtre affiche une barre de progression cliquable, lecture et pause, les sauts de dix
secondes, le retour au lecteur et la fermeture ; les sous-titres y restent affichés. Elle se déplace,
se redimensionne en gardant son format, et retient sa place. L'épisode suivant, ou une autre vidéo
lancée depuis l'app, continue dans cette même petite fenêtre.

### Aperçu au survol et espace disque

- **Aperçu** : en survolant la barre de progression, une vignette montre l'image à l'endroit pointé.
  Pour un fichier, elle est tirée du fichier ; en streaming, elle vient des planches de vignettes
  que YouTube fournit avec la vidéo.
- **Espace disque** (dans les réglages) : la place occupée par vos téléchargements, triés par taille,
  avec la mise à la corbeille des vidéos vues jusqu'au bout, et le vidage du cache. Vos films et séries
  y figurent pour information seulement : Lumio ne les supprime jamais.

### Suggestions par Claude (en option)

Lumio peut demander à [Claude](https://www.anthropic.com/claude) trois rangées « Pour vous » : deux qui
prolongent vos goûts, une découverte. Chaque rangée indique pourquoi elle vous est proposée.

Les suggestions sont **désactivées par défaut**. Pour les activer, ouvrez **Réglages → Accueil → Suggestions par Claude**,
collez une clé API Anthropic (à créer sur [console.anthropic.com](https://console.anthropic.com)) et
activez l'interrupteur.

- **Ce qui est envoyé à l'API d'Anthropic** : les titres et chaînes de votre bibliothèque et de votre
  historique de lecture (30 au plus), votre avancement dans chaque vidéo et vos recherches récentes. Rien d'autre, et rien tant que la
  fonction est désactivée.
- **La clé** est stockée dans le Trousseau de macOS. Après une recompilation, macOS peut redemander
  l'autorisation d'y accéder, car la signature locale de l'app change.
- **Le coût** est facturé sur votre clé. Lumio ne rappelle l'API que si la liste de vos vidéos ou de vos recherches a changé,
  au plus une fois par heure, ou quand vous cliquez sur « Actualiser les suggestions ».
- Claude propose des recherches, pas des vidéos : c'est yt-dlp qui remplit ensuite chaque rangée.
- **Recherche en langage naturel** : écrivez ce que vous cherchez (« un documentaire sur l'espace de
  moins de 30 minutes, en français ») puis cliquez sur l'étincelle du champ de recherche, ou sur
  « Demander à Claude » au-dessus des résultats. Claude en tire des mots-clés et des filtres de durée et
  de date, affichés au-dessus des résultats. La langue n'est pas un filtre : elle oriente seulement les
  mots-clés. Seule la phrase tapée est envoyée, et uniquement quand vous le demandez.
- **Demander à la vidéo** : pendant la lecture, l'étincelle des commandes ouvre un champ où poser une
  question (« à quel moment il parle du prix ? »). Claude propose d'abord quelques questions propres à
  la vidéo, puis répond d'après les sous-titres de la langue d'origine et indique les passages où
  aller ; `↑` `↓` choisissent, `Entrée` valide. Les sous-titres de la vidéo sont envoyés à l'ouverture
  du panneau (pour les questions proposées), puis avec chaque question posée. Sans sous-titres, la
  fonction n'est pas proposée.
- **Ranger les abonnements** : « Ranger avec Claude » envoie les noms des chaînes suivies, quelques
  titres récents de chacune et les noms de vos catégories, uniquement quand vous cliquez.
- **Chaînes à découvrir** : pour proposer des chaînes, Lumio envoie le nom de la chaîne ouverte, les
  titres de ses vidéos récentes, les noms de vos abonnements (60 au plus) et quelques titres récents de chacun. Les propositions sont gardées en cache : Claude n'est rappelé
  que sur demande, ou au plus une fois par jour quand vos abonnements ont changé.

### Films et séries déjà sur votre disque

L'onglet **Films et séries** présente les vidéos que vous possédez déjà, rangées comme sur une
plateforme : une page par série, ses saisons, la liste des épisodes avec vignette, durée et
progression, un bouton « Reprendre » et l'épisode suivant dans le lecteur. Chaque série et chaque
film s'ouvre dans une fiche : bandeau, bouton de lecture, synopsis, genres, saisons et épisodes.

- **Analyse** : Lumio parcourt les dossiers Téléchargements et Vidéos, plus ceux que vous ajoutez dans
  les réglages. Il reconnaît les épisodes d'après leur nom (`S01E02`, `1x02`, dossier « Saison 1 »…),
  regroupe les doublons et ignore les vidéos personnelles (photos, captures d'écran).
- **Lecture seule** : vos fichiers ne sont jamais déplacés, renommés ni supprimés.
- **Lecture des MKV** : macOS ne lit pas ce format. Lumio recopie donc l'épisode dans un fichier
  temporaire lisible, sans réencoder la vidéo, ce qui prend une à deux secondes. Au passage, chaque
  image est recalée sur la grille exacte de sa cadence : un MKV horodate à la milliseconde, ce qui
  donnerait sinon une lecture légèrement saccadée. Les deux dernières
  copies sont gardées dans le cache, les autres sont effacées.
- **Sur l'accueil** : une rangée « Reprendre vos films et séries » relance d'un clic l'épisode en cours.
- **Dans le lecteur** : un panneau liste les épisodes de la série et permet d'en changer sans quitter
  la lecture ; à la fin d'un épisode, le suivant démarre après un compte à rebours annulable
  (désactivable dans les réglages).
- **Pistes audio et sous-titres** : le lecteur propose les langues du fichier (version originale,
  version française…) et ses sous-titres texte. Les sous-titres en image (PGS, VobSub) ne sont pas
  pris en charge.
- **Vignettes** : elles sont tirées des fichiers eux-mêmes, ou de l'affiche qu'ils contiennent.
- **Descriptions par Claude** (avec votre clé API) : Claude rédige le synopsis et les
  genres de chaque œuvre. Contrairement aux suggestions, cette option est **active dès qu'une clé est
  enregistrée** : les titres partent à la première analyse, sans clic supplémentaire. Seuls le titre, l'année et le type (film ou série) sont envoyés à l'API
  d'Anthropic, jamais les noms de fichiers ni les chemins. Chaque fiche est mise en cache : un titre
  n'est demandé qu'une fois. Les résumés sont écrits de mémoire par le modèle et peuvent contenir des
  erreurs ; s'il ne reconnaît pas un titre, la fiche reste vide plutôt qu'inventée. L'option se
  désactive dans les réglages.

- **Affiches et résumés d'épisodes (TMDB)**, en option : collez une clé gratuite de
  [themoviedb.org](https://www.themoviedb.org) dans **Réglages → Affiches**. Seuls le titre et l'année
  de chaque œuvre sont envoyés à TMDB. Une affiche n'est retenue que si le titre correspond exactement
  et que l'année concorde ; sinon Lumio garde la vignette tirée du fichier. Si une œuvre n'est pas
  trouvée, ou reconnue à tort, le lien « Choisir l'affiche » de sa fiche ouvre une recherche libre où
  vous désignez vous-même la bonne ; ce choix n'est plus remis en cause. Les résumés d'épisodes ne
  sont appliqués que si la saison de TMDB couvre les numéros d'épisodes présents sur le disque.

Au premier accès, macOS demande d'autoriser Lumio à lire le dossier Téléchargements.

## Installation

Le [manuel](https://dgadacha.github.io/lumio/fr/) détaille l'installation pas à pas, la mise à jour et
les problèmes fréquents. En résumé :

### Prérequis

- macOS 14 ou plus récent ;
- Xcode ou les Command Line Tools, pour compiler ;
- [Homebrew](https://brew.sh), pour les outils dont yt-dlp a besoin.

```bash
brew install ffmpeg deno python
```

`ffmpeg` assemble la vidéo et l'audio, `deno` est le moteur JavaScript dont yt-dlp a besoin
pour YouTube, et `python` sert à installer le moteur.

### Construire

```bash
git clone https://github.com/dgadacha/lumio.git
```

```bash
cd lumio && ./scripts/build-app.sh --install
```

Le script compile, assemble `build/Lumio.app`, la signe localement, puis la copie dans
`/Applications`. Sans `--install`, l'app reste dans `build/`.

### Premier lancement

Au premier lancement, Lumio installe sa propre copie de yt-dlp dans un environnement Python
isolé, sans rien modifier d'autre sur le système. Elle est ensuite **mise à jour automatiquement** :
une fois par jour, quand aucun téléchargement n'est en cours, Lumio vérifie et installe la dernière
version. Les téléchargements lancés pendant une mise à jour patientent quelques secondes.

> YouTube change souvent, et un moteur de quelques mois est refusé. La mise à jour automatique
> se désactive dans **Réglages → Moteur de téléchargement**, où un bouton permet aussi de la
> forcer.

### Sous Linux (Ubuntu et Debian)

Une version pour Linux, en GTK 4 avec le lecteur mpv, vit dans le dossier [`linux/`](linux/). Elle
couvre pour l'instant le cœur de Lumio : accueil en rangées, recherche, fiche avec options de
téléchargement, streaming, bibliothèque et file de téléchargements. Il faut Ubuntu 24.04 ou
Debian 13, ou plus récent.

```bash
sudo apt install git dpkg-dev
```

```bash
git clone https://github.com/dgadacha/lumio.git
```

```bash
cd lumio/linux && ./build-deb.sh --install
```

Le script construit un paquet `.deb` et le confie à `apt`, qui installe ses dépendances (GTK 4,
libadwaita, mpv, ffmpeg, Python). La page [Lumio sous Linux](https://dgadacha.github.io/lumio/fr/wiki/linux/)
du manuel détaille ce qui est installé, ce qui manque encore par rapport au Mac, et ce qui a été
vérifié.

## Où sont les données

| Quoi | Où |
|---|---|
| Vidéos, miniatures et sous-titres `.vtt` | `~/Movies/Lumio/` (modifiable dans les réglages) |
| Index de la bibliothèque, historique et positions de lecture, file d'attente, fiches rédigées par Claude | `~/Library/Application Support/Lumio/` |
| Copies temporaires des MKV, vignettes et sous-titres extraits | `~/Library/Caches/Lumio/` |
| Copie privée de yt-dlp | `~/Library/Application Support/Lumio/engine/` |

Supprimer un titre depuis la bibliothèque déplace son dossier dans la corbeille.

## Sous le capot

Lumio est une app SwiftUI native, sans dépendance Swift externe. Elle lance `yt-dlp` comme
processus et lit ses sorties : JSON pour la recherche et les formats, lignes de progression
pour les téléchargements.

| Fichier | Rôle |
|---|---|
| `Engine.swift` | Appels yt-dlp (recherche, formats, mise à jour du moteur) et lecture des sous-titres WebVTT |
| `Models.swift` | Modèles, et traduction des options en arguments yt-dlp |
| `Claude.swift` | Appels à l'API Claude (suggestions, fiches des films et séries) et stockage de la clé dans le Trousseau |
| `Stores.swift` | Bibliothèque, file de téléchargements, état de l'app |
| `Lang.swift` | Langue de l'interface (français ou anglais, selon le Mac) et fonction `L()`, qui lit `Resources/en.lproj` |
| `Categories.swift` | Catalogue des catégories (thèmes et chaînes), onglet et page d'une catégorie |
| `Browse.swift` | Accueil, rangées, recherche, bibliothèque, téléchargements |
| `Detail.swift` | Fiche d'une vidéo et options de téléchargement |
| `MediaParser.swift` | Classement des fichiers en séries, saisons, épisodes et films, d'après leur nom |
| `Remote.swift` | Télécommande : serveur HTTP local, jeton, liste fermée des commandes |
| `RemotePage.swift` | La page servie au téléphone (styles, icônes et script dans un seul fichier) |
| `RemotePanel.swift` | Panneau « Télécommande » de l'app : QR code, adresse, activation |
| `Sidebar.swift` | Menu latéral pliable : pages de l'app et chaînes suivies |
| `SubscriptionsView.swift` | Onglet « Mes abonnements » : chaînes suivies et fil de leurs vidéos |
| `Collections.swift` | Listes de l'utilisateur : vidéos à regarder plus tard, file d'attente, chaînes suivies et leur fil |
| `Queue.swift` | Panneau de la file d'attente |
| `Artwork.swift` | Affiches, images de fond et résumés d'épisodes via l'API de TMDB, clé dans le Trousseau |
| `LocalMedia.swift` | Analyse des dossiers, préparation à la lecture (ffmpeg), vignettes, positions, cache des fiches |
| `LocalViews.swift` | Onglet Films et séries, fiche d'une série ou d'un film |
| `Player.swift` | Lecteur, pour un fichier local comme pour un flux |
| `PlayerInfo.swift` | Bandeau d'informations et écran de pause du lecteur |
| `Navigation.swift` | Historique des pages, mémoire du défilement, routage des touches, parcours des cartes au clavier, messages avec annulation, squelettes de chargement |
| `Palette.swift` | Palette de commandes |
| `Preview.swift` | Aperçu vidéo au survol d'une carte |
| `Smart.swift` | Recherche en langage naturel et questions à la vidéo, via Claude |
| `Discover.swift` | Chaînes similaires et chaînes à découvrir, proposées par Claude et vérifiées sur YouTube |
| `Sponsors.swift` | Passages à sauter dans une vidéo (sponsors, intros, génériques) |
| `Titles.swift` | Titres d'origine des vidéos, à la place des traductions de YouTube |
| `Settings.swift` | Réglages |
| `Debug.swift` | Pilote de test, inactif sans la variable `LUMIO_DEBUG` ; sait mesurer la cadence d'image réellement affichée. Avec `LUMIO_DEMO_DIR`, il part d'un dossier de données vide, pour les captures d'écran |

Trois précautions gardent la lecture fluide :

- La vidéo n'a qu'une sortie à la fois. Le grand lecteur se débranche quand la petite fenêtre du
  lecteur réduit prend le relais, et inversement.
- La barre du haut de l'app (et le menu latéral) est rendue invisible tant que le lecteur occupe la fenêtre. Laissée
  active dessous, elle empêchait macOS de rafraîchir la vidéo à sa cadence en plein écran, et
  l'image se figeait par à-coups (environ 20 images par seconde au lieu de 25).
- Rien ne s'anime en continu sous le lecteur : les squelettes de chargement se figent, la palette
  et l'aperçu au survol n'existent que le temps de leur usage.

L'icône est dessinée par `scripts/make-icon.swift`.

## Limites connues

- **Le streaming plafonne à 1080p.** Au-delà, YouTube ne sert que du VP9, que macOS ne lit pas :
  pour la 4K, téléchargez. Le lien du flux expire au bout de quelques heures ; il suffit de rouvrir
  la vidéo.
- **Le VP9 ne se lit pas dans l'app.** macOS ne le décode pas dans ce conteneur ; ces
  fichiers s'ouvrent dans votre lecteur par défaut (VLC, IINA). La fiche le signale avant
  le téléchargement. L'AV1 demande une puce qui le décode matériellement.
- **Les sous-titres peuvent être refusés.** YouTube limite leur débit, surtout pour les
  traductions automatiques. Lumio retente deux fois, puis indique les pistes manquantes.
- **L'accueil repose sur des recherches.** YouTube n'expose plus de flux « tendances »
  sans compte.
- **App non notarisée.** Elle est signée localement : compilez-la sur le Mac où vous
  l'utilisez.

## Usage responsable

Lumio est un outil personnel. Ne téléchargez que des contenus dont vous détenez les droits,
qui sont sous licence libre, ou dont l'ayant droit autorise la copie, et respectez les
conditions d'utilisation de YouTube. Lumio n'est affilié ni à YouTube ni à Google.

## Licence

Le code de Lumio est distribué sous [licence MIT](LICENSE). yt-dlp et FFmpeg, que Lumio appelle
sans les inclure, restent soumis à leurs propres licences.

## Crédits

- Affiches, images de fond et résumés d'épisodes : [TMDB](https://www.themoviedb.org).
  This product uses the TMDB API but is not endorsed or certified by TMDB.
- [yt-dlp](https://github.com/yt-dlp/yt-dlp) et [FFmpeg](https://ffmpeg.org) font le gros du travail.
- Passages à sauter : données de [SponsorBlock](https://sponsor.ajay.app), sous licence
  [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/).
- Les captures d'écran montrent des films et vidéos de [Blender Studio](https://studio.blender.org),
  dont *CHARGE*, © Blender Foundation, diffusé sous licence Creative Commons Attribution.
