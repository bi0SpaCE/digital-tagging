# DTU review — implementation and verification register (18 December 2026)

This revision is based on the updated dashboard ZIP provided by CARTIF. It
keeps the existing R/Shiny layout, generic pilot configuration, local
prototype and optional QR API. The previous ZIP is not changed.

**Status key:** *Revised* = code/documentation changes included; runtime
verification of this exact revision is pending. *Open* = additional evidence,
implementation, authorization or consortium decisions still needed.

| DTU item | Revised in this package | Open / verification required |
|---|---|---|
| 3.1 Startup | Source and Rscript entry paths, dependency check, port validation; one start guide | Run exact revision on Windows and Linux |
| 3.2 Dependencies | Fixed installer syntax, filelock/digest in dependency list, Linux native libraries, optional repository snapshot, version reporting | Clean Linux install, exact dependency lockfile based on successful installation |
| 3.3 Licence | Licence decision documented | CARTIF/consortium must authorize a software licence |
| 3.4 Local writes | Validated temporary JSON, replacement without deleting old data, controlled failure | Execute on target filesystem; backup policy |
| 3.5 Concurrency | Identity-based locks, UUID revisions, stale/draft protection, independent-process test | Execute regression suite and two-session UI check; distributed storage is out of scope |
| 3.6 Containers | Non-root UID/GID, data and export mounts, exclusions for local material and secrets | Build/start on Docker and Linux, verify persistence and permissions; production security |
| 3.7 Architecture / DoA | Explicit local prototype boundary, distinction between local and remote delivery, adapters retained, no false finalization | Confirm AAS ownership/mapping, DCOF, Batch DT Creator and missing-values interaction, DPP, event/real-time operation, identification scope, CSV/PDF requirements, pilot validation and TRL evidence against D4.3/DoA |
| 3.8 Reproducibility / privacy | Removed Git/RStudio metadata and local records/exports from distributed ZIP; separate labelled synthetic fixture | Review screenshots and actual Git history before sharing; verify final repo matches delivered code |
| 3.9 REST / QR | 64 KiB request limit, input checks, optional bearer token and regression cases | Execute HTTP tests; confirm final resolvable QR payload, token policy, CORS needs, production TLS/rate limits |
| 3.10 Identity / duplicates | Collision-resistant filenames, legacy lookup, duplicate warning preserving repeated measurements | Run filename and CRUD checks; agree pilot-specific duplicate policy |
| 3.11 MFT | Numeric IDs, verified external/local identity, deduplication, optional HTTPS bearer token and bounded GET retries | Test real contract, number-to-ID resolution and authentication; synchronous import still needs non-blocking design if required |
| 3.12 Reliability / usability | Corrupt JSON errors, persistent QR/delivery messages, explicit UTC, configurable category completeness, grouped tests | Verify UI behaviour; approve per-pilot completeness rules, field/timezone policy and deferred extension helpers |
| 3.13 Documentation | English startup, README and editing guides, corrected test references, clear synthetic example | Review against final D4.3 and actual test results |

## Acceptance in the next R session

1. Extract in a new folder. Open the RStudio project; preserve prior personal data
   in a backup. Run `source("install_packages.R")` and
   `source("tests/run_all.R")`. Check the final PASS/FAIL/SKIP summary.
2. Run `source("run_app.R")`: save or load a disposable batch, add/edit/delete a
   record, search after restart, export JSON, show/download QR, check status.
3. If automatic HTTP tests are skipped, use a second R session with
   `source("run_api.R")`, then `source("tests/api_http.R"); run_api_tests()`.
   Stop the API afterwards.
4. Optionally import the synthetic Naturae fixture via
   `source("Cargar_demo_Naturae.R")` while the dashboard is stopped.
5. On a Linux/Docker host verify clean build, both services and mounted files
   before reporting cross-platform deployment as validated.

No runtime R or Docker tests could be executed in the packaging environment.
No real consortium service, pilot data, GitHub push or licensing decision was
performed. The synthetic fixture is not industrial measurement evidence.
