# portActivityR

**Simple, fast and reproducible analysis of daily maritime port activity.**

Independent R software by Mario Bajrami; version 0.3.0, not yet available from CRAN. No registration or API key is needed for local analysis.
The code is MIT-licensed; that license does not apply to underlying data.

## Get started in three lines

Install the source archive from this repository's release (select it in the file
chooser); then run:

```r
install.packages("jsonlite")
install.packages(file.choose(), repos = NULL, type = "source")
library(portActivityR)
```

Alternatively, after the GitHub release is available:
```r
install.packages('remotes')
remotes::install_github('mariobajrami/portActivityR@v0.3.0')
```

Try every function immediately with fictional data, **offline**:

```r
db <- pw_open(pw_demo())
pw_find(db)
pw_summarise(db, "Demo Bay", metrics = "portcalls")
```

## 22 quickstart examples, plus three specialist guides

Open the installed example script in RStudio (or execute it):
```r
file.edit(pw_examples())
source(pw_examples())
```
Additional scripts:
```r
source(pw_examples("lake"))      # optional DBI + duckdb
source(pw_examples("weather"))   # trusted local weather data
source(pw_examples("anomalies")) # trailing-calendar comparison
```

All examples use synthetic data. They demonstrate names, IDs, multiple ports,
country filters, column projection, missing-day checks, weekly/monthly/yearly
statistics, graphics, regression-ready data, CSV import/export and compressed
snapshots. The optional live-API examples are disabled by default.

## Fast local workflow with authorized data

Download your permitted PortWatch CSV export through the official platform.
Open it once; query it many times without rereading or validating the full
archive. For a wide file, retain only the metrics needed during import.

```r
db <- pw_open("my_portwatch_export.csv",
              fields = c("portcalls", "import", "export"))
pw_find(db, country = "ITA")
p <- pw_select(db, ports = c("Napoli", "Salerno"),
               start = "2024-01-01", end = "2024-12-31")
monthly <- pw_summarise(db, country = "ITA",
                       start = "2024-01-01", end = "2024-12-31",
                       metrics = c("portcalls","import","export"))
```

The real-data commands illustrate a workflow; use `pw_find()` to verify
the actual spellings and available fields in your export. If the file contains
a non-ISO date format, specify it explicitly, e.g.
`pw_open("file.csv", date_format = "%d/%m/%Y")`.

```r
pw_save(db, "snapshot_2026_12_29.rds")
db <- pw_open("snapshot_2026_12_29.rds")
```

The saved RDS is compressed and stores the original data and provenance,
not a serialized index. File conversion and index creation take time and RAM;
repeated queries are the accelerated stage. Time and compression depend on
your input, hardware and selected columns.

## Functions at a glance

| Task | Function |
|---|---|
| Play with fictional data | `pw_demo()` |
| Open reusable local index | `pw_open()` |
| Find port names and identifiers | `pw_find()` |
| Select ports, dates, fields | `pw_select()` |
| Complete daily calendar | `pw_panel()` |
| Weekly, monthly, yearly multi-metric totals | `pw_summarise()` |
| Save/load a compressed snapshot | `pw_save()`, `pw_load()` |
| Validate/import/filter a data frame | `pw_validate()`, `pw_read()`, `pw_filter()` |
| Coverage and single-metric aggregation | `pw_coverage()`, `pw_aggregate()` |
| Bounded request to the public provider | `pw_ports()`, `pw_fetch()` |
| Read or run the example script | `pw_examples()` |

## Data quality: zero is not missing

```r
db <- pw_open(pw_demo())
pw_panel(db, "Demo Harbour", "2024-02-10", "2024-02-12", metrics = "portcalls")
pw_summarise(db, "Demo Harbour", "2024-02-01", "2024-02-29",
             metrics = "portcalls")
```

The demo intentionally lacks one daily record. The panel marks it unreported;
strict monthly totals stay NA if any expected day is missing. A reported
zero remains zero. The observed subtotal is labelled separately and must
not be treated as a complete period. All periods use actual calendar days,
including leap days; weeks begin Monday. Reported coverage does not measure
the accuracy of vessel detection.

## Optional user-initiated network requests

