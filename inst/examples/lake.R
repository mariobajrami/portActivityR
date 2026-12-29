# Optional out-of-core backend. All data are synthetic; no network access.
library(portActivityR)
if (requireNamespace("DBI", quietly = TRUE) &&
    requireNamespace("duckdb", quietly = TRUE) &&
    utils::packageVersion("duckdb") >= "2.0.1") {
  dir <- tempfile()
  dir.create(dir)
  csv <- file.path(dir, "demo.csv")
  utils::write.csv(pw_demo(), csv, row.names = FALSE)
  archive <- file.path(dir, "vintage_A")
  pw_lake_build(csv, archive, fields = c("portcalls","import","export"))
  lake <- pw_lake_open(archive)
  print(lake)
  print(pw_find(lake, "demo", country = "ITA"))
  print(pw_select(lake, "Demo Bay", "2024-02-01", "2024-02-03"))
  print(pw_summarise(lake, country = "ITA", metrics = c("portcalls","import")))
  print(head(pw_anomalies(lake, "Demo Bay", "2024-02-01", "2024-02-29", window = 14)))
  pw_lake_close(lake)
  # A new source vintage belongs to a NEW directory; never replace the old one.
  old <- pw_demo()
  changed <- old
  changed$portcalls[1] <- 0
  pw_lake_build(changed, file.path(dir, "vintage_B"))
  revised <- pw_lake_open(file.path(dir, "vintage_B"))
  print(pw_select(revised, "Demo Bay", "2024-01-01", "2024-01-01"))
  pw_lake_close(revised)
  unlink(dir, recursive = TRUE)
}
