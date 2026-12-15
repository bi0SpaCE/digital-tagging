# How to Edit the Digital Tagging Dashboard v0.5.1

The application code is organised into the following modules:

- `ui.R`: User interface and the five data categories.
- `server.R`: Data storage, retrieval, editing, deletion, export and QR code management.
- `global.R`: Configuration and module initialisation using absolute paths.
- `run_app.R`: Launches the Shiny application from the correct directory.
- `R/storage.R`: Local JSON storage. **Do not delete the `data/local/` folder.**
- `R/qr_service.R`: HTTP client for the standalone QR code API.
- `www/styles.css` and `www/features_v05.css`: Dashboard styling.
- `config/pilots.json`: Default process steps for each pilot.
- `config/completeness_rules.json`: Provisional rules for assessing tag completeness.

## Modifying the application
