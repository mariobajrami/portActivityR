\name{pw_anomalies}
\alias{pw_anomalies}
\title{Flag Unusual Daily Activity Against a Trailing Baseline}
\usage{
pw_anomalies(db, ports = NULL, start = NULL, end = NULL,
             country = NULL, metric = "portcalls", window = 30L,
             min_valid = NULL, probs = c(0.05, 0.95),
             max_rows = 1000000L)
}
\arguments{
  \item{db}{A local data source or an index from \code{pw_open()}.}
  \item{ports}{Optional port identifiers or exact port names.}
  \item{start,end}{Inclusive output dates, defaulting to the index bounds.
    Earlier data are read automatically to construct the baseline.}
  \item{country}{Optional ISO3 codes used to resolve identifiers.}
  \item{metric}{A single documented numeric activity field.}
  \item{window}{Number of preceding calendar days, at least two. The
    current day is never part of its own baseline.}
  \item{min_valid}{Minimum number of valid historical values in the window,
    at least two. Default is \code{window}, requiring complete history.
    Set this explicitly to allow incomplete windows.}
  \item{probs}{Two empirical quantile probabilities, one strictly below and
    one strictly above 0.5, in the interval from 0 to 1.}
  \item{max_rows}{Maximum rows in the dense daily grid, including the
    lookback before the requested start.}
}
\description{
  Compare each reported daily observation with the median and an empirical
  quantile band from preceding calendar days of the same port.
}
\details{
  The function uses a dense calendar, so an absent row is not counted as
  zero and a reported zero is a valid observation. If a data frame already
  contains logical \code{reported} flags (for example, output from
  \code{pw_panel()}), these are preserved and an unreported metric must
  be missing. Quantiles are the
  empirical type-7 quantiles of finite reported values. With the default
  \code{min_valid = NULL}, a missing historical day or missing metric
  prevents scoring the current day. A relaxed \code{min_valid} uses only
  valid data and exposes baseline coverage.

  A reported value is flagged if it lies strictly below the lower quantile
  or strictly above the upper quantile. Equality with a bound is not flagged.
  A collapsed band (\code{zero_band = TRUE}) is valid for empirical
  comparisons, including discrete counts. The function never divides by band
  width. Percentage deviation from a zero median is undefined and returned
  as \code{NA}. Quantile bands based on small samples are unstable.

  These are descriptive flags, not confidence intervals, causal effects,
  confirmed disruptions, vessel cancellations, or statistical significance
  tests. Weather, holidays, seasonality, changes in measurement coverage,
  and other factors may explain unusual activity. No seasonal or
  day-of-week adjustment is performed. The rolling algorithm does not
  use future observations, but a historical archive may have been revised
  after the scored date. A genuinely point-in-time evaluation requires
  timestamped source snapshots.
}
\value{
  A data frame of requested daily dates and ports. \code{reported} indicates
  that an input row existed. \code{actual} is the selected metric.
  \code{baseline_start}, \code{baseline_end}, \code{baseline_expected_days},
  \code{baseline_reported_days}, \code{baseline_valid_days},
  \code{baseline_coverage}, and \code{baseline_complete} describe history.
  \code{baseline_median}, \code{lower}, \code{upper}, and \code{zero_band}
  describe the empirical reference band; they are missing if history is
  insufficient. \code{difference} and \code{pct_difference} compare the
  value with the median when defined. \code{anomaly} is \code{TRUE} outside
  the band, \code{FALSE} within the band, and \code{NA} when comparison is
  unavailable. \code{status} distinguishes \code{below_band},
  \code{above_band}, \code{within_band}, \code{unreported},
  \code{missing_value}, and \code{insufficient_history}.
}
\examples{
db <- pw_open(pw_demo())
flags <- pw_anomalies(db, "Demo Bay", "2024-02-01", "2024-03-31",
                      window = 14)
head(flags[, c("date", "actual", "baseline_median", "anomaly")])
subset(flags, !is.na(anomaly) & anomaly)
# Allow incomplete historical windows explicitly; inspect coverage.
relaxed <- pw_anomalies(db, "Demo Harbour", "2024-02-10", "2024-03-15",
                       window = 14, min_valid = 12)
head(relaxed[, c("date", "baseline_coverage", "status")])
}
