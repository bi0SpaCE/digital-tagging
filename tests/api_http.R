# Run separately when needed:
# Terminal: Rscript run_api.R
# Console: source("tests/api_http.R"); run_api_tests()
run_api_tests <- function(base_url = "http://127.0.0.1:8000", token = "") {
  endpoint <- paste0(sub("/+$", "", base_url), "/generate-tag")
  json <- function(x) as.character(jsonlite::toJSON(x, auto_unbox = TRUE))
  test <- function(name, body, status, type = NULL, auth = token) {
    req <- httr2::request(endpoint)
    if (nzchar(auth)) req <- httr2::req_auth_bearer_token(req, auth)
    response <- req |>
      httr2::req_body_raw(body, type = "application/json") |>
      httr2::req_error(is_error = function(resp) FALSE) |>
      httr2::req_timeout(15) |>
      httr2::req_perform()
    actual <- httr2::resp_status(response)
    content <- httr2::resp_header(response, "content-type")
    png_ok <- TRUE
    if (status == 200L) {
      raw <- httr2::resp_body_raw(response)
      png_ok <- length(raw) >= 8L && identical(raw[1:8], as.raw(c(137,80,78,71,13,10,26,10)))
    }
    type_ok <- is.null(type) || (length(content) == 1L &&
      startsWith(content, type) && !grepl(",", content, fixed = TRUE))
    ok <- actual == status && type_ok && png_ok
    message(if (ok) "[PASS] " else "[FAIL] ", name, " | HTTP ", actual, " | ", content)
    ok
  }
  results <- c(
    test("Valid batch", '{"batchId":"NAT-TEST-002"}', 200L, "image/png"),
    test("Empty", '{"batchId":""}', 400L, "text/plain"),
    test("Missing", '{}', 400L, "text/plain"),
    test("Numeric", '{"batchId":12345}', 400L, "text/plain"),
    test("Null", '{"batchId":null}', 400L, "text/plain"),
    test("Whitespace", '{"batchId":"   "}', 400L, "text/plain"),
    test("Long identifier", json(list(batchId = strrep("A", 257))), 400L, "text/plain"),
    test("Control characters", json(list(batchId = "NAT\nTEST")), 400L, "text/plain"),
    test("Incorrect field", '{"batchIdentifier":"NAT-TEST-002"}', 400L, "text/plain"),
    test("URL not identifier", '{"batchId":"https://example.invalid"}', 400L, "text/plain"),
    test("Oversized body", json(list(batchId = "NAT-TEST-002", extra = strrep("A", 70000))), 413L),
    test("Valid after errors", '{"batchId":"NAT-TEST-002"}', 200L, "image/png")
  )
  if (nzchar(token)) {
    results <- c(results,
      test("Missing bearer token", '{"batchId":"NAT-TEST-002"}', 401L, "text/plain", auth = ""),
      test("Invalid bearer token", '{"batchId":"NAT-TEST-002"}', 401L, "text/plain", auth = "wrong-token"))
  }
  message("API SUMMARY: ", sum(results), "/", length(results), " passed.")
  if (!all(results)) stop("One or more HTTP checks failed.", call. = FALSE)
  invisible(results)
}
