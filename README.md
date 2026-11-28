# push2git_android

Application Termux pour télécharger des dépôts GitHub et publier des dossiers ou des archives ZIP.

## Installation

Le ZIP contient `push2git_android/` avec :
- `push2git.sh` : menu principal
- `push2git_setup.sh` : installation des dépendances et initialisation du stockage
- `push2git_termuxshortcut.sh` : raccourci Termux:Widget

Installer via zip2app. Les dossiers de données sont (re)créés automatiquement au démarrage et à chaque retour au menu. Lancer le menu 9 pour les dépendances et les autorisations de stockage, puis configurer le compte dans le menu 1.

## Données persistantes

`~/storage/shared/push2git_data/` contient :
- `push2git.json` : `github_username`, `github_email`, `github_token` (en clair)
- `REPOS_UPLOAD/GLOBAL/` : dossiers de dépôts à remplacer intégralement
- `REPOS_UPLOAD/APPS/` : dossiers d'applications, destinés à leur sous-dossier homonyme
- `ZIPS_UPLOAD/GLOBAL/` : ZIP de dépôts génériques ; nom du ZIP sans `.zip` = nom du dépôt
- `ZIPS_UPLOAD/APPS/` : ZIP d'applications ; dossier `*_android` principal le moins profond (unique) = nom du dépôt
- `REPOS_DOWNLOAD/` : dépôts téléchargés
- `TEMP/` : extraction temporaire ; Git utilise `~/.push2git-work/`

Les ZIP sont publiés avec la structure complète de leur dépôt (README compris). En mode ZIP GLOBAL, toute l’arborescence est conservée, y compris les dossiers portant le nom du ZIP ou les suffixes `-main` et `-master`. En mode ZIP APPS, les enveloppes successives contenant uniquement le dossier suivant sont retirées, indépendamment de leur nom. Le dossier parent de l’application principale devient la racine publiée (README compris). Une enveloppe contenant d’autres éléments est refusée et le ZIP conservé. REPOS APPS détecte également le dossier principal, mais conserve son comportement de remplacement du seul sous-dossier distant.

## Commandes

1. Configuration independante du pseudo GitHub, de l'e-mail des commits et du token, avec aide et liens GitHub directs. Chaque champ peut etre modifie sans ressaisir les autres. Le menu 5 de cette configuration affiche les liens : https://github.com , https://github.com/settings/emails , https://github.com/settings/tokens .
2. Télécharger un dépôt public d'un propriétaire quelconque dans `REPOS_DOWNLOAD`, sans changer le JSON. Choisir explicitement `1) Mon compte` ou `2) Autre propriétaire`, puis le nom du dépôt et la destination. Le téléchargement est préparé dans le stockage privé Termux et la copie enregistrée dans `REPOS_DOWNLOAD` ne contient pas de dossier `.git`. Un dépôt privé accessible avec le token configuré peut aussi être téléchargé.
3. Publier manuellement le contenu d'un dossier du stockage Android avec remplacement intégral à la racine GitHub. Le propriétaire du dépôt peut être ton compte (`1`) ou un autre compte (`2`) si ton token a l'autorisation d'y publier. Le JSON ne change pas. Le dossier local n'est jamais effacé.
5. Publier en lot les dossiers `REPOS_UPLOAD` : GLOBAL, APPS, ALL.
6. Publier en lot les archives `ZIPS_UPLOAD` : GLOBAL, APPS, ALL.
7. Publier tous les dossiers et ZIP en attente.
9. Setup / Update.

Les dépôts manquants peuvent être créés publics ou privés sur confirmation. Les dossiers et ZIP d'upload ne sont supprimés qu'après une publication réussie. En cas d'échec, l'élément reste disponible.

**Attention :** les modes GLOBAL et ZIP remplacent le contenu du dépôt distant par celui de la source, sur la branche par défaut (ou `main` pour un dépôt vide), sans force push. Les anciens fichiers absents de la source sont supprimés, mais l’historique est conservé. APPS conserve les fichiers à la racine (notamment README) et remplace uniquement le sous-dossier d'application, sur la branche par défaut du dépôt existant (ou `main` si le dépôt est vide).

La configuration GitHub nécessite un token disposant des droits d'accès aux dépôts et, pour créer des dépôts, des autorisations correspondantes. Ne partagez pas `push2git.json` : il contient le token en clair.

## Navigation

Dans chaque menu, `0` ou Entrée revient au menu précédent (et quitte dans le menu principal). Dans les champs obligatoires, `0` ou Entrée annule. Le choix du propriétaire du dépôt est explicite et ne modifie jamais le JSON. Tout upload ou téléchargement est soumis à une confirmation explicite (`1`) et Entrée ne lance aucune opération. Si le JSON est illisible ou invalide, il n'est pas écrasé automatiquement.

## Rappels

Les dépôts GitHub absents peuvent être créés automatiquement uniquement sous **ton propre compte**, après confirmation du caractère public ou privé. Un dépôt tiers manquant ou inaccessible n'est pas créé. Les publications GLOBAL et ZIP remplacent les fichiers mais conservent l’historique. Toujours tester d'abord sur un dépôt de test.

Le setup et chaque opération Git assurent la présence de `safe.directory=*` dans la configuration globale, conformément au fonctionnement historique. Cette option désactive le contrôle de propriété Git.
