# ============================================================
# R/tagging.R - QR generation
# Shared by Shiny UI and Plumber API.
#
# The QR currently encodes only batchId (PROVISIONAL).
# Do not silently invent a Batch DT URL.
# ============================================================

qr_payload <- function(batch_id) {
  content <- require_text(batch_id, "batchId")
  content <- enc2utf8(content)
  
  # Reject control characters in the original identifier.
  if (grepl("[[:cntrl:]]", batch_id)) {
    stop("batchId must not contain control characters.",
         call. = FALSE)
  }
  
  # Current contract is a batch identifier, not a clickable URL.
  if (grepl("^(https?://|ftp://|javascript:|data:|mailto:|tel:)", content,
            ignore.case = TRUE)) {
    stop("batchId must be a batch identifier, not a URL.", call. = FALSE)
  }

  # Limit the size of the QR payload.
  if (nchar(content, type = "bytes") > 256L) {
    stop("batchId must not exceed 256 bytes.",
         call. = FALSE)
  }
  
  content
}

save_qr_png <- function(batch_id, output_file,
                        scale_factor = 12L) {
  
  if (!requireNamespace("qrcode", quietly = TRUE) ||
      !requireNamespace("png", quietly = TRUE)) {
    stop("Packages 'qrcode' and 'png' are required.")
  }
  
  content <- qr_payload(batch_id)
  
  # Validate the image scale before generating the matrix.
  if (!is.numeric(scale_factor) ||
      length(scale_factor) != 1L ||
      !is.finite(scale_factor) ||
      scale_factor != floor(scale_factor) ||
      scale_factor < 1L ||
      scale_factor > 20L) {
    stop("scale_factor must be an integer between 1 and 20.",
         call. = FALSE)
  }
  
  k <- as.integer(scale_factor)
  
  # Generate and validate the QR module matrix.
  qr_matrix <- as.matrix(qrcode::qr_code(content))
  
  if (nrow(qr_matrix) < 21L ||
      nrow(qr_matrix) > 177L ||
      nrow(qr_matrix) != ncol(qr_matrix)) {
    stop("QR module matrix dimensions are invalid.")
  }
  
  bits <- matrix(
    as.numeric(qr_matrix),
    nrow = nrow(qr_matrix),
    ncol = ncol(qr_matrix)
  )
  
  if (!all(bits %in% c(0, 1))) {
    stop("QR module matrix is invalid.")
  }
  
  # In PNG grayscale: 0 = black, 1 = white.
  modules <- 1 - bits
  
  enlarged <- modules[
    rep(seq_len(nrow(modules)), each = k),
    rep(seq_len(ncol(modules)), each = k),
    drop = FALSE
  ]
  
  # White quiet zone (4 modules wide).
  margin <- 4L * k
  
  image <- matrix(
    1,
    nrow = nrow(enlarged) + 2L * margin,
    ncol = ncol(enlarged) + 2L * margin
  )
  
  image[
    (margin + 1L):(margin + nrow(enlarged)),
    (margin + 1L):(margin + ncol(enlarged))
  ] <- enlarged
  
  png::writePNG(image, target = output_file)
  
  invisible(output_file)
}

# Return raw PNG bytes without permanent image storage.
qr_png_raw <- function(batch_id) {
  
  path <- tempfile(fileext = ".png")
  
  on.exit(
    if (file.exists(path)) unlink(path),
    add = TRUE
  )
  
  save_qr_png(batch_id, path)
  
  size <- file.info(path)$size
  
  if (is.na(size) || size < 8L) {
    stop("QR PNG generation failed.")
  }
  
  bytes <- readBin(path, what = "raw", n = size)
  
  # Verify the PNG file signature.
  png_signature <- as.raw(
    c(137, 80, 78, 71, 13, 10, 26, 10)
  )
  
  if (length(bytes) != size ||
      !identical(bytes[1:8], png_signature)) {
    stop("Generated image is not a valid PNG response.")
  }
  
  bytes
}
