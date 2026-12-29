\name{pw_panel}
\alias{pw_panel}
\alias{pw_summarise}
\title{Build a Complete Daily Calendar and Aggregate Several Metrics}
\usage{
pw_panel(db, ports = NULL, start = NULL, end = NULL, country = NULL,
         metrics = NULL, max_rows = 1000000L)
pw_summarise(db, ports = NULL, start = NULL, end = NULL, country = NULL,
             metrics = NULL, period = c("month", "week", "year"),
             max_rows = 1000000L)
}
\arguments{
\item{db}{Indexed local data, an open Parquet archive, or any input accepted by \code{pw_open()}.}
\item{ports}{Vector of exact names or identifiers.}
\item{start,end}{Inclusive date bounds. Defaults to index range.}
\item{country}{Optional ISO3 country filter, selects identifiers.}
\item{metrics}{Character vector of documented numeric additive activity
fields; defaults to available documented fields.}
\item{period}{Calendar month, Monday-start week or calendar year.}
\item{max_rows}{Positive integer safety limit for the output grid.
Summaries count metric-port-period rows; panels count port-day rows.}
}
\description{Create a daily panel with an explicit \code{reported} flag,
or compute a long-format table of totals and data-coverage metrics for
several measures in one pass.}
\details{Absent rows are inserted with \code{reported=FALSE} and NA values.
Reported records retain their original zeros and missing values.
For each metric, the observed sum is diagnostic only; strict total is
NA if the period is clipped, a day is absent or the metric is missing.
Expected days use the actual calendar, including leap days.
Coverage denotes reported numeric support, not completeness of AIS capture.
A grid-size check prevents accidental oversized output.
Never sum incompatible units or overlapping cargo categories.}
\value{A data frame with daily records or metric-period-port summaries.
The summary includes \code{expected_days}, \code{reported_days},
\code{valid_days}, \code{missing_days}, \code{missing_value_days},
\code{observed_sum}, \code{complete}, \code{total}, and \code{coverage}.}
\examples{
db <- pw_open(pw_demo())
pw_panel(db, "Demo Harbour", "2024-02-10", "2024-02-12",
         metrics = "portcalls")
pw_summarise(db, start = "2024-02-01", end = "2024-02-29",
             metrics = c("portcalls", "import"), period = "month")
}