Public services have strict limits and can be temporarily unavailable.
Live requests cover at most 31 days and five exact IDs. No automatic
retries, parallel scraping, or bulk downloading. For large authorized
exports, use the local workflow.

```r
# Only run explicitly after reviewing the provider terms.
pw_ports("NLD", "Rotterdam")
pw_fetch("port1114", "2025-01-01", "2025-01-03",
         fields = c("portcalls", "import", "export"))
pw_fetch("chokepoint1", "2025-01-01", "2025-01-03", dataset = "chokepoints")
```

## Source, definitions and rights

[PortWatch official site](https://portwatch.imf.org/).
[IMF copyright and usage terms](https://www.imf.org/en/about/copyright-and-terms).
Port data include daily estimated port-call counts and estimated imports and
exports; chokepoints offer separate transit counts and capacity measures.
Consult source metadata for units and definitions; do not combine unlike
metrics, overlapping totals and components, or treat port totals as actual
customs transactions, passenger counts, vessel-level logs or cancellations.
PortWatch estimates can be revised, so preserve source vintages. Attribute
the IMF, PortWatch, dataset URL, retrieval date, any transformations, and
source partners where required. General terms restrict systematic/bulk
automated downloads; obtain appropriate permissions before bulk or
commercial reuse. No source data or logos are bundled. This project is
independent and does not imply affiliation or endorsement by the provider.

## Optional out-of-core archive: DuckDB + Parquet

Install optional packages once if you need larger-than-memory processing.

```r
install.packages(c("DBI", "duckdb"))
library(portActivityR)
# Use an authorized local source, not a bulk downloader.
pw_lake_build("my_portwatch_export.csv", "snapshot_A",
              fields = c("portcalls","import","export"), memory_limit="512MB")
lake <- pw_lake_open("snapshot_A")
pw_find(lake, country="ITA")
daily <- pw_select(lake, ports="Napoli", start="2024-01-01", end="2024-03-31")
monthly <- pw_summarise(lake, country="ITA", metrics=c("portcalls","import","export"))
pw_lake_close(lake)
```

The build stages and validates the whole CSV in DuckDB, then writes a
compressed Parquet file; later queries use column and date filters directly
on disk. Only selected results are brought into R. The engine memory limit
does not cap total system memory. Temporary staging requires free disk space.
A checksum guards against accidental corruption. Never overwrite an archive:
make a new path for each source vintage (historical PortWatch estimates may
be revised). If a new source has changed values, keep both vintages.
For a very large selection, aggregate on disk rather than collecting raw rows.

## Join weather with explicit daily conventions

```r
db <- pw_open(pw_demo())
daily <- pw_panel(db, "Demo Bay", "2024-02-01", "2024-02-03",
                  metrics="portcalls")
weather <- data.frame(portid="port90001", date="2024-02-01", wind_ms=10)
joined <- pw_weather(daily, weather, variables="wind_ms",
                     units=c(wind_ms="m/s"), source="Fictional weather",
                     weather_tz="UTC", port_tz="UTC",
                     weather_kind="observation")
joined
```

Use a trusted local CSV or data frame; for grid cells or weather stations
supply an explicit port-to-weather-ID mapping. The join retains missing
weather and traffic flags. A DateOnly field has no intrinsic time zone.
Declare the actual day convention from source documentation; if unknown,
strict joining refuses to claim matching time intervals. NASA POWER daily
defaults to local solar time; request/document UTC only if appropriate.
Never confuse a gridded weather observation/reanalysis with a berth-level
measurement or a forecast known at a particular issuance time.

## Flag unusual traffic, not verified disruptions

```r
db <- pw_open(pw_demo())
a <- pw_anomalies(db, "Demo Bay", "2024-02-01", "2024-03-31",
                  metric="portcalls", window=14)
subset(a, anomaly %in% TRUE)
```

The function compares observations to preceding calendar-day empirical
quantiles; the current day is never part of its own baseline. Zero activity
and missing observations remain distinct. The default requires a full
trailing window; explicit min_valid can relax it. Flags are descriptive
signals only, not evidence of cancellations, causes, or live forecasting
skill. Use a fixed source vintage for reproducibility.
