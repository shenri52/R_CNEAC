# Exporter les données au format CSV

export_club <- function(df_export) {

  # Garantir la présence du dossier de sortie
  dir.create("data", recursive = TRUE, showWarnings = FALSE)
  dir.create("result", recursive = TRUE, showWarnings = FALSE)

  write.table(df_export,
              "data/Club.csv",
              sep = ",",
              fileEncoding = "UTF-8",
              row.names = FALSE,
              na = "",
              qmethod = "double")

  # Liste des clubs sans les DOM
  df_export <- df_export %>%
               filter(Dept_Club != "97 - DOM") %>%
               mutate(id_club = row_number())

  write.table(df_export,
              "result/Club_sans_DOM.csv",
              sep = ",",
              fileEncoding = "UTF-8",
              row.names = FALSE,
              na = "",
              qmethod = "double")

  # Vérification immédiate des exports
  fichiers <- c("data/Club.csv", "result/Club_sans_DOM.csv")
  manquants <- fichiers[!file.exists(fichiers) | file.info(fichiers)$size <= 0]
  if (length(manquants) > 0) {
    stop("Échec de l'export des clubs : ", paste(manquants, collapse = ", "))
  }

  message("Exports clubs OK : ", paste(fichiers, collapse = " ; "))
}

export_concours <- function() {

  # Garantir la présence du dossier de sortie
  dir.create("result", recursive = TRUE, showWarnings = FALSE)

  # Consolidation des données
  df_export <- bind_rows(geocodage_concours, geocodage_pass) %>%
               bind_rows(geocodage_caesc) %>%
               mutate(id_epreuve = row_number())

  chemin_export <- "result/Epreuve.csv"

  write.table(df_export,
              chemin_export,
              sep = ",",
              fileEncoding = "UTF-8",
              row.names = FALSE,
              na = "",
              qmethod = "double")

  # Vérification immédiate de l'export
  if (!file.exists(chemin_export) || file.info(chemin_export)$size <= 0) {
    stop("Échec de l'export des épreuves : ", chemin_export,
         " (répertoire courant : ", getwd(), ")")
  }

  message("Export épreuves OK : ", normalizePath(chemin_export),
          " — ", nrow(df_export), " lignes")
}