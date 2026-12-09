# Cache persistant des fiches concours (la liste du calendrier reste la source de vérité).
lire_cache_concours <- function() {
  chemin <- "data/cache_fiches_concours.csv"
  colonnes <- c("Lien_CNEAC", "Adresse", "Lat", "Lon", "Date_maj_fiche")
  if (!file.exists(chemin)) {
    return(as.data.frame(setNames(replicate(length(colonnes), character(0), simplify = FALSE), colonnes)))
  }
  cache <- read.csv(chemin, stringsAsFactors = FALSE, colClasses = "character", na.strings = c("", "NA"))
  manquantes <- setdiff(colonnes, names(cache))
  for (nom in manquantes) cache[[nom]] <- NA_character_
  cache <- cache[, colonnes, drop = FALSE]
  cache <- cache[!is.na(cache$Lien_CNEAC) & nzchar(cache$Lien_CNEAC), , drop = FALSE]
  cache[!duplicated(cache$Lien_CNEAC, fromLast = TRUE), , drop = FALSE]
}

extraire_fiche_concours <- function(url) {
  page <- read_html(url)
  fiche <- page %>% html_node("body") %>% html_text(trim = TRUE)
  adresse_pattern <- "Adresse\\s*:\\s*(.*?)(?=\\s*Coordonnées GPS|\\s*GT Informatique et Licences)"
  coordonnees_pattern <- "Coordonnées GPS\\s*:\\s*(.*?)(?=\\s*GT Informatique et Licences|\\s*partenaires)"
  adresse <- str_match(fiche, adresse_pattern)[, 2] %>% str_trim() %>%
    str_replace_all("\\s{2,}", " ")
  gps <- str_match(fiche, coordonnees_pattern)[, 2] %>% str_trim()
  lat_lon <- str_split(gps, "\\s*,\\s*", simplify = TRUE)
  lat <- if (ncol(lat_lon) >= 1 && nrow(lat_lon) >= 1) lat_lon[1, 1] else NA_character_
  lon <- if (ncol(lat_lon) >= 2 && nrow(lat_lon) >= 1) lat_lon[1, 2] else NA_character_
  if (identical(adresse, character(0)) || length(adresse) == 0) adresse <- NA_character_
  if (is.na(adresse) || !nzchar(adresse)) adresse <- NA_character_
  if (is.na(lat) || !nzchar(lat)) lat <- NA_character_
  if (is.na(lon) || !nzchar(lon)) lon <- NA_character_
  data.frame(Adresse = adresse, Lat = lat, Lon = lon, stringsAsFactors = FALSE)
}

ecrire_cache_concours <- function(cache) {
  dir.create("data", recursive = TRUE, showWarnings = FALSE)
  temporaire <- "data/cache_fiches_concours.csv.tmp"
  write.csv(cache, temporaire, row.names = FALSE, fileEncoding = "UTF-8", na = "")
  if (!file.rename(temporaire, "data/cache_fiches_concours.csv")) {
    stop("Impossible de remplacer le cache des fiches concours.")
  }
}

# Fonction : récupération du calendrier des épreuves

