# Diagnose the project layout without launching Shiny.
required <- c("app.R", "global.R", "ui.R", "server.R", "api.R",
              "R/batch_tools.R", "R/batch_import.R", "R/lot_links.R",
              "R/utils.R", "R/storage.R", "config/pilots.json",
              "config/completeness_rules.json", "install_packages.R")
cat("Working directory:", getwd(), "\n")
print(data.frame(file = required, available = file.exists(required)))
if (!all(file.exists(required))) stop("Project files are missing.")
message("Project layout is complete.")
