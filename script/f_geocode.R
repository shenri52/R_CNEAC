##### Géocodage des concours
geocode_concours <- function(df_concours) {

  # Les noms de clubs ne sont pas toujours uniques : on évite un join qui
  # pourrait multiplier les épreuves et on ne prend qu'une correspondance.
  clubs <- liste_club %>%
    mutate(Lat_club = suppressWarnings(as.numeric(as.character(Lat_club))),
           Lon_Club = suppressWarnings(as.numeric(as.character(Lon_Club))))
  idx_club <- match(df_concours$Club, clubs$Club)

  df <- df_concours %>%
    mutate(Lat = suppressWarnings(as.numeric(as.character(Lat))),
           Lon = suppressWarnings(as.numeric(as.character(Lon))),
           Lat = na_if(Lat, 0),
           Lon = na_if(Lon, 0),
           Lat_club = clubs$Lat_club[idx_club],
           Lon_Club = clubs$Lon_Club[idx_club],
           localisation = clubs$localisation[idx_club],
           Lien_Club = clubs$Lien_Club[idx_club])

  # Une paire de coordonnées de concours doit être complète et cohérente
  # avec la zone géographique couverte par la carte (France métropolitaine).
  # Une paire incohérente est invalidée en bloc : aucune latitude/longitude
  # ne doit être mélangée avec celle du club.
  coord_complete <- !is.na(df$Lat) & !is.na(df$Lon)
  coord_hors_zone <- coord_complete & (
    df$Lat < 41 | df$Lat > 52 | df$Lon < -6 | df$Lon > 10
  )
  if (any(coord_hors_zone)) {
    message(sum(coord_hors_zone),
            " paire(s) de coordonnées de concours incohérente(s) avec la France métropolitaine ; ",
            "géocodage de l'adresse puis de la ville.")
    df$Lat[coord_hors_zone] <- NA_real_
    df$Lon[coord_hors_zone] <- NA_real_
  }

  coord_concours_valide <- coord_complete & !coord_hors_zone
  coord_club_valide <- !is.na(df$Lat_club) & !is.na(df$Lon_Club)
  df$precision <- ifelse(coord_concours_valide, "Exacte", "Non géolocalisée")

  # Géocoder d'abord l'adresse du concours, puis la ville si l'adresse ne
  # retourne aucune position. La localisation du club reste le dernier secours.
  a_geocoder <- which(!coord_concours_valide)
  if (length(a_geocoder) > 0) {
    geocoder_liste <- function(adresses, indices, libelle) {
      resultat <- tryCatch(
        tidygeocoder::geocode(
          data.frame(adresse_a_geocoder = adresses),
          address = adresse_a_geocoder,
          method = "arcgis",
          lat = "latitude",
          long = "longitude",
          quiet = TRUE
        ),
        error = function(e) {
          message("Géocodage ", libelle, " indisponible : ", conditionMessage(e))
          data.frame(latitude = rep(NA_real_, length(indices)),
                     longitude = rep(NA_real_, length(indices)))
        }
      )
      lat <- suppressWarnings(as.numeric(resultat$latitude))
      lon <- suppressWarnings(as.numeric(resultat$longitude))
      ok <- !is.na(lat) & !is.na(lon) &
        lat >= 41 & lat <= 52 & lon >= -6 & lon <= 10
      list(lat = lat, lon = lon, ok = ok)
    }

    adresse <- ifelse(
      !is.na(df$Adresse[a_geocoder]) & nzchar(str_trim(df$Adresse[a_geocoder])),
      df$Adresse[a_geocoder],
      NA_character_
    )
    adresse <- ifelse(is.na(adresse), df$Lieu[a_geocoder], adresse)
    adresse <- paste0(adresse, ", France")
    resultat_adresse <- geocoder_liste(adresse, a_geocoder, "de l'adresse du concours")

    succes_adresse <- resultat_adresse$ok
    df$Lat[a_geocoder[succes_adresse]] <- resultat_adresse$lat[succes_adresse]
    df$Lon[a_geocoder[succes_adresse]] <- resultat_adresse$lon[succes_adresse]
    df$precision[a_geocoder[succes_adresse]] <- "Estimée (géocodage adresse concours)"

    a_ville <- a_geocoder[!succes_adresse]
    if (length(a_ville) > 0) {
      villes <- paste0(df$Lieu[a_ville], ", France")
      resultat_ville <- geocoder_liste(villes, a_ville, "de la ville du concours")
      succes_ville <- resultat_ville$ok
      df$Lat[a_ville[succes_ville]] <- resultat_ville$lat[succes_ville]
      df$Lon[a_ville[succes_ville]] <- resultat_ville$lon[succes_ville]
      df$precision[a_ville[succes_ville]] <- "Approximative (géocodage ville du concours)"

      a_club <- a_ville[!succes_ville]
    } else {
      a_club <- integer(0)
    }

    # Dernier recours seulement : coordonnées du club, sans mélanger les paires.
    a_club <- a_club[coord_club_valide[a_club]]
    if (length(a_club) > 0) {
      df$Lat[a_club] <- df$Lat_club[a_club]
      df$Lon[a_club] <- df$Lon_Club[a_club]
      df$precision[a_club] <- "Localisation du club (dernier secours)"
    }
  }

  # Ne jamais exporter de position incomplète ou hors de la zone attendue.
  position_finale_valide <- !is.na(df$Lat) & !is.na(df$Lon) &
    df$Lat >= 41 & df$Lat <= 52 & df$Lon >= -6 & df$Lon <= 10
  lignes_invalides <- which(!position_finale_valide)
  if (length(lignes_invalides) > 0) {
    message(length(lignes_invalides),
            " épreuve(s) sans position exploitable après géocodage ; elles seront exclues de l'export.")
    df$Lat[lignes_invalides] <- NA_real_
    df$Lon[lignes_invalides] <- NA_real_
    df$precision[lignes_invalides] <- "Non géolocalisée"
  }

  df %>% select(-Lat_club, -Lon_Club, -localisation)
}

