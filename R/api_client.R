# Optional MFT GET client. No remote write endpoints are inferred.
mft_is_configured <- function() {
  nzchar(Sys.getenv("BIOSPACE_MFT_BASE_URL", unset = ""))
}

mft_id_text <- function(value) {
  if (is_text(value)) return(trimws(value))
  if (is_finite_number(value)) return(format(value, scientific = FALSE, trim = TRUE))
  ""
}

get_mft_batch <- function(batch_id) {
  batch_id <- require_text(batch_id, "batchId")
  base_url <- Sys.getenv("BIOSPACE_MFT_BASE_URL", unset = "")
  if (!nzchar(base_url)) stop("BIOSPACE_MFT_BASE_URL is not configured. MFT import is disabled.")
  target <- paste0(sub("/+$", "", base_url), "/batch/",
                   utils::URLencode(batch_id, reserved = TRUE))
  req <- httr2::request(target)
  token <- Sys.getenv("BIOSPACE_MFT_TOKEN", unset = "")
  if (nzchar(token)) {
    if (!grepl("^https://", base_url, ignore.case = TRUE))
      stop("Use HTTPS for authenticated MFT requests.", call. = FALSE)
    req <- httr2::req_auth_bearer_token(req, token)
  }
  req <- httr2::req_timeout(req, seconds = 8)
  # Retry GET only; never retry a remote batch submission automatically.
  req <- httr2::req_retry(req, max_tries = 2, max_seconds = 12)
  result <- httr2::req_perform(req)
  httr2::resp_body_json(result, simplifyVector = FALSE)
}

validate_mft_batch_identity <- function(record, mft_data) {
  local <- record$metadata$batch_number %||% record$metadata$batch_id
  technical <- mft_id_text(record$metadata$external_batch_id)
  external <- mft_id_text(mft_data$id)
  number <- mft_id_text(mft_data$batchNo %||% mft_data$batchNumber)
  if (nzchar(number) && !identical(number, local))
    stop("MFT returned a different batch number.", call. = FALSE)
  if (nzchar(technical) && nzchar(external) && !identical(technical, external))
    stop("MFT returned a different technical batch ID.", call. = FALSE)
  matched <- (nzchar(number) && identical(number, local)) ||
    (nzchar(external) && external %in% c(local, technical))
  if (!matched) stop("Cannot verify MFT batch identity. Confirm number-to-ID mapping.", call. = FALSE)
  if (nzchar(external)) record$metadata$external_batch_id <- external
  record
}

merge_materials_from_mft <- function(record, mft_data) {
  if (is.null(mft_data$materials) || !is.list(mft_data$materials))
    stop("MFT response does not contain a materials array.")
  seen <- vapply(record$raw_materials %||% list(), function(x) mft_id_text(x$external_id), character(1))
  count <- 0L
  for (material in mft_data$materials) {
    if (!is.list(material)) stop("Invalid material in MFT response.")
    external <- mft_id_text(material$id)
    if (nzchar(external) && external %in% seen) next
    item <- list(
      material_name = material$name %||% "",
      material_type = material$type %||% "",
      material_batch = mft_id_text(material$batchNo),
      amount = material$amountCurrent %||% NA_real_,
      unit = material$unit %||% "",
      notes = paste("MFT amountOriginal:", material$amountOriginal %||% "N/A",
                    "| Arrival:", material$arrival %||% "N/A"),
      external_id = external,
      source = "MFT"
    )
    if (!nzchar(external) && has_duplicate_record(record, "raw_materials", item)) next
    record <- add_to_category(record, "raw_materials", item)
    count <- count + 1L
    if (nzchar(external)) seen <- c(seen, external)
  }
  list(record = record, count = count)
}
