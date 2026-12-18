# ==============================================================
# bi0SpaCE | T4.3 Digital Tagging REST API (Plumber)
# Actual integration contract confirmed for tag generation:
# POST /generate-tag {"batchId":"BATCH-001"} -> image/png
# The PNG is returned and is NOT saved by this service.
# ==============================================================

if (!requireNamespace("plumber", quietly = TRUE) ||
    !requireNamespace("qrcode", quietly = TRUE) ||
    !requireNamespace("png", quietly = TRUE)) {
  stop("Packages plumber, qrcode and png are required; run install_packages.R first.")
}

# The dedicated independent QR service remains unchanged.
# This local compatibility endpoint sources helpers
# relative to its own api.R.

.dt_api_sources <- unlist(lapply(sys.frames(), function(frame) {
  path <- tryCatch(frame$ofile, error = function(e) NULL)
  if (is.character(path) && length(path) == 1L && !is.na(path) &&
      nzchar(path)) path else character()
}), use.names = FALSE)

# Ensure basename() always receives a character vector.
.dt_api_sources <- as.character(.dt_api_sources)

.dt_api_sources <- .dt_api_sources[
  basename(.dt_api_sources) == "api.R"
]

.dt_api_candidates <- c(
  if (length(.dt_api_sources)) dirname(normalizePath(
    .dt_api_sources, winslash = "/", mustWork = FALSE)) else character(),
  getwd()
)

.dt_api_candidates <- unique(.dt_api_candidates)

.dt_api_valid <- .dt_api_candidates[vapply(.dt_api_candidates, function(path) {
  is.character(path) && length(path) == 1L && !is.na(path) &&
    nzchar(path) &&
    all(file.exists(file.path(path, c("R/utils.R", "R/tagging.R"))))
}, logical(1))]

if (!length(.dt_api_valid)) {
  stop("Unable to locate the required R modules for the API.")
}

.dt_api_root <- normalizePath(
  .dt_api_valid[[1L]], winslash = "/", mustWork = TRUE
)

source(file.path(.dt_api_root, "R", "utils.R"), local = TRUE)
source(file.path(.dt_api_root, "R", "tagging.R"), local = TRUE)

# Applies also when using RStudio's Run API button.
options(plumber.maxRequestSize = 65536L)

#* Reject oversized or streamed request bodies before endpoint execution.
#* @filter request_size_limit
function(req, res) {
  limit <- 65536
  size <- suppressWarnings(as.numeric(req$CONTENT_LENGTH))
  oversized <- length(size) == 1L && is.finite(size) && size > limit
  streamed <- any(nzchar(as.character(req$HTTP_TRANSFER_ENCODING)), na.rm = TRUE)
  if (oversized || streamed) {
    res$status <- 413L
    res$serializer <- plumber::serializer_content_type("text/plain; charset=utf-8")
    return(charToRaw("Maximum request body size is 65536 bytes."))
  }
  plumber::forward()
}

#* Optional bearer-token protection for write/generation endpoints.
#* @filter api_authentication
function(req, res) {
  token <- Sys.getenv("DIGITAL_TAGGING_API_TOKEN", unset = "")
  if (nzchar(token) && identical(req$REQUEST_METHOD, "POST") &&
      !identical(req$HTTP_AUTHORIZATION, paste("Bearer", token))) {
    res$status <- 401L
    res$setHeader("WWW-Authenticate", "Bearer")
    res$serializer <- plumber::serializer_content_type("text/plain; charset=utf-8")
    return(charToRaw("Authentication required."))
  }
  plumber::forward()
}

#* @apiTitle bi0SpaCE Digital Tagging API
#* @apiDescription CARTIF T4.3 prototype. QR content is provisional (batchId).
#* @apiVersion 0.1.0

# ==============================================================
# HEALTH CHECK
# ==============================================================

#* Check whether the Digital Tagging service is running
#* @get /health
#* @serializer json
function() {
  list(
    status = "ok",
    service = "bi0space-digital-tagging",
    version = "0.1.0"
  )
}

# ==============================================================
# QR GENERATION
# ==============================================================

#* Generate a QR PNG for a batch (the caller is responsible for storing it)
#* @param body:object* JSON body containing batchId; example {"batchId":"BATCH-001"}
#* @parser json
#* @post /generate-tag
#* @serializer contentType list(type="image/png")
function(body = NULL, req, res) {
  
  # Return errors using a plain-text serializer.
  error_response <- function(status, message) {
    res$status <- status
    res$serializer <- plumber::serializer_content_type(
      "text/plain; charset=utf-8"
    )
    charToRaw(enc2utf8(message))
  }
  
  # Some parser/client combinations pass data as an argument,
  # others via req$body.
  input <- body
  
  if (is.null(input) && !is.null(req$body)) {
    input <- req$body
  }
  
  if (is.character(input) && length(input) == 1L) {
    input <- tryCatch(
      jsonlite::fromJSON(input, simplifyVector = FALSE),
      error = function(e) NULL
    )
  }
  
  # Validate the request before generating the QR.
  if (!is.list(input) || !is_text(input[["batchId"]])) {
    return(error_response(
      400L,
      "A valid batchId is required."
    ))
  }
  
  # Validate identifier length and control characters.
  validation <- tryCatch(
    list(
      valid = TRUE,
      value = qr_payload(input[["batchId"]])
    ),
    error = function(e) {
      list(
        valid = FALSE,
        message = conditionMessage(e)
      )
    }
  )
  
  if (!validation$valid) {
    return(error_response(
      400L,
      validation$message
    ))
  }
  
  batch_id <- validation$value
  
  # The content is ONLY the batch ID until the consortium
  # confirms a resolvable URL.
  tryCatch(
    qr_png_raw(batch_id),
    error = function(e) {
      message("QR generation failed: ", conditionMessage(e))
      
      error_response(
        500L,
        "QR generation failed."
      )
    }
  )
}

# ==============================================================
# RESERVED BATCH FINALISATION ENDPOINT
# ==============================================================

#* RESERVED: batch finalisation still needs the real CreateBatch integration
#* @param id Batch identifier
#* @param body:object* JSON with start, end, outputAmount and outputUnit
#* @parser json
#* @post /batch/<id>/finalize
#* @serializer json
function(id, body = NULL, res) {
  
  # Never acknowledge finalisation without invoking
  # the authorised Process DT API.
  res$status <- 501L
  
  list(
    error = "not_implemented",
    detail = paste(
      "Batch finalisation for", id,
      "is not connected to the Process DT CreateBatch operation."
    )
  )
}
