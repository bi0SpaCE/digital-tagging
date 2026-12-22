# Read-only support for links created in previous dashboard versions.
lot_options <- function(record,include_final=FALSE) {
  result <- character()
  for (m in record$raw_materials) {
    if (is_text(m$material_batch) && is_text(m$record_id))
      result <- c(result,stats::setNames(m$record_id,paste(m$material_name,"/",m$material_batch)))
  }
  for (link in record$lot_links) {
    if (include_final || link$output_type=="intermediate")
      result <- c(result,stats::setNames(link$output_id,paste(link$step_name,"/",link$output_lot)))
  }
  result
}

lot_table <- function(record) {
  opts <- lot_options(record)
  rows <- lapply(record$lot_links,function(x) {
    labels <- names(opts)[match(unlist(x$input_ids),opts)]
    if (anyNA(labels)) stop("An input lot is missing.")
    data.frame(Inputs=paste(labels,collapse=" + "),Step=x$step_name,
               Output=x$output_lot,Type=x$output_type,stringsAsFactors=FALSE)
  })
  do.call(rbind,rows)
}

lot_tag <- function(record,id) {
  if (!is_text(id) || !id %in% lot_options(record,TRUE)) stop("Select a lot in this batch.")
  if (startsWith(id,"batch:")) record$metadata$batch_id else id
}
