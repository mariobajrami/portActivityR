\name{pw_coverage}
\alias{pw_coverage}
\alias{pw_aggregate}
\title{Audit Daily Coverage and Aggregate Complete Calendar Periods}
\usage{
pw_coverage(x, start, end, ids = NULL, metric = NULL)
pw_aggregate(x, metric, start, end, ids = NULL, period = c("month", "week"))
}
\arguments{
\item{x}{Validated daily activity data.}
\item{start,end}{Inclusive ISO dates or Date objects.}
\item{ids}{Optional identifiers to include, even if none was returned. If
omitted, use identifiers present anywhere in the input.}
\item{metric}{Numeric activity field; optional for row coverage.
For aggregation use a documented additive activity field.}
\item{period}{Calendar month or Monday-start calendar week.}
}
\description{Distinguish a missing day from a reported zero and a reported day
with a missing value. Aggregate sums only for complete calendar periods.}
\details{Coverage is valid numeric days divided by expected calendar days,
with absent identifiers counted if explicitly requested. It measures data
presence, not completeness of AIS capture. Aggregation returns a sum of
observed values for diagnostics and a strict total only if the period is
fully within the requested date range and all its dates have valid values.
Partial boundary periods, absent days and missing values yield an undefined
strict total (NA). Do not combine quantities of different units or sum
overlapping ship-type and total fields. For research, preserve vintages.}
\value{A data frame with reported, expected, and valid days plus coverage.
Aggregation additionally returns the observed sum and strict total.}
\examples{
x <- data.frame(portid = c("port90001", "port90001"),
                date = c("2025-01-01", "2025-01-03"),
                portcalls = c(0, 3))
pw_coverage(x, "2025-01-01", "2025-01-03", metric = "portcalls")
pw_aggregate(x, "portcalls", "2025-01-01", "2025-01-31")
}
