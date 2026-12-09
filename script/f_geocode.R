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
           localisation = clubs$localisation[idx_club])

  # Une position n'est valide que si latitude ET longitude sont présentes.
  # Ne jamais mélanger une coordonnée du concours avec celle du club.
  coord_concours_valide <- !is.na(df$Lat) & !is.na(df$Lon)
  coord_club_valide <- !is.na(df$Lat_club) & !is.na(df$Lon_Club)
  df$precision <- ifelse(coord_concours_valide, "Exacte",
                         ifelse(coord_club_valide, "Localisation du club (secours)",
                                "Non géolocalisée"))

  a_secourir <- which(!coord_concours_valide & coord_club_valide)
  if (length(a_secourir) > 0) {
    df$Lat[a_secourir] <- df$Lat_club[a_secourir]
    df$Lon[a_secourir] <- df$Lon_Club[a_secourir]
  }

  # Pour les épreuves sans paire de coordonnées, géocoder l'adresse/le lieu
  # de l'épreuve en dernier recours, jamais le nom du club seul.
  a_geocoder <- which(!coord_concours_valide & !coord_club_valide)
  if (length(a_geocoder) > 0) {
    adresse_evenement <- ifelse(
      !is.na(df$Adresse[a_geocoder]) & nzchar(df$Adresse[a_geocoder]),
      df$Adresse[a_geocoder],
      df$Lieu[a_geocoder]
    )
    adresse_evenement <- paste0(adresse_evenement, ", France")
    geocode_resultat <- tryCatch(
      tidygeocoder::geocode(
        data.frame(adresse_evenement = adresse_evenement),
        address = adresse_evenement,
        method = "arcgis",
        lat = "latitude",
        long = "longitude",
        quiet = TRUE
      ),
      error = function(e) {
        message("Géocodage des lieux d'épreuves indisponible : ", conditionMessage(e))
        data.frame(latitude = rep(NA_real_, length(a_geocoder)),
                   longitude = rep(NA_real_, length(a_geocoder)))
      }
    )
    nouvelles_lat <- suppressWarnings(as.numeric(geocode_resultat$latitude))
    nouvelles_lon <- suppressWarnings(as.numeric(geocode_resultat$longitude))
    succes <- !is.na(nouvelles_lat) & !is.na(nouvelles_lon)
    df$Lat[a_geocoder] <- NA_real_
    df$Lon[a_geocoder] <- NA_real_
    df$Lat[a_geocoder[succes]] <- nouvelles_lat[succes]
    df$Lon[a_geocoder[succes]] <- nouvelles_lon[succes]
    df$precision[a_geocoder] <- ifelse(succes, "Estimée (géocodage lieu épreuve)",
                                       "Non géolocalisée")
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
