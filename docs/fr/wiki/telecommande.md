# La télécommande sur le téléphone

[Accueil](../index.md) › Regarder

Votre téléphone pilote Lumio, sans rien y installer : il ouvre une page servie par l'app, sur le
réseau de la maison.

![La télécommande sur un téléphone](../../screenshots/remote.jpg){ .lu-phone }

## La relier

<ol class="lu-steps" markdown>
<li markdown>
Dans Lumio, cliquez **Télécommande** en bas du menu de gauche (ou **Réglages → Lecture →
Télécommande sur le téléphone**).
</li>
<li markdown>
Activez-la. Lumio affiche un **QR code**.
</li>
<li markdown>
Scannez-le avec l'appareil photo du téléphone, connecté au **même réseau Wi-Fi** que le Mac. La page
s'ouvre dans le navigateur ; ajoutez-la à l'écran d'accueil pour la retrouver.
</li>
</ol>

La télécommande est **éteinte par défaut**.

## Ce qu'elle fait

**Onglet Télécommande**

- la vidéo en cours : lecture et pause, avance et recul de 10 secondes, position, volume, vidéo
  suivante, arrêt ;
- une **croix directionnelle** et **OK**, qui parcourent l'app exactement comme les flèches du
  clavier : cartes, fiches, épisodes, Réglages ;
- **Retour**, les touches de page, le mode TV, et des raccourcis vers les pages de l'app.

**Onglet Parcourir**

- une recherche, dont les résultats se lancent sur l'écran de Lumio d'un toucher ;
- vos **abonnements**, vos vidéos **à regarder plus tard** et la **file d'attente** ;
- le bouton **+** de chaque vidéo l'ajoute à la [file d'attente](file-attente.md).

## Sécurité

- Lumio n'écoute que sur le **réseau local** (port 8642, HTTP simple) et ne répond qu'aux adresses
  d'un réseau privé.
- Chaque appel porte un **lien secret** transmis par le QR code.
- La page ne donne accès ni à vos fichiers, ni aux réglages, ni aux téléchargements : seulement à
  une liste fermée de commandes.
- **Nouveau lien**, dans le panneau, révoque les téléphones déjà reliés.

!!! warning "À réserver au réseau de la maison"
    N'activez pas la télécommande sur un Wi-Fi public ou partagé.
