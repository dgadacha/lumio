# Films et séries du disque

[Accueil](../index.md) › Regarder

L'onglet **Films et séries** présente les vidéos que vous possédez déjà, rangées comme sur une
plateforme : une fiche par série ou par film, ses saisons, ses épisodes avec vignette, durée et
progression, et un bouton **Reprendre**.

## Ce que Lumio analyse

Par défaut, les dossiers **Téléchargements** et **Vidéos**. Ajoutez les vôtres dans **Réglages →
Films et séries → Dossiers analysés**.

Lumio reconnaît les épisodes d'après leur nom (`S01E02`, `1x02`, dossier « Saison 1 »…), regroupe
les doublons et ignore les vidéos personnelles.

!!! note "Lecture seule"
    Vos fichiers ne sont jamais déplacés, renommés ni supprimés.

## Lecture

- Les **MKV** sont recopiés dans un fichier temporaire lisible, sans réencodage : une à deux
  secondes d'attente.
- Le lecteur propose les **pistes audio** et les **sous-titres texte** du fichier. Les sous-titres
  en image (PGS, VobSub) ne sont pas pris en charge.
- À la fin d'un épisode, le suivant démarre après un compte à rebours annulable. Si la
  [file d'attente](file-attente.md) n'est pas vide, elle passe d'abord.

## Affiches et résumés, en option

- **TMDB** : avec une clé gratuite de [themoviedb.org](https://www.themoviedb.org), collée dans
  **Réglages → Films et séries**, Lumio affiche les affiches, les images de fond et les résumés
  d'épisodes. Seuls le titre et l'année de chaque œuvre sont envoyés.
- **Claude** : avec votre clé API (rubrique **Accueil** des Réglages), Claude rédige le synopsis et
  les genres. Seuls le titre, l'année et le type sont envoyés, jamais les noms de fichiers. L'option
  est active dès qu'une clé est enregistrée : les titres partent à la première analyse. Elle se
  désactive dans **Réglages → Films et séries**.
