# Premiers pas

[Accueil](../index.md) › Prise en main

## L'accueil

L'accueil met une vidéo **à la une**, puis des rangées par thème. Les pages de l'app sont dans le
menu de gauche ; le bouton en tête du menu le replie en une colonne d'icônes.

![L'accueil](../../screenshots/home.jpg)

Les rangées se modifient dans **Réglages → Accueil → Rangées de l'accueil** : une rangée par ligne,
sous la forme `Titre | recherche`, la recherche pouvant être le lien d'une chaîne ou d'une playlist.

## Chercher

Le champ en haut à droite accepte des mots-clés, ou le lien d'une vidéo, d'une playlist ou d'une
chaîne. ++cmd+f++ ou ++slash++ y place le curseur ; ++cmd+k++ ouvre la palette de commandes, qui
mène à une page, une chaîne suivie ou une vidéo déjà connue.

## Regarder ou télécharger

Un clic sur une carte ouvre sa **fiche**.

![La fiche d'une vidéo](../../screenshots/detail.jpg)

- **Regarder** lance la lecture tout de suite, en streaming, jusqu'en 1080p. Lumio retient où vous
  vous êtes arrêté.
- Sous **Télécharger**, choisissez le type (vidéo ou audio seul), la résolution, le codec, la piste
  audio et les sous-titres, puis lancez le téléchargement. La vidéo rejoint **Ma bibliothèque** et se
  lit sans connexion.
- En haut à droite de la fiche, le **signet** met la vidéo de côté (« À regarder plus tard ») et le
  bouton voisin l'ajoute à la [file d'attente](file-attente.md).

## S'abonner à une chaîne

Le bouton **S'abonner** de la fiche, ou un clic droit sur une carte, suit une chaîne. L'onglet
**Mes abonnements** réunit vos chaînes et leurs dernières vidéos, rangées par date. Aucun compte
YouTube n'est nécessaire : la liste reste sur votre Mac.

![Mes abonnements](../../screenshots/subscriptions.jpg)

Pour vous y retrouver, rangez vos chaînes par **catégorie** : le bouton **+** en crée une, et un clic
droit sur une chaîne (**Ranger dans**) l'y place. Les catégories filtrent l'onglet et regroupent les
chaînes dans le menu de gauche. Avec les suggestions par Claude activées, **Ranger avec Claude** classe
d'un coup les chaînes sans catégorie (ou toutes, s'il n'y en a encore aucune) ; le message qui
s'affiche permet d'annuler. Les noms des chaînes suivies, quelques titres récents de chacune et les
noms de vos catégories sont alors envoyés, uniquement quand vous cliquez.

Avec les suggestions par Claude activées (**Réglages → Accueil**), Lumio propose aussi des chaînes :
le bouton **Chaînes similaires** sur la page d'une chaîne, et la rangée **Chaînes à découvrir** en haut
de vos abonnements. Seuls les noms de la chaîne ouverte et de vos abonnements, avec les titres de leurs vidéos récentes, sont envoyés.

Deux autres usages de Claude, toujours à la demande :

- **Recherche en langage naturel** : tapez une phrase (« un documentaire sur l'espace de moins de
  30 minutes ») et cliquez sur l'étincelle du champ de recherche, ou sur **Demander à Claude** au-dessus
  des résultats. Claude en tire les mots-clés et les filtres de durée et de date. Seule la phrase tapée
  est envoyée, et uniquement quand vous le demandez.
- **Demander à la vidéo** : pendant la lecture, l'étincelle des commandes permet de poser une question.
  À l'ouverture du panneau, Claude propose quelques questions propres à la vidéo, et un exemple dans
  le champ ; il répond d'après les sous-titres de la langue d'origine et indique les passages où
  aller. Les sous-titres de la vidéo sont envoyés à l'ouverture du panneau, puis avec chaque question.
  Sans sous-titres, la fonction n'est pas proposée.

Enfin, sur l'accueil, Claude peut proposer trois rangées **« Pour vous »** d'après ce que vous
regardez, chacune avec sa raison. Elles sont désactivées par défaut : collez votre clé API Anthropic
dans **Réglages → Accueil → Suggestions par Claude** et activez l'interrupteur. Sont alors envoyés les
titres et chaînes de votre bibliothèque et de votre historique de lecture (30 au plus), votre
avancement dans chaque vidéo et vos recherches récentes ; rien tant que la fonction est désactivée.
L'usage est facturé sur votre clé.

## Dans le lecteur

Bougez le pointeur pour afficher les commandes. Après un instant de pause, la vidéo se présente :
titre, chaîne, temps restant, et la vidéo à suivre.

![L'écran de pause du lecteur](../../screenshots/player.jpg)

- **Langue d'origine** : une vidéo YouTube démarre toujours dans la langue où elle a été tournée,
  jamais sur un doublage automatique. Les doublages restent disponibles dans le menu des pistes.
- **Sponsors passés d'office** : les passages sponsorisés, l'autopromotion, les rappels d'abonnement,
  les intros et les génériques de fin signalés par la communauté sont sautés pendant la lecture, en
  streaming comme hors ligne. Un bouton **Revenir** (ou ++enter++) ramène au passage si vous vouliez
  le voir ; pendant qu'il joue, le même bouton propose de le passer (**Passer le sponsor**,
  **Passer l'intro**…). Lumio ne transmet que le début d'une empreinte de l'identifiant de la vidéo :
  le service ne peut pas savoir laquelle vous regardez. Cela se règle dans **Réglages → Lecture**
  (**Sauter les sponsors**, **Sauter aussi les intros et génériques de fin**).

Les touches du lecteur sont listées dans les [raccourcis clavier](raccourcis.md).

Suite : [La file d'attente](file-attente.md).