calendrier <- function(activite, discipline) {

    # Accumulateur local : évite de réutiliser un ancien résultat
    df_final <- NULL

    # Parcours des mois
    for (m in mois_debut:mois_fin) {
      
        # Construction de l'url d'accès aux données mensuelles
        url_mois <- paste0(base_url, "calendrier.php?annee=", annee, "&mois=", m, "&Activite=", activite)
        
        # Vérification de l'a définition de l'indication d'une discipline
        if(discipline != "Aucune") {
          url_mois <- paste0(url_mois, "&Discipline_Pass=", discipline)
        }
        
        # Lecture de la page
        page_mois <- read_html(url_mois)
        
        # Récupération de la liste des concours
        liste_concours <- page_mois %>%
                          html_table(fill = TRUE) %>%
                          as.data.frame()
        
        # Vérification de la publication de concours
        if(nrow(liste_concours) >= 1) {
          
          # Préparation du dataframe
          liste_concours <- liste_concours %>%
                            select(X3) %>%
                            mutate(Mois_Concours = first(X3)) %>%
                            slice(-1)

          # Normaliser les séparateurs avant de contrôler les lignes atypiques.
          liste_concours <- liste_concours %>%
                            mutate(X3_nettoyee = str_replace_all(X3, pattern = "\\s{2,}-\\s{2,}", replacement = "|") %>%
                                      str_replace_all(pattern = "\\s{1,}-\\s{2,}", replacement = "|") %>%
                                      str_replace_all(pattern = "\\s{2,}", replacement = "|"))

          nb_pieces <- str_count(liste_concours$X3_nettoyee, fixed("|")) + 1
          lignes_atypiques <- which(nb_pieces != 5)
          if (length(lignes_atypiques) > 0) {
            details_lignes <- vapply(lignes_atypiques, function(i) {
              paste0("ligne ", i + 1, " [", nb_pieces[i], " champs] : ",
                     str_sub(liste_concours$X3[i], 1, 220))
            }, character(1))
            message("[", activite, " | ", liste_concours$Mois_Concours[1],
                    "] Attention : format atypique dans le calendrier : ",
                    paste(details_lignes, collapse = " ; "))
          }

          # Découper en cinq champs sans avertissement générique de tidyr.
          # Les lignes incomplètes sont déjà signalées ci-dessus avec leur catégorie,
          # leur mois et leur contenu ; les champs manquants restent vides.
          champs <- str_split_fixed(liste_concours$X3_nettoyee, pattern = "\\|", n = 5)
          colnames(champs) <- c("Jour_Date", "Type_Evenement", "Territoire", "Lieu", "Club")
          liste_concours <- bind_cols(liste_concours, as.data.frame(champs, stringsAsFactors = FALSE)) %>%
                            mutate(across(c(Jour_Date:Club), str_trim),
                                   Jour_Date = paste0(Jour_Date, " ", str_to_lower(Mois_Concours)) %>%
                                               str_replace_all(pattern = " 0([1-9])", replacement = " \\1"),
                                   Adresse = NA,
                                   Lat = NA,
                                   Lon = NA) %>%
                            select(-X3, -X3_nettoyee)
          
          # Récupération des liens vers les fiches concours
          concours <- page_mois %>%
                      html_node("table") %>%
                      html_nodes("a") %>%
                      html_attr("href") %>%
                      as.data.frame() %>%
                      mutate(Lien_CNEAC = paste0(base_url, .)) %>%
                      select(-.)
          
          # Ajouter les liens à la liste des concours
          liste_concours <- bind_cols(liste_concours, concours)
          
          message("[", activite, if (discipline != "Aucune") paste0(" / ", discipline) else "",
                  "] Lecture du calendrier — ", liste_concours$Mois_Concours[1])
          
          # Pause courte entre les mois pour limiter la charge sur le site source
          Sys.sleep(0.5)
          
          # La liste mensuelle est toujours téléchargée ; seules les fiches nouvelles
          # ou anciennes de plus de 30 jours sont relues.
          cache_fiches <- lire_cache_concours()
          if (length(unique(liste_concours$Lien_CNEAC)) != nrow(liste_concours)) {
            stop("Liens de fiches concours dupliqués pour ", activite, " / mois ", m)
          }

          for (f in seq_len(nrow(liste_concours))) {
            url_fiche <- liste_concours$Lien_CNEAC[f]
            idx_cache <- match(url_fiche, cache_fiches$Lien_CNEAC)
            date_cache <- if (!is.na(idx_cache)) suppressWarnings(as.Date(cache_fiches$Date_maj_fiche[idx_cache])) else as.Date(NA)
            cache_recent <- !is.na(date_cache) && as.integer(Sys.Date() - date_cache) <= 30

            lecture_ok <- TRUE
            if (cache_recent) {
              details <- cache_fiches[idx_cache, c("Adresse", "Lat", "Lon"), drop = FALSE]
            } else {
              details <- tryCatch(
                extraire_fiche_concours(url_fiche),
                error = function(e) {
                  lecture_ok <<- FALSE
                  if (!is.na(idx_cache)) {
                    message("Fiche temporairement inaccessible, cache précédent conservé : ", url_fiche)
                    cache_fiches[idx_cache, c("Adresse", "Lat", "Lon"), drop = FALSE]
                  } else {
                    stop("Impossible de lire une nouvelle fiche concours : ", url_fiche,
                         " — ", conditionMessage(e))
                  }
                }
              )

              # Ne pas remplacer un détail existant par des champs vides lors
              # d'une réponse incomplète du site.
              if (!is.na(idx_cache)) {
                for (champ in c("Adresse", "Lat", "Lon")) {
                  valeur_nouvelle <- details[[champ]][1]
                  if (is.na(valeur_nouvelle) || !nzchar(valeur_nouvelle)) {
                    details[[champ]][1] <- cache_fiches[[champ]][idx_cache]
                  }
                }
              }

              if (lecture_ok) {
                ligne_cache <- data.frame(
                  Lien_CNEAC = url_fiche,
                  Adresse = details$Adresse[1],
                  Lat = details$Lat[1],
                  Lon = details$Lon[1],
                  Date_maj_fiche = as.character(Sys.Date()),
                  stringsAsFactors = FALSE
                )
                if (is.na(idx_cache)) {
                  cache_fiches <- bind_rows(cache_fiches, ligne_cache)
                } else {
                  cache_fiches[idx_cache, names(ligne_cache)] <- ligne_cache[1, ]
                }
                ecrire_cache_concours(cache_fiches)
              }
              Sys.sleep(0.75)
            }

            liste_concours$Adresse[f] <- details$Adresse[1]
            liste_concours$Lat[f] <- details$Lat[1]
            liste_concours$Lon[f] <- details$Lon[1]
            statut_fiche <- if (cache_recent) {
              paste0("cache réutilisé (", as.integer(Sys.Date() - date_cache), " j)")
            } else if (!lecture_ok) {
              "ancien cache conservé après erreur de lecture"
            } else if (is.na(idx_cache)) {
              "nouvelle fiche téléchargée et mise en cache"
            } else {
              "fiche actualisée et cache mis à jour"
            }
            message(sprintf("  [%s / %s] Fiche %d/%d — %s",
                            activite, liste_concours$Mois_Concours[1],
                            f, nrow(liste_concours), statut_fiche))
          }

          # Fusionner les mois
          if(!is.null(df_final)) {
              df_final <- bind_rows(df_final, liste_concours)
          } else {
              df_final <- liste_concours
           }
        }
    }
  
  # Aucun événement trouvé : arrêter proprement plutôt que produire un CSV vide
  if (is.null(df_final) || nrow(df_final) == 0) {
    stop(paste0("Aucun événement trouvé pour l'activité : ", activite,
                ". Le site source a peut-être changé ou le calendrier n'est pas encore publié."))
  }

  # Créer une colonne mois propre
  df_final <- df_final %>%
              mutate(Epreuve = activite,
                     Mois_Concours = case_when(str_detect(Mois_Concours, "Janvier") ~ paste0("01 - ", Mois_Concours),
                                               str_detect(Mois_Concours, "Février") ~ paste0("02 - ", Mois_Concours),
                                               str_detect(Mois_Concours, "Mars") ~ paste0("03 - ", Mois_Concours),
                                               str_detect(Mois_Concours, "Avril") ~ paste0("04 - ", Mois_Concours),
                                               str_detect(Mois_Concours, "Mai") ~ paste0("05 - ", Mois_Concours),
                                               str_detect(Mois_Concours, "Juin") ~ paste0("06 - ", Mois_Concours),
                                               str_detect(Mois_Concours, "Juillet") ~ paste0("07 - ", Mois_Concours),
                                               str_detect(Mois_Concours, "Août") ~ paste0("08 - ", Mois_Concours),
                                               str_detect(Mois_Concours, "Septembre") ~ paste0("09 - ", Mois_Concours),
                                               str_detect(Mois_Concours, "Octobre") ~ paste0("10 - ", Mois_Concours),
                                               str_detect(Mois_Concours, "Novembre") ~ paste0("11 - ", Mois_Concours),
                                               str_detect(Mois_Concours, "Décembre") ~ paste0("12 - ", Mois_Concours)
                                    )
                  )
  
  return(df_final)
}

