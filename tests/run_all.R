# Self-contained regression checks. Run from the project root with the app stopped.
# Uses disposable directories and never accesses the live MFT or pilot data.
(function() {
  # Never use a deployment adapter for these disposable synthetic records.
  settings <- c("DIGITAL_TAGGING_READ_ADAPTER","DIGITAL_TAGGING_WRITE_ADAPTER")
  previous <- Sys.getenv(settings,unset=NA_character_)
  on.exit({
    Sys.unsetenv(settings)
    if (any(!is.na(previous))) do.call(Sys.setenv,as.list(previous[!is.na(previous)]))
  },add=TRUE)
  Sys.setenv(DIGITAL_TAGGING_READ_ADAPTER="local", DIGITAL_TAGGING_WRITE_ADAPTER="local")
  passed <- 0L
  failed <- 0L
  skipped <- 0L
  check <- function(name, expr) {
    tryCatch({
      force(expr)
      passed <<- passed + 1L
      message("[PASS] ", name)
    }, error = function(e) {
      failed <<- failed + 1L
      message("[FAIL] ", name, ": ", conditionMessage(e))
    })
  }
  skip <- function(name, why) {
    skipped <<- skipped + 1L
    message("[SKIP] ", name, ": ", why)
  }
  expect_error <- function(expr, pattern) {
    msg <- tryCatch({force(expr); ""}, error = function(e) conditionMessage(e))
    stopifnot(nzchar(msg), grepl(pattern, msg, fixed = TRUE))
  }
  root <- normalizePath(".", winslash = "/", mustWork = TRUE)
  test_dir <- tempfile("dt_tests_")
  dir.create(test_dir)
  on.exit(unlink(test_dir, recursive = TRUE), add = TRUE)
  check("All R files parse", {
    for (f in list.files(root, pattern = "[.]R$", recursive = TRUE, full.names = TRUE)) {
      if (!grepl("[/\\\\](data|exports|[.]git|[.]Rproj[.]user)[/\\\\]", f))
        parse(file = f)
    }
  })
  check("All required packages load", {
    required <- c("shiny", "shinydashboard", "jsonlite", "qrcode", "png",
                  "uuid", "plumber", "httr2", "filelock", "digest")
    missing <- required[!vapply(required, requireNamespace, logical(1), quietly = TRUE)]
    if (length(missing)) stop("Missing/blocked packages: ", paste(missing, collapse = ", "))
  })
  if (failed > 0L) stop("Fix syntax/dependencies before continuing.", call. = FALSE)

  env <- new.env()
  for (f in c("utils.R", "config.R", "storage.R", "data_access.R",
              "completeness.R", "process_model.R", "tagging.R", "qr_service.R",
              "api_client.R", "digital_tag_logic.R", "batch_import.R", "lot_links.R", "batch_tools.R"))
    sys.source(file.path("R", f), envir = env)
  env$local_data_dir <- function() test_dir
  env$dt_project_path <- function(...) file.path(test_dir, ...)
  cfg <- env$read_project_config(file.path(root, "config", "pilots.json"))
  pilot <- env$get_pilot(cfg, "NAT")
  check("Distinct batch names including case and separators", {
    ids <- c("FSK 001", "FSK_001", "FSK/001", "NAT-001", "nat-001")
    paths <- vapply(ids, function(id) env$batch_file("NAT", id), character(1))
    stopifnot(length(unique(tolower(paths))) == length(ids),
              env$batch_file("NAT", "TEST") != env$batch_file("FSK", "TEST"))
  })
  check("Legacy JSON remains accessible and can be updated", {
    legacy <- file.path(test_dir, "NAT__LEGACY.json")
    record <- env$new_batch_record(pilot, "LEGACY")
    jsonlite::write_json(record, legacy, auto_unbox = TRUE, null = "null")
    stopifnot(identical(env$batch_file("NAT", "LEGACY"), legacy))
    expect_error(env$local_save_batch_record(record), "Batch modified by another session")
    loaded <- env$local_load_batch_record(pilot, "LEGACY")
    saved <- env$local_save_batch_record(loaded)
    stopifnot(env$is_text(saved$metadata$revision), file.exists(legacy))
    stopifnot(env$batch_file("NAT", "legacy") != legacy)
  })
  check("CRUD, duplicate warning detection and safe revisions", {
    record <- env$new_batch_record(pilot, "CRUD")
    record <- env$local_save_batch_record(record)
    item <- list(check_name = "pH", result = "3.8", unit = "pH", timestamp = NULL)
    stopifnot(!env$has_duplicate_record(record, "quality_control", item))
    record <- env$local_save_batch_record(env$add_to_category(record, "quality_control", item))
    stopifnot(env$has_duplicate_record(record, "quality_control", item))
    id <- record$quality_control[[1]]$record_id
    stopifnot(!env$has_duplicate_record(record, "quality_control", item, id))
    record <- env$local_save_batch_record(env$update_category_record(record, "quality_control", id, list(result = "3.6")))
    loaded <- env$local_load_batch_record(pilot, "CRUD")
    stopifnot(identical(loaded$quality_control[[1]]$record_id, id),
              identical(loaded$quality_control[[1]]$result, "3.6"),
              length(loaded$quality_control) == 1L)
    record <- env$local_save_batch_record(env$remove_from_category(loaded, "quality_control", id))
    stopifnot(length(record$quality_control) == 0L)
  })
  check("Stale concurrent save rejected", {
    seed <- env$local_save_batch_record(env$new_batch_record(pilot, "CONCURRENT"))
    a <- env$local_load_batch_record(pilot, "CONCURRENT")
    b <- env$local_load_batch_record(pilot, "CONCURRENT")
    a$quality_control <- list(list(check_name = "pH", result = "3.6"))
    saved <- env$local_save_batch_record(a)
    b$sustainability <- list(list(indicator = "Energy", value = 120))
    expect_error(env$local_save_batch_record(b), "Batch modified by another session")
    final <- env$local_load_batch_record(pilot, "CONCURRENT")
    stopifnot(identical(final$metadata$revision, saved$metadata$revision),
              identical(final$quality_control[[1]]$result, "3.6"),
              !length(final$sustainability))
  })
  check("Simulated replacement failure preserves exact bytes", {
    record <- env$local_load_batch_record(pilot, "CONCURRENT")
    path <- env$batch_file("NAT", "CONCURRENT")
    before <- readBin(path, "raw", n = file.info(path)$size)
    record$quality_control[[1]]$result <- "3.9"
    env$file.rename <- function(...) FALSE
    tryCatch(expect_error(env$local_save_batch_record(record), "Original batch file preserved"),
             finally = rm("file.rename", envir = env))
    stopifnot(identical(before, readBin(path, "raw", n = file.info(path)$size)))
  })
  check("Corrupt JSON reported without overwrite", {
    path <- env$batch_file("NAT", "CORRUPT")
    writeLines("{invalid", path)
    expect_error(env$local_load_batch_record(pilot, "CORRUPT"), "Cannot read batch JSON")
    expect_error(env$local_save_batch_record(env$new_batch_record(pilot, "CORRUPT")), "Cannot read batch JSON")
    stopifnot(identical(readLines(path), "{invalid"))
  })
  check("MFT numeric material IDs and verified technical ID mapping", {
    rec <- env$new_batch_record(pilot, "MFT-01")
    response <- list(id = 123, batchNo = "MFT-01", materials = list(
      list(id = 42, name = "Test material", batchNo = 101, amountCurrent = 2, unit = "kg")))
    rec <- env$validate_mft_batch_identity(rec, response)
    stopifnot(identical(rec$metadata$external_batch_id, "123"))
    one <- env$merge_materials_from_mft(rec, response)
    two <- env$merge_materials_from_mft(one$record, response)
    stopifnot(one$count == 1L, two$count == 0L,
              identical(one$record$raw_materials[[1]]$external_id, "42"))
    expect_error(env$validate_mft_batch_identity(rec, list(id = 999, batchNo = "OTHER")), "different batch number")
    expect_error(env$validate_mft_batch_identity(rec, list(id = 999)), "different technical batch ID")
  })
  check("Configurable pilot completeness and UTC", {
    rec <- env$new_batch_record(pilot, "COMPLETE")
    rec$quality_control <- list(list(result = "ok"))
    rules <- list(pilots = list(NAT = c("quality_control", "logistics"), FSK = "quality_control"))
    stopifnot(env$tag_completeness(rec, rules)$percentage == 50L,
              env$combine_batch_time(as.Date("2026-11-10"), "08:00") == "2026-11-10T08:00:00Z",
              env$combine_batch_time(as.Date("2026-11-10"), "") == "")
  })
  check("Batch-details request contract and full JSON export", {
    rec <- env$new_batch_record(pilot, "EXPORT")
    rec <- env$save_batch_finalisation_inputs(rec, "2026-11-10T08:00:00Z",
              "2026-11-10T12:00:00Z", 100, "L")
    stopifnot(identical(names(env$batch_details_payload(rec)), c("start", "end", "outputAmount", "outputUnit")))
    file <- env$export_batch_to_project(rec)
    stopifnot(file.exists(file), identical(jsonlite::fromJSON(file, simplifyVector = FALSE)$metadata$batch_id, "EXPORT"))
  })
  check("Local PNG and QR validation", {
    qr <- env$qr_png_raw("NAT-TEST-002")
    stopifnot(identical(qr[1:8], as.raw(c(137,80,78,71,13,10,26,10))),
              identical(qr, env$qr_png_raw("NAT-TEST-002")))
    expect_error(env$qr_payload(strrep("A", 257)), "256 bytes")
    expect_error(env$qr_payload("NAT\nTEST"), "control characters")
    expect_error(env$qr_payload("https://example.invalid"), "not a URL")
  })
  check("Independent process lock", {
    # Base parallel starts a separate R worker without an additional dependency.
    lock_path <- file.path(test_dir, "process.lock")
    first <- filelock::lock(lock_path, timeout = 1000)
    stopifnot(!is.null(first))
    worker <- NULL
    tryCatch({
      worker <- parallel::makePSOCKcluster(1L)
      rejected <- parallel::clusterCall(worker, function(path, libraries) {
        .libPaths(libraries)
        lock <- filelock::lock(path, timeout = 1000)
        if (!is.null(lock)) filelock::unlock(lock)
        is.null(lock)
      }, lock_path, .libPaths())
      stopifnot(isTRUE(rejected[[1L]]))
    }, finally = {
      if (!is.null(worker)) parallel::stopCluster(worker)
      filelock::unlock(first)
    })
    second <- filelock::lock(lock_path, timeout = 1000)
    stopifnot(!is.null(second))
    filelock::unlock(second)
  })
  check("Synthetic fixture identity and category counts", {
    demo <- jsonlite::fromJSON("examples/NAT-261110-01.json", simplifyVector = FALSE)
    stopifnot(isTRUE(demo$metadata$simulation), identical(demo$metadata$batch_id, "NAT-261110-01"))
    counts <- vapply(env$record_categories(), function(x) length(demo[[x]]), integer(1))
    stopifnot(identical(unname(counts), c(2L, 11L, 2L, 1L, 2L)))
    message("Fixture counts: ", paste(env$record_categories(), counts, sep = "=", collapse = ", "))
  })
  check("Construct both dashboard tabs", {
    env$cfg <- cfg
    env$completeness_cfg <- env$read_completeness_config(file.path(root, "config", "completeness_rules.json"))
    env$now_default <- env$utc_time()
    sys.source("ui.R", envir = env)
    sys.source("server.R", envir = env)
    page <- as.character(env$ui)
    stopifnot(is.function(env$server),
              any(grepl("Data Entry", page, fixed = TRUE)),
              any(grepl("Data Visualization", page, fixed = TRUE)))
  })
  check("Data Entry has no manual link editor and retains batch attachments",{
    html <- paste(as.character(env$ui),collapse=" ")
    stopifnot(!grepl("link_controls|link_preview|undo_link|save_link|dt-extra-tools",html),
              grepl("open_import",html),grepl("rm_batch",html),
              !exists("append_lot_link",env,inherits=FALSE))
  })
  source("tests/d43.R",local=TRUE)
  run_d43_checks(env,check,expect_error,root,test_dir,cfg,pilot)
  if (!requireNamespace("testthat", quietly=TRUE)) skip("Shiny session", "Optional testthat unavailable")
  # Test the actual HTTP service if processx is already available. No requirement
  # to install a new native dependency; manual two-session procedure is provided.
  if (requireNamespace("processx", quietly = TRUE)) {
    check("HTTP API regression (actual independent server)", {
      port <- httpuv::randomPort()
      rscript <- file.path(R.home("bin"), if (.Platform$OS.type == "windows") "Rscript.exe" else "Rscript")
      log <- file.path(test_dir, "api.log")
      process <- processx::process$new(rscript, c("run_api.R"), wd = root,
        env = c("current", DIGITAL_TAGGING_API_PORT = as.character(port),
                DIGITAL_TAGGING_API_HOST = "127.0.0.1", DIGITAL_TAGGING_API_TOKEN = "test-only-token"),
        stdout = log, stderr = "2>&1", cleanup = TRUE)
      tryCatch({
        health_url <- paste0("http://127.0.0.1:", port, "/health")
        ready <- FALSE
        for (i in seq_len(40L)) {
          ready <- tryCatch(httr2::resp_status(httr2::req_perform(httr2::req_timeout(httr2::request(health_url), 1))) == 200L,
                            error = function(e) FALSE)
          if (ready || !process$is_alive()) break
          Sys.sleep(0.5)
        }
        if (!ready) stop("API failed to start. Check run_api.R and its dependencies. Log: ", paste(readLines(log, warn = FALSE), collapse = "\n"))
        test_http <- new.env()
        sys.source("tests/api_http.R", envir = test_http)
        test_http$run_api_tests(paste0("http://127.0.0.1:", port), token = "test-only-token")
      }, finally = process$kill())
    })
  } else skip("Automated HTTP process", "processx not available; run tests/api_http.R against the running API (see README).")

  message("\nSUMMARY: ", passed, " passed; ", failed, " failed; ", skipped, " skipped.")
  if (failed > 0L) stop("Regression checks failed.", call. = FALSE)
})()
