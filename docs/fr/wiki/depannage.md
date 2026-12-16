# Problèmes fréquents

[Accueil](../index.md) › Aide

## Les vidéos ne se chargent plus, ou la recherche échoue

YouTube a sans doute changé, et le moteur doit être mis à jour. Ouvrez **Réglages → Téléchargements
→ Moteur de téléchargement** et cliquez **Mettre à jour**. Vérifiez aussi que `ffmpeg` et `deno`
sont toujours installés :

```bash
brew install ffmpeg deno python
```

## L'accueil reste vide au premier lancement

Lumio installe d'abord son moteur : patientez une minute. Si un bandeau d'avertissement sur le
moteur reste affiché en haut de l'accueil, vérifiez que `python` est installé avec Homebrew, puis relancez
l'app.

## « Lumio est endommagé » ou l'app refuse de s'ouvrir

L'app est signée localement : elle doit être construite sur le Mac où elle tourne. Reconstruisez-la
avec `./scripts/build-app.sh --install` plutôt que de copier une app venue d'ailleurs.

## Le streaming ne dépasse pas 1080p

Au-delà, YouTube ne sert que du VP9, que macOS ne lit pas en streaming. Pour la 4K, téléchargez la
vidéo.

## Une vidéo téléchargée s'ouvre dans un autre lecteur

Elle est en VP9 : macOS ne le décode pas dans ce conteneur, et Lumio la confie à votre lecteur par
défaut. La fiche le signale avant le téléchargement ; choisissez H.264 ou AV1 pour la lire dans
l'app. L'AV1 demande une puce qui le décode matériellement.

## Des sous-titres manquent

YouTube limite leur débit, surtout pour les traductions automatiques. Lumio retente deux fois, puis
indique les pistes manquantes. Réessayez plus tard.

## Le téléphone n'ouvre pas la télécommande

- Le téléphone et le Mac doivent être sur le **même réseau Wi-Fi**.
- Certains réseaux (invités, hôtels) isolent les appareils entre eux : la télécommande n'y
  fonctionne pas.
- Si le pare-feu de macOS demande d'autoriser Lumio à recevoir des connexions, acceptez.
- Après **Nouveau lien**, scannez de nouveau le QR code.

## Lumio s'affiche en anglais, ou en français

L'interface suit la langue du Mac : en français si le Mac est en français, en anglais sinon. Pour
choisir vous-même, ouvrez **Réglages Système → Général → Langue et région → Applications**, ajoutez
Lumio et choisissez sa langue.

## macOS redemande l'accès au Trousseau

C'est normal après une reconstruction : la signature locale de l'app a changé. Acceptez, ou
choisissez « Toujours autoriser ».