##### Géocodage incrémental des clubs
geocode_club <- function(df_concours) {

  anciens <- liste_club
  extraire_id <- function(x) {
    id <- str_match(x, "[?&]club=([^&]+)")[, 2]
    ifelse(is.na(id) | !nzchar(id), x, id)
  }

  df <- df_concours %>%
    mutate(id_club_source = extraire_id(Lien_Club),
           adresse_compare = str_to_upper(str_squish(coalesce(Adresse_club, ""))))

  anciens <- anciens %>%
    mutate(id_club_source = extraire_id(Lien_Club),
           adresse_compare = str_to_upper(str_squish(coalesce(Adresse_club, ""))),
           Lat_club = suppressWarnings(as.numeric(as.character(Lat_club))),
           Lon_Club = suppressWarnings(as.numeric(as.character(Lon_Club))))

  idx <- match(df$id_club_source, anciens$id_club_source)
  meme_adresse <- !is.na(idx) & df$adresse_compare == anciens$adresse_compare[idx]
  df$Lat_club <- NA_real_
  df$Lon_Club <- NA_real_
  df$localisation <- NA_character_
  df$Lat_club[meme_adresse] <- anciens$Lat_club[idx[meme_adresse]]
  df$Lon_Club[meme_adresse] <- anciens$Lon_Club[idx[meme_adresse]]
  df$localisation[meme_adresse] <- anciens$localisation[idx[meme_adresse]]

  a_geocoder <- which(!meme_adresse | is.na(df$Lat_club) | is.na(df$Lon_Club))
  if (length(a_geocoder) > 0) {
    adresses <- paste0(df$Club[a_geocoder], ", ", df$Adresse_club[a_geocoder],
                       ", ", str_sub(df$Dept_Club[a_geocoder], 6), ", France")
    resultat <- tryCatch(
      tidygeocoder::geocode(
        data.frame(adresse2 = adresses),
        address = adresse2,
        method = "arcgis",
        lat = "latitude",
        long = "longitude",
        quiet = TRUE
      ),
      error = function(e) {
        message("Géocodage des nouveaux clubs/adresses modifiées indisponible : ", conditionMessage(e))
        data.frame(latitude = rep(NA_real_, length(a_geocoder)),
                   longitude = rep(NA_real_, length(a_geocoder)))
      }
    )
    nouvelles_lat <- suppressWarnings(as.numeric(resultat$latitude))
    nouvelles_lon <- suppressWarnings(as.numeric(resultat$longitude))
    succes <- !is.na(nouvelles_lat) & !is.na(nouvelles_lon)
    df$Lat_club[a_geocoder[succes]] <- nouvelles_lat[succes]
    df$Lon_Club[a_geocoder[succes]] <- nouvelles_lon[succes]
    df$localisation[a_geocoder[succes]] <- "Estimée (géocodage adresse)"

    # Si l'adresse a changé et que le géocodage échoue, ne pas réutiliser
    # silencieusement les coordonnées de l'ancienne adresse.
    echec <- a_geocoder[!succes]
    df$Lat_club[echec] <- NA_real_
    df$Lon_Club[echec] <- NA_real_
    df$localisation[echec] <- "Non géolocalisée"
  }

  df %>% select(-id_club_source, -adresse_compare)
}
