\name{pw_read}
\alias{pw_read}
\alias{pw_validate}
\alias{pw_filter}
\alias{pw_save}
\alias{pw_load}
\title{Import, Validate, Filter and Save Daily Activity Data}
\usage{
pw_read(file, fields = NULL, date_format = NULL)
pw_validate(x)
pw_filter(x, ids = NULL, start = NULL, end = NULL)
pw_save(x, file)
pw_load(file)
}
\arguments{
\item{file}{A local CSV file for import, or a local RDS snapshot for save/load.
Use only files from sources you trust. Saving requires a new file path.}
\item{fields}{Optional character names of CSV fields to retain. The date, identifier and available port and geographic columns are retained automatically. Other columns are skipped during parsing.}
\item{date_format}{Optional explicit R date format for a non-ISO CSV date column, such as \code{"\%d/\%m/\%Y"}. No guessing of ambiguous dates.}
\item{x}{A data frame with a \code{portid} and \code{date} column (or consistent
year, month and day columns).}
\item{ids}{Optional vector of exact identifiers.}
\item{start,end}{Optional inclusive ISO date bounds. Supply both or neither.}
}
\description{Validate unique date-identifier keys, normalize dates and field
names, preserve explicit zeros and missing values, and filter without making
network requests. Local compressed RDS snapshots retain source metadata.}
\details{ISO dates and ArcGIS milliseconds are accepted. Documented call-count
fields must contain non-negative integers or missing values. Negative and
infinite activity values are rejected. Duplicate date-identifier keys stop
validation instead of being silently merged. CSV import records the input
checksum and import time; users remain responsible for source and vintage
verification. Snapshot files are compressed using XZ. A local index can also be saved: its validated daily data, not the environment, are stored. No automatic writes or
downloads occur. Source data rights remain separate from software licensing.}
\value{A validated, sorted data frame except for \code{pw_save()}, which
returns the saved path invisibly.}
\examples{
x <- data.frame(portid = c("port90001", "port90001"),
                date = c("2025-01-01", "2025-01-02"),
                portcalls = c(0, 3))
x <- pw_validate(x)
pw_filter(x, start = "2025-01-01", end = "2025-01-01")
f <- tempfile(fileext = ".rds")
pw_save(x, f)
pw_load(f)
unlink(f)
}
