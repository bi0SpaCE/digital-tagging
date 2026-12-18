# Compatibility entry point: load the synthetic example with the app stopped.
# Run from the project directory; does not overwrite existing records.
local({
  env <- new.env()
  sys.source("R/utils.R", env)
  sys.source("R/storage.R", env)
  env$dt_project_path <- function(...) file.path(getwd(), ...)
  if (Sys.getenv("DIGITAL_TAGGING_READ_ADAPTER", "local") != "local" ||
      Sys.getenv("DIGITAL_TAGGING_WRITE_ADAPTER", "local") != "local")
    stop("Switch to local read/write adapters before loading the synthetic example.")
  record <- jsonlite::fromJSON("examples/NAT-261110-01.json", simplifyVector = FALSE)
  existing <- env$local_load_batch_record(list(id = "NAT"), "NAT-261110-01")
  if (!is.null(existing)) {
    message("NAT-261110-01 already exists; no changes made. Use Search to review it.")
  } else {
    env$local_save_batch_record(record)
    message("Synthetic example loaded. Search for NAT-261110-01 in Data Visualization.")
  }
  message("Synthetic fixture only; no actual sensor or production records.")
})
