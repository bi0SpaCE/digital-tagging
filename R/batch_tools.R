# In-process notification only. External writers are covered by the timer.
# The shared signal exposes no batch data.
batch_change_signal <- shiny::reactiveVal(NULL)

# Green card used by all five information categories.
tag_box <- function(title, ..., width = 12L) {
  shinydashboard::box(
    title = title, width = width, status = "success",
    solidHeader = TRUE, collapsible = FALSE, ...
  )
}

reporting_ui <- function() {
  shiny::tags$details(class="dt-details",
    shiny::tags$summary("Facility, reporting period and allocation (optional)"),
    shiny::p("Facility or period totals are contextual. For a batch share, enter the allocated value and document the allocation method."),
    shiny::textInput("sus_facility","Facility",""),
    shiny::textInput("sus_period_start","Period start (UTC)","",placeholder="YYYY-MM-DDTHH:MM:SSZ"),
    shiny::textInput("sus_period_end","Period end (UTC)","",placeholder="YYYY-MM-DDTHH:MM:SSZ"),
    shiny::textInput("sus_allocation_method","Allocation method","")
  )
}

bind_batch_tools <- function(input,output,current,get_current,get_selected_record,
                            view_ready,safely,show_saved_json) {
  pending <- shiny::reactiveVal(NULL)
  shiny::observeEvent(list(input$pilot,input$batch_id),{
    pending(NULL)
  },priority=50)
  shiny::observeEvent(input$open_import, {
    safely({
      if (!local_mode()) stop("Attachments require local storage.")
      m <- get_current()$metadata
      token <- paste0("upload_",new_record_id())
      pending(list(metadata=m,token=token))
      shiny::showModal(shiny::modalDialog(title="Import files",
        shiny::strong(paste(m$pilot_name, m$batch_id, sep=" / ")),
        shiny::p("The original file will be saved locally with this batch. Its contents will stay out of the dashboard."),
        shiny::fileInput(token,"CSV or PDF (up to 5 MiB)",accept=c(".csv",".pdf")),
        shiny::selectInput("file_category","Category (optional)",
          choices=c("Whole batch"="batch",stats::setNames(names(category_labels),category_labels)),
          selected="batch",selectize=FALSE),
        footer=shiny::tagList(shiny::modalButton("Cancel"),
          shiny::actionButton("confirm_upload","Save to batch",class="btn-success"))))
    })
  })
  shiny::observeEvent(input$confirm_upload, {
    safely({
      target <- pending()
      rec <- get_current()
      if (is.null(target) || !identical(target$metadata,rec$metadata))
        stop("The selected batch changed. Choose the file again.")
      file <- input[[target$token]]
      if (is.null(file) || !is.data.frame(file) || nrow(file)!=1L)
        stop("Choose one file and wait for the upload to finish.")
      saved <- attach_file(rec,input$file_category,file$datapath[[1]],file$name[[1]])
      pending(NULL)
      current(saved)
      show_saved_json(saved,"File saved locally")
      shiny::removeModal()
      shiny::showNotification("File saved locally with this batch.",type="message",duration=3)
    })
  })
  # Read-only compatibility with links stored by previous versions.
  output$trace_controls <- shiny::renderUI({
    shiny::req(view_ready())
    rec <- get_selected_record()
    if (!length(rec$lot_links)) return(NULL)
    shiny::fluidRow(tag_box("Lot traceability",
      shiny::div(class="dt-table-scroll",shiny::tableOutput("trace_table")),
      shiny::selectInput("lot_id","Select a lot",lot_options(rec,TRUE)),
      shiny::textOutput("lot_payload"),
      shiny::downloadButton("download_lot_qr","Download lot QR")))
  })
  output$trace_table <- shiny::renderTable({shiny::req(view_ready());lot_table(get_selected_record())})
  selected_tag <- function() lot_tag(get_selected_record(),shiny::req(input$lot_id))
  output$lot_payload <- shiny::renderText({paste("QR reference:",selected_tag())})
  output$download_lot_qr <- shiny::downloadHandler(
    filename=function()paste0("Lot_",safe_key(selected_tag()),".png"),
    contentType="image/png",content=function(file)save_qr_png(selected_tag(),file))
}
