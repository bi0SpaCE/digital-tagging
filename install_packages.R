# Install required packages before running the dashboard or API.
# Never put install.packages() in app.R or api.R.

packages <- c("shiny", "shinydashboard", "jsonlite", "qrcode", "png",
              "uuid", "plumber", "httr2", "filelock", "digest")

missing <- packages[!vapply(packages, requireNamespace,
                            logical(1), quietly = TRUE)]

if (length(missing)) {
  message("Installing: ", paste(missing, collapse = ", "))
  
  repos <- getOption("repos")
  
  if (is.null(repos) || !length(repos) ||
      any(repos == "@CRAN@")) {
    repos <- c(CRAN = "https://cloud.r-project.org")
  }
  
  override <- Sys.getenv("DT_CRAN_REPO", unset = "")
  if (nzchar(override)) repos <- c(CRAN = override)
  install.packages(missing, repos = repos)
}

# Verify that all required packages are available.
missing <- packages[!vapply(packages, requireNamespace,
                            logical(1), quietly = TRUE)]

if (length(missing)) {
  stop("Installation failed. Missing packages: ",
       paste(missing, collapse = ", "),
       call. = FALSE)
}

message("All required packages are installed and available.")
message("Installed direct dependency versions:")
for (package in packages) message(package, ": ", utils::packageVersion(package))
