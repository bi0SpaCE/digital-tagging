# Called from tests/run_all.R with its private repository and configuration.
# Test files and all documents are removed by the parent suite.
run_d43_checks <- function(env,check,expect_error,root,test_dir,cfg,pilot) {
  rec <- env$new_batch_record(pilot,"DT-CHECK")
  rec <- env$save_batch_finalisation_inputs(rec,"2026-12-01T08:00:00Z","2026-12-01T09:00:00Z",10,"L")
  rec$metadata$data_entry_status <- "open"
  # Manual fixture, intentionally independent of the attachment mechanism.
  for (n in 1:2) {
    rec <- env$add_to_category(rec,"raw_materials",list(material_name=paste("Input",n),
      material_batch=paste0("00",n),amount=n,unit="kg",source="manual"))
    rec <- env$add_to_category(rec,"production_process",list(step_id="mixing",step_name="Mixing",
      parameter_name="Temperature",value=20.5+n,unit="degC",source="manual",
      timestamp=paste0("2026-12-01T08:",n,"0:00Z")))
  }
  rec <- env$add_to_category(rec,"quality_control",list(check_name="pH",result="3.6",source="manual"))
  rec <- env$add_to_category(rec,"logistics",list(event="Dispatch",amount=10,unit="L",source="manual"))
  rec <- env$add_to_category(rec,"sustainability",list(indicator="Electricity",value=2.1,unit="kWh",source="manual"))
  rec <- env$save_batch_record(rec)
  sample_csv <- file.path(root,"examples","import","medidas.csv")
  check("Byte-preserving CSV attachment, unchanged records, JSON reference and stable QR",{
    before <- env$read_batch_record(pilot,"DT-CHECK")
    rec <- env$attach_file(rec,"batch",sample_csv,"medidas.csv")
    stored <- env$read_batch_record(pilot,"DT-CHECK")
    fields <- env$record_categories()
    doc <- stored$documents[[1]]
    copy <- env$get_document(stored,doc$id)
    export <- jsonlite::fromJSON(env$export_batch_to_project(rec),simplifyVector=FALSE)
    stopifnot(identical(before[fields],stored[fields]),identical(export[fields],before[fields]),
      identical(stored$documents,export$documents),doc$name=="medidas.csv",doc$category=="batch",
      identical(readBin(sample_csv,"raw",10000L),readBin(copy$path,"raw",10000L)),
      identical(env$qr_png_raw(before$metadata$batch_id),env$qr_png_raw(stored$metadata$batch_id)))
    expect_error(env$attach_file(rec,"quality_control",sample_csv,"renamed.csv"),"already attached")
  })
  check("Arbitrary CSV layout and same name with different contents",{
    temp <- env$save_batch_record(env$new_batch_record(pilot,"ALT-CSV"))
    f <- file.path(test_dir,"unnamed.csv")
    bytes <- as.raw(c(235,13,10,49,9,50,10))
    writeBin(bytes,f)
    temp <- env$attach_file(temp,"batch",f,"readings.CSV")
    temp <- env$attach_file(temp,"batch",sample_csv,"readings.CSV")
    d <- temp$documents
    stopifnot(length(d)==2L,d[[1]]$id!=d[[2]]$id,identical(readBin(env$document_path(temp,d[[1]]),"raw",1000L),bytes),
              sum(lengths(temp[env$record_categories()]))==0L)
  })
  check("File size, type, filename and closed entry guards",{
    f <- file.path(test_dir,"empty.csv")
    file.create(f)
    expect_error(env$attach_file(rec,"batch",f,"empty.csv"),"non-empty")
    writeBin(raw(5*1024^2+1L),f)
    expect_error(env$attach_file(rec,"batch",f,"large.csv"),"5 MiB")
    expect_error(env$attach_file(rec,"batch",sample_csv,"doc.xlsx"),"CSV or PDF")
    expect_error(env$attach_file(rec,"batch",sample_csv,"../bad.csv"),"filename")
    closed <- rec
    closed$metadata$data_entry_status <- "finished"
    expect_error(env$attach_file(closed,"batch",sample_csv,"test.csv"),"Reopen")
  })
  check("Failed save removes the new file without changing older attachments",{
    old <- rec
    rec <- env$save_batch_record(rec)
    f <- file.path(test_dir,"failed.csv")
    writeLines("failed save",f)
    directory <- dirname(env$document_path(rec,rec$documents[[1]]))
    initial <- list.files(directory)
    expect_error(env$attach_file(old,"batch",f,"failed.csv"),"another session")
    stopifnot(identical(initial,list.files(directory)))
  })
  check("PDF association, retrieval, isolation, duplicate and signature validation",{
    file <- file.path(test_dir,"test.pdf")
    grDevices::pdf(file); graphics::plot.new(); graphics::text(.5,.5,"Synthetic test"); grDevices::dev.off()
    before <- rec
    rec <- env$attach_file(rec,"quality_control",file,"analysis.pdf")
    saved <- env$read_batch_record(pilot,"DT-CHECK")
    doc <- saved$documents[[2]]
    copy <- env$get_document(saved,doc$id)
    stopifnot(identical(doc$category,"quality_control"),identical(copy$name,"analysis.pdf"),
              identical(unname(tools::md5sum(file)),unname(tools::md5sum(copy$path))))
    expect_error(env$attach_file(saved,"quality_control",file,"other.pdf"),"already attached")
    expect_error(env$attach_file(saved,"logistics",file,"../bad.pdf"),"filename")
    expect_error(env$attach_file(saved,"logistics",sample_csv,"bad.pdf"),"signature")

    stopifnot(length(list.files(dirname(copy$path)))==2L)
    foreign <- env$new_batch_record(cfg$pilots[[2]],"DT-CHECK")
    expect_error(env$get_document(foreign,doc$id),"this batch")
    foreign$documents <- saved$documents
    expect_error(env$get_document(foreign,doc$id),"missing")
  })
  check("Existing lot links are preserved, read-only and available in JSON and QR",{
    ids <- unname(env$lot_options(rec))
    mid <- env$new_record_id()
    final <- paste0("batch:",env$batch_storage_key(pilot$id,"DT-CHECK"))
    # Reproduce an existing batch made with the earlier editor.
    rec$lot_links <- list(
      list(step_id="mixing",step_name="Mixing",input_ids=as.list(ids),
           output_type="intermediate",output_lot="INT-001",output_id=mid,created_at=env$utc_time()),
      list(step_id="bottling",step_name="Bottling",input_ids=list(mid),
           output_type="final",output_lot="DT-CHECK",output_id=final,created_at=env$utc_time()))
    expect_error(env$remove_from_category(rec,"raw_materials",ids[1]),"protected")
    expect_error(env$update_category_record(rec,"raw_materials",ids[1],list(material_batch="new")),"protected")
    rec <- env$save_batch_record(rec)
    copy <- jsonlite::fromJSON(env$export_batch_to_project(rec),simplifyVector=FALSE)
    stopifnot(length(copy$lot_links)==2L,length(copy$documents)==2L,
              identical(copy$lot_links[[2]]$input_ids,list(mid)),
              identical(unlist(copy$lot_links[[1]]$input_ids),ids),
              nrow(env$lot_table(copy))==2L,
              identical(env$lot_tag(copy,copy$lot_links[[2]]$output_id),"DT-CHECK"),
              length(env$qr_png_raw(env$lot_tag(copy,mid)))>8L)
  })
  check("Edit, finish and reopen seven records without changing QR reference",{
    before <- env$qr_png_raw(rec$metadata$batch_id)
    first <- rec$production_process[[1]]
    rec <- env$update_category_record(rec,"production_process",first$record_id,list(value=23))
    rec$metadata$data_entry_status <- "finished"
    rec <- env$save_batch_record(rec)
    rec <- env$read_batch_record(pilot,"DT-CHECK")
    rec$metadata$data_entry_status <- "open"
    rec <- env$save_batch_record(rec)
    stopifnot(length(rec$lot_links)==2L,sum(lengths(rec[env$record_categories()]))==7,
       rec$production_process[[1]]$value==23, rec$production_process[[2]]$value==22.5,
       rec$production_process[[1]]$source=="manual",rec$production_process[[1]]$record_id==first$record_id,
       identical(before,env$qr_png_raw(rec$metadata$batch_id)))
  })
  check("Three pilot/batch lookups and one miss",{
    other <- cfg$pilots[[2]]
    env$save_batch_record(env$new_batch_record(other,"DT-CHECK"))
    env$save_batch_record(env$new_batch_record(pilot,"DT-SECOND"))
    stopifnot(env$read_batch_record(pilot,"DT-CHECK")$metadata$pilot_id==pilot$id,
              env$read_batch_record(other,"DT-CHECK")$metadata$pilot_id==other$id,
              env$read_batch_record(pilot,"DT-SECOND")$metadata$batch_id=="DT-SECOND",
              is.null(env$read_batch_record(other,"DT-SECOND")))
  })
  check("Reporting period and facility validation",{
    expect_error(env$reporting_context("Plant","2026-01-02T00:00:00Z","2026-01-01T00:00:00Z",""),"follow")
    stopifnot(env$reporting_context("Plant","","","")$reporting_scope=="context_only")
  })
  if (requireNamespace("testthat", quietly=TRUE)) {
    check("Shiny: new batch, external measurement, edit protection and search miss",{
      shiny::testServer(env$server,{
        session$setInputs(pilot="NAT",batch_id="DT-FOLLOW",workspace_tabs="visualization",
                          auto_refresh=TRUE,search_batch=1L)
        session$flushReact()
        stopifnot(!view_ready())
        outside <- env$new_batch_record(pilot,"DT-FOLLOW")
        outside <- env$save_batch_finalisation_inputs(outside,"2026-12-01T08:00:00Z","2026-12-01T09:00:00Z",10,"L")
        outside <- env$save_batch_record(outside)
        session$flushReact()
        stopifnot(view_ready(),current()$metadata$batch_id=="DT-FOLLOW")
        outside <- env$add_to_category(outside,"quality_control",list(check_name="pH",result="3.6"))
        # Simulate another process by using a separate writer environment without a signal.
        writer <- new.env(parent=baseenv())
        writer$batch_file <- env$batch_file
        writer$local_data_dir <- env$local_data_dir
        writer$batch_storage_key <- env$batch_storage_key
        writer$read_local_json <- env$read_local_json
        writer$utc_time <- env$utc_time
        writer$require_text <- env$require_text
        writer$write <- env$local_save_batch_record
        environment(writer$write) <- writer
        outside <- writer$write(outside)
        session$elapse(5500L)
        stopifnot(length(current()$quality_control)==1L)
        session$setInputs(batch_start_date=as.Date("2026-12-01"),batch_start_time="08:00",
                          batch_end_date=as.Date("2026-12-01"),batch_end_time="09:00",
                          batch_output_amount=10,batch_output_unit="L",update_from_view=1L)
        stopifnot(batch_ready())
        outside <- env$read_batch_record(pilot,"DT-FOLLOW")
        outside <- env$add_to_category(outside,"quality_control",list(check_name="new",result="2"))
        env$save_batch_record(outside)
        session$elapse(5500L)
        stopifnot(length(current()$quality_control)==1L)
        session$setInputs(batch_id="missing",search_batch=2L)
        stopifnot(!view_ready(),is.null(current()))
      })
    })
  }
}
