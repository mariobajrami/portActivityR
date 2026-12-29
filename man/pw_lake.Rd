\name{pw_lake_build}
\alias{pw_lake_build}
\alias{pw_lake_open}
\alias{pw_lake_close}
\alias{pw_lake_select}
\alias{pw_lake_summarise}
\alias{print.pw_lake}
\title{Build and Query an Immutable Local Parquet Archive}
\usage{
pw_lake_build(source, path, fields = NULL, memory_limit = "512MB",
              threads = 2L, temp_limit = "2GB")
pw_lake_open(path, memory_limit = "512MB", threads = 2L,
             temp_limit = "2GB", verify = TRUE)
pw_lake_close(x)
pw_lake_select(db, ports = NULL, start = NULL, end = NULL,
               country = NULL, fields = NULL, max_rows = 1000000L)
pw_lake_summarise(db, ports = NULL, start = NULL, end = NULL,
                  country = NULL, metrics = NULL,
                  period = c("month", "week", "year"),
                  max_rows = 1000000L)
\method{print}{pw_lake}(x, ...)
}
\arguments{
\item{source}{Local CSV file, validated daily data frame, in-memory index, or
trusted package RDS snapshot. CSV import directly uses DuckDB, without loading
the full file into R. CSV dates are ISO date labels, legacy epoch milliseconds,
or consistent integer year/month/day. Use \code{pw_read()} first for another
explicit date format.}
\item{path}{A new archive directory in an existing parent for building; an
existing archive directory for opening. Existing archives are never overwritten.}
\item{fields}{Optional CSV projection, or selected fields for query.
Keys and any reporting flag are retained. For imports, available identification
and geographical metadata and date components are retained too.}
\item{memory_limit}{DuckDB engine memory limit, e.g. \code{"512MB"}.
This is not a bound on total R or system memory.}
\item{threads}{One or two engine threads.}
\item{temp_limit}{Engine spill-directory size limit. Ensure enough free disk
space for both staging database and compressed output during build.}
\item{verify}{Verify Parquet file checksum on open (default TRUE).}
\item{x,db}{An open archive of class \code{pw_lake}.}
\item{ports}{Exact local port names or canonical identifiers.}
\item{start,end}{Inclusive date bounds; defaults to archive date range.}
\item{country}{Optional ISO3 filter; selects identifiers represented in the catalogue.}
\item{max_rows}{Positive maximum rows returned by select, or summary grid size.
Narrow a selection or calculate a summary on disk instead of collecting a huge table.}
\item{metrics}{Documented additive activity fields, default available fields.}
\item{period}{Calendar grouping: month, Monday-start week or year.}
\item{...}{Unused arguments.}
}
\description{Optional DuckDB backend for large authorized local exports. Builds
a Zstandard-compressed Parquet archive and a provenance/checksum manifest;
queries selected fields and date ranges directly from disk.}
\details{Requires optional packages DBI and duckdb (version 2.0.1 or later).
The build validates keys and numeric activity fields, rejects duplicates, and
sorts by identifier and date to aid filtering on reads. On CSV input it stages
typed data in a separate temporary DuckDB file before exporting; it does not
claim zero memory or disk overhead. A local file checksum detects accidental
changes, not authenticity. Use trusted local files. Each archive is a frozen
snapshot; build new paths for later provider vintages. No external SQL,
automatic refresh or network downloads are offered. The usual \code{pw_find()},
\code{pw_select()}, \code{pw_summarise()}, \code{pw_panel()} and
\code{pw_anomalies()} functions also accept open archives. Daily panels and
anomalies collect selected data into R subject to row limits. Aggregate in SQL
when possible. Missing days, unreported placeholders and numeric zeros are
distinct. Parquet compression and query times vary by data and hardware.
DateOnly is a calendar label, not evidence of the provider's source time zone.}
\value{\code{pw_lake_build()} returns the archive directory invisibly.
\code{pw_lake_open()} returns an open archive object; close it explicitly.
Selection and summary return data frames. Printing returns the archive invisibly.}
\examples{
if (requireNamespace("DBI", quietly = TRUE) &&
    requireNamespace("duckdb", quietly = TRUE) &&
    utils::packageVersion("duckdb") >= "2.0.1") {
  path <- tempfile()
  pw_lake_build(pw_demo(), path)
  lake <- pw_lake_open(path)
  pw_find(lake)
  pw_select(lake, "Demo Bay", "2024-02-01", "2024-02-03")
  pw_summarise(lake, metrics = "portcalls")
  pw_lake_close(lake)
  unlink(path, recursive = TRUE)
}
}