# Fonction : récupération de la liste des clubs
club <- function(){
  # Accumulateur local pour cette exécution
  df_final <- NULL

  for (c in seq_len(nrow(liste_dept))) {
    
    # Préparation de l'url
    url_fiche <- paste0(url_club, liste_dept[c, "DEP"])
    
    # Lecture de la page
    page_dept <- read_html(url_fiche)
    
    # Récupération de la liste des clubs
    lister_club <- page_dept %>%
                   html_table(fill = TRUE) %>%
                   as.data.frame() %>%
                   mutate(Dept_Club = paste0(liste_dept[c, "DEP"], " - ", liste_dept[c, "LIBELLE"]))
    
    # Vérification de la présence de clubs
    if(nrow(lister_club) >= 1) {
      
      # Récupération des liens vers les fiches des clubs
      lien_club <- page_dept %>%
                   html_nodes("tr") %>%
                   html_attr("onclick") %>%
                   as.data.frame() %>%
                   filter(!(is.na(.))) %>%
                   mutate(Lien_Club3 = str_extract(., "location\\.href='(.+?)'"),
                          Lien_Club2 = str_replace(Lien_Club3, "location\\.href='", ""),
                          Lien_Club = paste0(base_url, str_replace(Lien_Club2, "'", ""))) %>%
                   select(Lien_Club)
      
      # Ajouter les liens à la liste des clubs
      lister_club <- lister_club %>%
                     bind_cols(lien_club)
      
      print(paste0("Téléchargement du département ", liste_dept[c, "DEP"]))
      
      # Fusionner les données départementales
      if(!is.null(df_final)) {
        df_final <- bind_rows(df_final, lister_club)
      } else {
        df_final <- lister_club
      }
      
    }
    
    Sys.sleep(2)
  }
  
  if (is.null(df_final) || nrow(df_final) == 0) {
    stop("Aucun club récupéré depuis le site source ; la liste existante est conservée.")
  }

  # Insérer un séparateur uniquement entre une majuscule et un chiffre (code postal)
  separateur_pattern <- "(?<=[[:upper:]])([[:digit:]])"
  
  # Préparer la base de donnée finale
  df_final <- df_final %>%
              rename(Club = Nom.du.Club) %>%
              mutate(Adresse_club = gsub(separateur_pattern, " \\1", Adresse, perl = TRUE)) %>%
              select(-Ville, -Adresse)
  
  # Supprimer les ""
  df_final$Club <- str_replace_all(df_final$Club, '"',"")
  
  return(df_final)
}
