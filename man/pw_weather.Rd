\name{pw_weather}
\alias{pw_weather}
\title{Join Daily Port Activity with Explicitly Mapped Weather Data}
\usage{
pw_weather(x, weather, variables, units, source,
           weather_tz, port_tz = "unknown", mapping = NULL,
           alignment = c("strict", "date_label"),
           weather_kind = c("unspecified", "observation", "reanalysis", "forecast"))
}
\arguments{
\item{x}{Daily activity data frame, e.g. from \code{pw_panel()} or
\code{pw_select()}, with unique \code{portid} and \code{date} keys.}
\item{weather}{A local CSV file path or a weather data frame. Must
contain daily \code{date} and either canonical \code{portid} values,
or \code{weather_id} values when a mapping is supplied.}
\item{variables}{Distinct names of numeric weather columns to join. Use
simple field names, e.g. \code{wind_ms} or \code{wave_m}.}
\item{units}{Named character vector specifying one unit for each
weather variable, e.g. \code{c(wind_ms = "m/s", wave_m = "m")}.
Units are recorded, not inferred or converted.}
\item{source}{A non-empty description of the original weather source,
product, aggregation and vintage if available.}
\item{weather_tz}{Time zone defining the already-aggregated weather
day, e.g. \code{"UTC"} or \code{"Europe/Rome"}. Unknown or local solar time must be explicitly labelled; strict joins require a verified common time zone.}
\item{port_tz}{Corresponding time zone of the activity dates. Default unknown. Set this only if supported by source documentation. ArcGIS DateOnly does not establish a time-zone convention.}
\item{mapping}{Optional data frame of explicit \code{portid} to
\code{weather_id} matches. A single weather identifier per port is
required; multiple ports may share an identifier. No geographical
mapping is inferred. Unmapped ports remain in the output.}
\item{weather_kind}{Nature of the weather data. Preserve and verify issuance times separately for forecasts; a daily label join is not an ex ante forecast test.}
\item{alignment}{Default strict requires matching time zones.
\code{"date_label"} explicitly permits an exploratory join on printed
calendar dates when time zones differ, with a warning and recorded
provenance. No time conversion is performed.}
}
\description{Left-join already-authorized daily weather observations
to a port-day data frame. Validate keys, record units and provenance,
and keep weather missingness separate from activity missingness. No
network access is performed.}
\details{Use one row per weather identifier and day. Dates must
be valid Date objects or ISO YYYY-MM-DD strings, not timestamps.
First aggregate subdaily weather for the intended day boundaries and
physical quantity (for example maximum gust rather than a sum).
This function does not choose locations, align station coordinates,
convert units, aggregate timestamps, impute gaps, or infer causality.
For sources with per-location daily time zones, join separately by
known time-zone groups. Confirm day boundaries in source metadata:
matching date strings alone do not ensure matching time intervals.
Use \code{alignment = "date_label"} only if a descriptive comparison
by label is intentionally desired.}
\value{A data frame in original activity row order (all activity rows
retained), with \code{weather_id}, \code{weather_mapped},
\code{weather_reported}, \code{weather_complete} (record exists and
all requested values present), and one \code{wx_} prefixed column per
requested variable. Existing activity reporting flags are untouched.
Unmatched or unavailable weather values remain NA, not zero. Source,
units, time-zone convention, mapping, retrieval of the local input and
a local CSV checksum when applicable are recorded in the
\code{pw_weather_provenance} attribute.}
\examples{
db <- pw_open(pw_demo())
x <- pw_panel(db, "Demo Bay", "2024-02-01", "2024-02-03",
              metrics = "portcalls")
w <- data.frame(weather_id = "fictional_station",
                date = as.Date(c("2024-02-01", "2024-02-03")),
                wind_ms = c(5, 15))
m <- data.frame(portid = "port90001", weather_id = "fictional_station")
z <- pw_weather(x, w, "wind_ms", c(wind_ms = "m/s"),
                "Synthetic daily maximum gust", weather_tz = "UTC", port_tz = "UTC",
                mapping = m)
z
# Illustrative threshold; not a validated storm warning.
z$high_wind <- z$wx_wind_ms >= 12
z
attr(z, "pw_weather_provenance")
}
