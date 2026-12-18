# Editing Digital Tagging

- ui.R / server.R: forms, searches, edit/delete, JSON export and QR preview.
- R/storage.R: local repository, version checks, file locks and backwards-compatible names.
- R/data_access.R: deployment-owned read/write adapters; no inferred remote writes.
- R/tagging.R, api.R and R/qr_service.R: local QR, HTTP endpoint and client.
- config/pilots.json and completeness_rules.json: pilot catalogue and provisional inclusion rules.
- README.md documents deployment, environment variables and outstanding integration decisions.

Run source("tests/run_all.R") from the project root after changes. Keep real pilot data private.
