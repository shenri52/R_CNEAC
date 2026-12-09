# CNEAC — Calendrier des épreuves et clubs canins

Ce dépôt contient les scripts R qui récupèrent, nettoient et géolocalisent les données publiées sur le site **Sportscanins / CNEAC**, puis les exportent au format CSV afin de pouvoir les exploiter notamment dans des cartes uMap.

Le projet couvre trois types d'événements :
- les concours d'agility ;
- les Pass Agility ;
- les CAESC.

Il permet également de constituer une liste géolocalisée des clubs canins.

## 🗺️ Cartes

Les deux cartes uMap sont désormais reliées aux fichiers CSV publiés dans ce dépôt. Elles affichent donc les données générées par le traitement CNEAC et se mettent à jour lorsque GitHub Actions publie une nouvelle version des fichiers.

| Carte | Lien |
|---|---|
| Concours d'agility, Pass Agility et CAESC (hors Corse et DOM) | [Ouvrir la carte des épreuves](https://umap.openstreetmap.fr/fr/map/concours-dagility-pass-agility-caesc-hors-corse-et_1321807#6/46.649000/-1.868000) |
| Clubs canins en France métropolitaine (hors Corse et DOM) | [Ouvrir la carte des clubs](https://umap.openstreetmap.fr/fr/map/clubs-canins-en-france-metropolitaine-hors-corse-e_1326477#6/46.649436/-1.867676) |

Les cartes utilisent [uMap](https://umap.openstreetmap.fr/) et le fond cartographique [OpenStreetMap](https://www.openstreetmap.org/).

## 📂 Structure du projet

- **`script/`** : scripts R de récupération, de géocodage et d'export.
  - `calendrier_prog.R` : programme principal qui orchestre les différentes étapes.
  - `variables.R` : paramètres de période, URLs et chargement des données de référence.
  - `f_download.R` : récupération des calendriers, des fiches concours et des clubs.
  - `f_geocode.R` : géocodage des épreuves et des clubs.
  - `f_export.R` : génération et contrôle des fichiers CSV.
  - `librairie.R` : chargement des bibliothèques R nécessaires.
- **`data/`** : fichiers de référence et données persistantes, notamment la liste des clubs et le cache des fiches concours.
- **`result/`** : fichiers CSV produits par le traitement.
- **`.github/workflows/`** : automatisation de l'actualisation avec GitHub Actions.
- **`DESCRIPTION`** : déclaration des dépendances R du projet.
- **`CNEAC.Rproj`** : projet RStudio.

## 📄 Données produites

| Fichier | Contenu |
|---|---|
| `result/Epreuve.csv` | Épreuves d'agility, Pass Agility et CAESC consolidées et géolocalisées, avec les liens vers les fiches concours (`Lien_CNEAC`) et les fiches clubs (`Lien_Club`) lorsqu'ils sont disponibles. |
| `result/Club_sans_DOM.csv` | Liste des clubs géolocalisés, hors DOM, destinée notamment à la carte des clubs. |
| `data/Club.csv` | Liste complète des clubs, conservée comme référence pour les traitements suivants. |
| `data/cache_fiches_concours.csv` | Cache des informations extraites des fiches concours (adresse et coordonnées notamment), utilisé pour limiter les téléchargements répétés. |

Les fichiers CSV sont encodés en UTF-8 et utilisent la virgule comme séparateur.

## ⚙️ Fonctionnement du traitement

Le programme suit plusieurs étapes :

1. **Récupération des calendriers** : lecture des listes publiées sur Sportscanins pour l'année et la période concernées.
2. **Lecture des fiches concours** : récupération des informations détaillées nécessaires à la localisation des événements.
3. **Géolocalisation** : utilisation prioritaire des coordonnées présentes sur la fiche de l'épreuve ; si elles sont absentes ou incohérentes, géocodage de l'adresse du concours, puis de sa ville ; les coordonnées du club ne sont utilisées qu'en dernier recours.
4. **Mise à jour des clubs** : récupération et géolocalisation de la liste des clubs lors des actualisations prévues par le programme.
5. **Export et contrôles** : génération des CSV et vérification de leur présence et de leur contenu avant publication.

### Précautions sur la localisation des épreuves

Une épreuve ne se déroule pas nécessairement sur le site habituel du club organisateur. Le lieu peut également changer d'une édition à l'autre. La localisation est donc déterminée à partir des informations propres au concours, et non à partir du club par défaut.

L'ordre de priorité appliqué est le suivant :

1. **Coordonnées de la fiche du concours**, si elles sont présentes et cohérentes.
2. **Géocodage de l'adresse du concours**, lorsque les coordonnées de la fiche sont absentes ou incohérentes.
3. **Géocodage de la ville du concours**, si l'adresse ne permet pas de trouver une position.
4. **Coordonnées du club organisateur**, uniquement en dernier recours, si les recherches précédentes échouent et que le club dispose de coordonnées valides.

La latitude et la longitude sont toujours traitées ensemble : aucune coordonnée provenant de deux lieux différents n'est mélangée. Les positions incomplètes ou hors de la zone géographique couverte sont exclues de l'export.

La colonne `precision` de `result/Epreuve.csv` indique l'origine de la localisation (coordonnées exactes, géocodage de l'adresse ou de la ville, ou position du club en dernier recours). Une position estimée ne garantit donc pas que l'épreuve se déroule exactement au point affiché.

## 🚀 Installation et exécution manuelle

1. Installer [R](https://cran.r-project.org/) et, si souhaité, [RStudio](https://posit.co/download/rstudio-desktop/).
2. Ouvrir le fichier `CNEAC.Rproj`.
3. Installer les dépendances déclarées dans `DESCRIPTION` si elles ne sont pas déjà présentes.
4. Exécuter le programme depuis la racine du dépôt :

```r
source("script/calendrier_prog.R")
```

Le traitement lit les fichiers de référence présents dans `data/` et écrit les résultats dans `data/` et `result/`.

## 🤖 Actualisation automatique

Le dépôt utilise **GitHub Actions** pour exécuter le traitement automatiquement :

- une exécution planifiée le 1er de chaque mois ;
- une possibilité de lancement manuel depuis l'onglet **Actions** du dépôt ;
- une exécution après certaines modifications du workflow, des scripts ou de la déclaration des dépendances.

Les dépendances R sont installées à partir de `DESCRIPTION`, avec mise en cache pour accélérer les exécutions suivantes. À la fin du traitement, le workflow vérifie que les fichiers attendus existent et ne sont pas vides, puis publie automatiquement les CSV modifiés dans le dépôt.

## 🕘 Historique des évolutions

- **Fiabilisation de la récupération** : initialisation explicite des résultats, gestion des calendriers sans événement et sécurisation de la récupération des clubs.
- **Sécurisation des exports** : création automatique des dossiers de sortie et vérification des fichiers CSV générés.
- **Automatisation** : mise en place de GitHub Actions pour lancer le traitement, contrôler les exports et publier les données.
- **Première optimisation des temps de traitement** : réduction des pauses entre les requêtes au site source.
- **Cache des fiches concours** : conservation des informations détaillées et réutilisation des fiches récentes afin d'éviter de les télécharger à chaque exécution.
- **Géocodage incrémental des clubs** : réutilisation des coordonnées lorsque l'identifiant du club et son adresse n'ont pas changé ; géocodage limité aux nouveaux clubs ou aux adresses modifiées.
- **Amélioration de la localisation des épreuves** : priorité aux coordonnées propres à chaque concours, avec recours progressif à des solutions de secours sans supposer que l'épreuve se déroule chez le club.
- **Allègement des dépendances R** : remplacement de bibliothèques trop générales par la liste des packages réellement utilisés et mise en cache de leur installation dans GitHub Actions.
- **Publication dans uMap** : raccordement des cartes des épreuves et des clubs aux fichiers CSV générés par le traitement.

## 🔗 Ressources

- [Site Sportscanins — calendrier CNEAC](https://sportscanins.fr/calendrier/)
- [Dépôt GitHub du projet](https://github.com/shenri52/R_CNEAC)
- [uMap](https://umap.openstreetmap.fr/)
- [OpenStreetMap](https://www.openstreetmap.org/)
