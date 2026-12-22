# Local, batch-scoped imports. Never derive storage paths from a supplied name.
category_labels <- c(raw_materials="Raw Materials", production_process="Production Process",
                     quality_control="Quality Control", logistics="Logistics", sustainability="Sustainability")

reporting_context <- function(facility, start, end, allocation) {
  facility <- nonempty_or(facility)
  start <- nonempty_or(start)
  end <- nonempty_or(end)
  allocation <- nonempty_or(allocation)
  if (nzchar(start) || nzchar(end)) {
    require_iso_time(start, "Period start")
    require_iso_time(end, "Period end")
    if (start >= end) stop("Reporting period end must follow the start.")
  }
  broader <- nzchar(start) || nzchar(facility)
  if (nzchar(allocation) && !broader) stop("Specify the facility or source period for the allocation.")
  list(facility=facility, period_start=start, period_end=end, allocation_method=allocation,
       reporting_scope=if (nzchar(allocation)) "allocated_to_batch" else if (broader) "context_only" else "batch")
}

upload_name <- function(name, ext) {
  name <- require_text(name, "Filename")
  if (grepl("[[:cntrl:]]",name) || grepl("/",name,fixed=TRUE) || grepl("\\",name,fixed=TRUE) ||
      nchar(name)>180L || tolower(tools::file_ext(name))!=ext) stop("Invalid .", ext, " filename.")
  name
}
check_size <- function(path) {
  bytes <- file.size(path)
  if (!is.finite(bytes) || bytes<1 || bytes>5*1024^2) stop("Choose a non-empty file up to 5 MiB.")
  bytes
}

local_mode <- function() {
  all(Sys.getenv(c("DIGITAL_TAGGING_READ_ADAPTER","DIGITAL_TAGGING_WRITE_ADAPTER"),
                 unset="local")=="local")
}

document_path <- function(record,doc) {
  if (!local_mode()) stop("Attachments require local storage.")
  key <- batch_storage_key(record$metadata$pilot_id,record$metadata$batch_id)
  if (!is_text(doc$id) || !grepl("^[a-fA-F0-9-]{36}$",doc$id)) stop("Invalid document ID.")
  ext <- tolower(tools::file_ext(require_text(doc$name,"Filename")))
  if (!ext %in% c("pdf","csv")) stop("Unsupported file extension.")
  file.path(local_data_dir(),"documents",key,paste0(doc$id,".",ext))
}

# Store opaque, byte-for-byte copies. Do not parse CSV rows or extract PDF text.
attach_file <- function(record,category,path,name) {
  if (!local_mode()) stop("Attachments require local storage.")
  if (identical(record$metadata$data_entry_status,"finished")) stop("Reopen data entry first.")
  ext <- tolower(tools::file_ext(require_text(name,"Filename")))
  if (!ext %in% c("pdf","csv")) stop("Choose a CSV or PDF file.")
  name <- upload_name(name,ext)
  if (!is_text(category) || !category %in% c("batch",record_categories())) stop("Invalid category.")
  size <- check_size(path)
  if (ext=="pdf" && !identical(readBin(path,"raw",5L),charToRaw("%PDF-"))) stop("Missing PDF signature.")
  hash <- digest::digest(file=path,algo="sha256")
  docs <- record$documents %||% list()
  if (any(vapply(docs,function(x) identical(x$sha256,hash),logical(1))))
    stop("This file is already attached to this batch.")
  doc <- list(id=new_record_id(),category=category,name=name,sha256=hash,
              bytes=size,media_type=if (ext=="pdf") "application/pdf" else "text/csv",created_at=utc_time())
  dest <- document_path(record,doc)
  dir.create(dirname(dest),recursive=TRUE,showWarnings=FALSE,mode="0700")
  if (!file.copy(path,dest,overwrite=FALSE)) stop("Unable to copy the attachment.")
  done <- FALSE
  on.exit(if (!done) unlink(dest),add=TRUE)
  if (!identical(digest::digest(file=dest,algo="sha256"),hash)) stop("File copy is incomplete.")
  docs[[length(docs)+1L]] <- doc
  record$documents <- docs
  saved <- save_batch_record(record)
  done <- TRUE
  saved
}

# Local helper for the data custodian. No attachment is served by Shiny.
get_document <- function(record,id) {
  matches <- Filter(function(d) identical(d$id,id),record$documents %||% list())
  if (length(matches)!=1L) stop("Choose a document from this batch.")
  doc <- matches[[1]]
  doc$name <- upload_name(doc$name,tolower(tools::file_ext(doc$name)))
  path <- document_path(record,doc)
  if (!file.exists(path) || !identical(digest::digest(file=path,algo="sha256"),doc$sha256))
    stop("Document missing or changed.")
  list(name=doc$name,path=path)
}
