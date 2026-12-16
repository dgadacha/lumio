# Mettre à jour ou désinstaller

[Accueil](../index.md) › Prise en main

## Mettre à jour Lumio

Fermez Lumio, puis, dans le dossier des sources :

```bash
git pull
```

```bash
./scripts/build-app.sh --install
```

Vos données (bibliothèque, historique, abonnements, réglages) sont conservées : elles ne sont pas
dans l'app.

!!! note "Le moteur se met à jour tout seul"
    yt-dlp, lui, n'a pas besoin de cette manipulation : Lumio installe sa dernière version une fois
    par jour. Si les vidéos ne se chargent plus, voyez d'abord
    [Problèmes fréquents](depannage.md).

## Désinstaller

Mettez `/Applications/Lumio.app` à la corbeille. Pour retirer aussi les données :

| À supprimer | Contenu |
|---|---|
| `~/Library/Application Support/Lumio/` | Bibliothèque, historique, abonnements, file d'attente, moteur |
| `~/Library/Caches/Lumio/` | Cache |
| `~/Movies/Lumio/` | Vos vidéos téléchargées. À garder si vous voulez les conserver. |

Les clés éventuellement enregistrées (Claude, TMDB) sont dans le Trousseau de macOS : supprimez-les
depuis les Réglages de Lumio avant de désinstaller, ou depuis l'app Trousseaux d'accès.

Les films et séries de votre disque ne sont jamais touchés par Lumio, ni à l'usage ni à la
désinstallation.
