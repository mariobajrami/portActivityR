\name{pw_open}
\alias{pw_open}
\alias{pw_find}
\alias{pw_select}
\alias{print.pw_index}
\title{Open an Indexed Local Data Set and Query It Efficiently}
\usage{
pw_open(source, fields = NULL, date_format = NULL)
pw_find(db, query = NULL, country = NULL, exact = FALSE)
pw_select(db, ports = NULL, start = NULL, end = NULL, country = NULL,
          fields = NULL)
\method{print}{pw_index}(x, ...)
}
\arguments{
\item{source}{Local CSV path, snapshot RDS path created with \code{pw_save()},
daily data frame, or an existing index.}
\item{fields}{For CSV import, keep selected fields plus identifiers and
metadata; other columns are skipped during parsing. For selection, retain
the listed fields plus date and portid.}
\item{date_format}{Explicit CSV date format for non-ISO dates.}
\item{db}{An index created with \code{pw_open()}, an open Parquet archive, or an input accepted by pw_open().}
\item{query}{Single case-insensitive substring to find in names or IDs.
If omitted, list all available metadata.}
\item{country}{Optional one or more three-letter ISO country codes.
Requires source \code{iso3}. Selects identifiers represented in the catalogue;
does not harmonize historical geography.}
\item{exact}{Use exact name or ID matching instead of substring search.}
\item{ports}{Vector of exact names or IDs. If a name identifies multiple
ports, resolve it with the country filter or exact ID.}
\item{start,end}{Inclusive Date or ISO date bounds. Omitted bounds default
to the full range of the local index.}
\item{x}{A local index to print.}
\item{...}{Unused additional arguments.}
}
\description{Open once and validate once, then use an in-memory index to
select rows by port and date without validating or rescanning the entire
table for each query. The index is not an external database.}
\details{The first open reads and sorts the file in memory. Selecting only
needed CSV columns reduces retained memory. Date searches use ordered
per-port ranges. The locked index is read-only through the public functions.
Metadata and historical labels are retained as provided. For ambiguous
port names, no fuzzy matching or automatic guess is made. Local workflows
make no network requests. Large inputs must fit available RAM; for durable
storage, save a compressed snapshot with \code{pw_save()}.}
\value{\code{pw_open()} returns a read-only index of class \code{pw_index}.
\code{pw_find()} returns a catalogue data frame and \code{pw_select()}
returns selected daily data. Printing returns the index invisibly.}
\examples{
db <- pw_open(pw_demo())
db
pw_find(db, "demo", country = "ITA")
pw_select(db, ports = c("Demo Bay", "Demo Harbour"),
          start = "2024-02-01", end = "2024-02-03",
          fields = c("portcalls", "import"))
}
