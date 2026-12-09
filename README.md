# CNEAC — Calendrier des épreuves et clubs canins

Ce dépôt contient les scripts R qui récupèrent, nettoient et géolocalisent les données publiées sur le site **Sportscanins / CNEAC**, puis les exportent au format CSV afin de pouvoir les exploiter notamment dans des cartes uMap.

Le projet couvre trois types d'événements :
- les concours d'agility ;
- les Pass Agility ;
- les CAESC.

Il permet également de constituer une liste géolocalisée des clubs canins.

## 🗺️ Cartes

Les cartes sont déjà créées sur uMap. **Le raccordement aux fichiers CSV n'est pas encore opérationnel** : les liens ci-dessous permettent de consulter les cartes, mais les données automatisées n'y sont pas encore affichées ou actualisées.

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
| `result/Epreuve.csv` | Épreuves d'agility, Pass Agility et CAESC consolidées et géolocalisées. |
| `result/Club_sans_DOM.csv` | Liste des clubs géolocalisés, hors DOM, destinée notamment à la carte des clubs. |
| `data/Club.csv` | Liste complète des clubs, conservée comme référence pour les traitements suivants. |
| `data/cache_fiches_concours.csv` | Cache des informations extraites des fiches concours (adresse et coordonnées notamment), utilisé pour limiter les téléchargements répétés. |

Les fichiers CSV sont encodés en UTF-8 et utilisent la virgule comme séparateur.

## ⚙️ Fonctionnement du traitement

Le programme suit plusieurs étapes :

1. **Récupération des calendriers** : lecture des listes publiées sur Sportscanins pour l'année et la période concernées.
2. **Lecture des fiches concours** : récupération des informations détaillées nécessaires à la localisation des événements.
3. **Géolocalisation** : utilisation prioritaire des coordonnées présentes sur la fiche de l'épreuve ; à défaut, recours aux coordonnées du club, puis au géocodage de l'adresse ou du lieu de l'épreuve.
4. **Mise à jour des clubs** : récupération et géolocalisation de la liste des clubs lors des actualisations prévues par le programme.
5. **Export et contrôles** : génération des CSV et vérification de leur présence et de leur contenu avant publication.

### Précautions sur la localisation des épreuves

Une épreuve ne se déroule pas nécessairement sur le site habituel du club organisateur. Le lieu peut également changer d'une édition à l'autre.

En conséquence :
- les coordonnées propres à la fiche du concours sont prioritaires ;
- les coordonnées du club ne servent que de solution de secours lorsque celles de l'épreuve sont absentes ;
- la latitude et la longitude sont toujours traitées ensemble afin de ne pas créer une position incohérente ;
- en dernier recours, le géocodage porte sur l'adresse ou le lieu de l'épreuve, et non sur le seul nom du club.

La précision de localisation est conservée dans les données afin de distinguer les coordonnées exactes, les positions de secours et les localisations estimées.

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
- **Création des cartes uMap** : préparation d'une carte des épreuves et d'une carte des clubs ; leur liaison aux CSV reste à effectuer.

## 🔗 Ressources

- [Site Sportscanins — calendrier CNEAC](https://sportscanins.fr/calendrier/)
- [Dépôt GitHub du projet](https://github.com/shenri52/R_CNEAC)
- [uMap](https://umap.openstreetmap.fr/)
- [OpenStreetMap](https://www.openstreetmap.org/)
