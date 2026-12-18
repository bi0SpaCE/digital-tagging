# Start Digital Tagging from the project directory, via source() or Rscript.
if (!requireNamespace("shiny", quietly = TRUE)) {
  stop("Package shiny is required. Run source('install_packages.R').",
       call. = FALSE)
}

.dt_valid_project <- function(path) {
  is.character(path) && length(path) == 1L && !is.na(path) &&
    nzchar(path) && all(file.exists(file.path(path, c(
      "app.R", "global.R", "ui.R", "server.R",
      "R/utils.R", "config/pilots.json"
    ))))
}

.dt_sources <- unlist(lapply(sys.frames(), function(frame) {path <- tryCatch(frame$ofile, error = function(e) NULL)
if (is.character(path) && length(path) == 1L && !is.na(path) &&
    nzchar(path)) path else character()}), use.names = FALSE)

.dt_sources <- c(as.character(.dt_sources), sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)))

.dt_sources <- .dt_sources[basename(.dt_sources) == "run_app.R"]
.dt_candidates <- c(
  if (length(.dt_sources)) dirname(normalizePath(
    .dt_sources, winslash = "/", mustWork = FALSE)) else character(),
  Sys.getenv("DIGITAL_TAGGING_PROJECT_DIR", unset = ""),
  getwd()
)
if (requireNamespace("rstudioapi", quietly = TRUE)) {
  .dt_project <- tryCatch(rstudioapi::getActiveProject(),
                          error = function(e) NULL)
  if (is.character(.dt_project) && length(.dt_project) == 1L) {
    .dt_candidates <- c(.dt_candidates, .dt_project)
  }
}
.dt_candidates <- unique(.dt_candidates)
.dt_matches <- .dt_candidates[
  vapply(.dt_candidates, .dt_valid_project, logical(1))
]

if (!length(.dt_matches)) {
  stop(paste0(
    "Unable to locate the complete project.\n",
    "Current directory: ", getwd(), "\n",
    "Ensure config/pilots.json and R/utils.R\n",
    "are alongside app.R, global.R and run_app.R.\n",
    "Open DigitalTagging_API_Demo.Rproj before running."
  ), call. = FALSE)
}
project_dir <- normalizePath(.dt_matches[[1L]], winslash = "/",
                             mustWork = TRUE)
message("Starting Digital Tagging from: ", project_dir)

host <- Sys.getenv("DIGITAL_TAGGING_APP_HOST", unset = "127.0.0.1")
port <- suppressWarnings(as.integer(Sys.getenv(
  "DIGITAL_TAGGING_APP_PORT", unset = "3838"
)))
if (is.na(port) || port < 1L || port > 65535L) {
  stop("DIGITAL_TAGGING_APP_PORT is not a valid port.", call. = FALSE)
}

# Run the complete application directory; app.R resolves its modules.
shiny::runApp(appDir = project_dir, host = host, port = port,
              launch.browser = interactive())
