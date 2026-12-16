# Installer Lumio

[Accueil](../index.md) › Prise en main

Lumio se construit depuis ses sources, sur le Mac où vous l'utilisez. Comptez une dizaine de
minutes la première fois, dont l'essentiel en téléchargements.

## Ce qu'il faut

- Un Mac sous **macOS 14 Sonoma** ou plus récent.
- **Xcode**, ou seulement ses outils en ligne de commande.
- **[Homebrew](https://brew.sh)**, pour trois outils dont le moteur de Lumio a besoin.

!!! note "Pourquoi construire soi-même ?"
    L'app n'est pas notarisée par Apple : elle est signée localement, au moment de la construction.
    Une copie construite sur un autre Mac serait bloquée au lancement.

## Installation

<ol class="lu-steps" markdown>
<li markdown>
**Installez les outils de compilation**, si ce n'est pas déjà fait. Une fenêtre de macOS propose
le téléchargement.

```bash
xcode-select --install
```
</li>
<li markdown>
**Installez les trois outils du moteur.**

```bash
brew install ffmpeg deno python
```

`ffmpeg` assemble la vidéo et l'audio, `deno` est le moteur JavaScript dont yt-dlp a besoin pour
YouTube, et `python` sert à installer yt-dlp.
</li>
<li markdown>
**Récupérez les sources.**

```bash
git clone https://github.com/dgadacha/lumio.git
```
</li>
<li markdown>
**Construisez et installez l'app.**

```bash
cd lumio && ./scripts/build-app.sh --install
```

Le script compile, assemble `build/Lumio.app`, la signe localement, puis la copie dans
`/Applications`. Sans `--install`, l'app reste dans `build/`.
</li>
<li markdown>
**Lancez Lumio** depuis le dossier Applications, Spotlight ou le Launchpad.
</li>
</ol>

## Au premier lancement

Lumio installe sa propre copie de **yt-dlp** dans son dossier de données, sans rien modifier
d'autre sur le système. Cela prend moins d'une minute ; l'accueil se remplit ensuite.

![L'accueil une fois le moteur installé](../../screenshots/home.jpg)

Le moteur est ensuite **mis à jour tout seul**, une fois par jour, quand aucun téléchargement n'est
en cours. YouTube change souvent, et un moteur de quelques mois est refusé : laissez cette option
active. Elle se règle dans **Réglages → Téléchargements → Moteur de téléchargement**, où un bouton
permet aussi de forcer la mise à jour.

macOS peut demander deux autorisations :

- **lire le dossier Téléchargements**, quand vous ouvrez l'onglet Films et séries ;
- **accéder au Trousseau**, si vous enregistrez une clé (Claude ou TMDB). Après une reconstruction de
  l'app, macOS peut la redemander, car la signature locale change.

## Où Lumio range ses données

| Quoi | Où |
|---|---|
| Vidéos téléchargées, miniatures, sous-titres | `~/Movies/Lumio/` (modifiable dans les Réglages) |
| Bibliothèque, historique, file d'attente, abonnements | `~/Library/Application Support/Lumio/` |
| Copie privée de yt-dlp | `~/Library/Application Support/Lumio/engine/` |
| Cache (copies temporaires, vignettes) | `~/Library/Caches/Lumio/` |

Suite : [Premiers pas](premiers-pas.md).
