# portActivityR: quickstart (all data are fictional).
# Run after library(portActivityR). No network access is required.
library(portActivityR)

# 01. Start immediately with deterministic demo data
x <- pw_demo()
head(x)

# 02. Open a reusable local index (one initial read/validation)
db <- pw_open(x)
print(db)

# 03. List all ports and identifiers available in the local archive
pw_find(db)

# 04. Search by a partial name, case-insensitive
pw_find(db, "harbour")
pw_find(db, "demo", country = "ITA")

# 05. Select the dates for one port by exact name
a <- pw_select(db, "Demo Bay", "2024-02-01", "2024-02-29")
head(a)

# 06. Select several ports by exact name or identifier
b <- pw_select(db, c("Demo Bay", "port90002"),
               "2024-02-01", "2024-02-29")
head(b)

# 07. Select all ports in a country
italy <- pw_select(db, country = "ITA")
unique(italy[c("portid","portname")])

# 08. Fetch only the columns you need from your local index
small <- pw_select(db, "Demo Bay", fields = c("portname","portcalls","import"))
head(small)

# 09. Audit a missing day and preserve reported zero calls
gap <- pw_panel(db, "Demo Harbour", "2024-02-10", "2024-02-12",
                metrics = "portcalls")
print(gap)

# 10. Identify all reported days with missing import values
panel <- pw_panel(db, "Demo Bay", "2024-02-01", "2024-02-29",
                  metrics = c("portcalls","import"))
subset(panel, reported & is.na(import))

# 11. Check completeness by port and metric
pw_coverage(b, "2024-02-01", "2024-02-29",
            ids = c("port90001", "port90002"), metric = "portcalls")

# 12. Monthly multi-port and multi-metric comparison
monthly <- pw_summarise(db, country = "ITA", metrics = c("portcalls","import","export"),
                        period = "month")
print(monthly)

# 13. Keep only complete months for an econometric analysis
complete_months <- subset(monthly, complete)
head(complete_months)

# 14. Weekly and annual totals (partial boundary periods stay NA)
pw_summarise(db, "Demo Bay", metrics = "portcalls", period = "week")
pw_summarise(db, "Demo Bay", metrics = "portcalls", period = "year")

# 15. Use the original single-metric function for compatibility
pw_aggregate(a, "portcalls", "2024-02-01", "2024-02-29")

# 16. Visualize activity without any plotting dependencies.
# To keep this example runnable in a headless session, use a temporary PDF.
plot_file <- tempfile(fileext = ".pdf")
grDevices::pdf(plot_file)
plot(a$date, a$portcalls, type = "l", col = "navy",
     main = "Fictional demo: daily port calls", xlab = "Date", ylab = "Calls")
grDevices::dev.off()
unlink(plot_file)

# 17. Export a reproducible snapshot and reopen it
file <- tempfile(fileext = ".rds")
pw_save(db, file)
reopened <- pw_open(file)
stopifnot(identical(pw_select(db), pw_select(reopened)))
unlink(file)

# 18. Import a local CSV and retain only useful columns while parsing
file <- tempfile(fileext = ".csv")
utils::write.csv(x, file, row.names = FALSE)
slim <- pw_open(file, fields = c("portcalls", "import"))
head(pw_select(slim))
unlink(file)

# 19. Explicitly parse a non-ISO date format (no guessing)
f <- tempfile(fileext = ".csv")
d <- data.frame(portid = "port90001", date = "01/02/2024", portcalls = 0)
utils::write.csv(d, f, row.names = FALSE)
pw_read(f, date_format = "%d/%m/%Y")
unlink(f)

# 20. Construct a regression-ready table: exclude unreported days;
# retain zero as an actual observation. This example is not causal.
reg <- subset(pw_panel(db, "Demo Bay", metrics = c("portcalls","import")),
              reported & !is.na(import))
summary(stats::lm(log1p(import) ~ portcalls, data = reg))

# 21. Export aggregate results as CSV (choose your own destination if desired)
out <- tempfile(fileext = ".csv")
utils::write.csv(complete_months, out, row.names = FALSE)
unlink(out)

# 22. Check provenance of the local input; synthetic data is explicitly marked
attr(x,"pw_provenance")

# OPTIONAL LIVE DATA — disabled. User must run explicitly.
# This package respects the provider's limit, no bulk or scheduled requests.
# Review https://www.imf.org/en/about/copyright-and-terms first.
if (FALSE) {
  ports <- pw_ports("NLD", "Rotterdam")
  print(ports)
  live <- pw_fetch("port1114", "2025-01-01", "2025-01-03",
                   fields = c("portname","portcalls","portcalls_container",
                              "portcalls_cargo","import","export"))
  print(live)
  # Chokepoint counts/capacity are distinct from port trade measures.
  transit <- pw_fetch("chokepoint1","2025-01-01","2025-01-03",
                      dataset="chokepoints")
  print(transit)
}

# Further independent specialist examples:
# source(pw_examples("lake"))      # optional DuckDB/Parquet
# source(pw_examples("weather"))   # explicit daily conventions
# source(pw_examples("anomalies")) # trailing-only descriptive flags
