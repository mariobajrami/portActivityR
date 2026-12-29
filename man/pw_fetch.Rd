\name{pw_fetch}
\alias{pw_fetch}
\alias{pw_ports}
\title{Request a Bounded PortWatch Selection}
\usage{
pw_fetch(ids, start, end, dataset = c("ports", "chokepoints"), fields = NULL)

pw_ports(iso3, name = NULL)
}
\arguments{
\item{ids}{Character vector of exact identifiers, such as \code{"port1114"}.
A maximum of five identifiers per request.}
\item{start,end}{Inclusive ISO dates or Date objects; maximum 31 calendar days.}
\item{dataset}{Daily port or chokepoint table.}
\item{fields}{Optional character vector of documented API fields. The date
and port identifier are always included.}
\item{iso3}{Three-letter country code.}
\item{name}{Optional exact port name to narrow the catalogue.}
}
\description{Make an explicit, bounded request to an official public ArcGIS
endpoint published by PortWatch. No background requests or retry loops.}
\details{For ports, the default fields are date, portid, portname, ISO3,
portcalls, import and export. Port-specific activity fields include
\code{portcalls_container}, \code{portcalls_dry_bulk},
\code{portcalls_general_cargo}, \code{portcalls_roro},
\code{portcalls_tanker}, \code{portcalls_cargo}, and corresponding import
and export fields. Chokepoint fields include \code{n_total}, \code{n_cargo}
and \code{capacity} and type-specific components. The measures are distinct:
chokepoint capacity is not port trade volume. Inspect provider metadata.
Column names are normalized to lower case for daily output. Coverage is
not inferred from a successful HTTP response. A service error or truncation
stops the call; no automatic retry. Use \code{pw_read()} for already
downloaded, authorized larger exports. Read the source terms before use.
The current port service is \code{Daily_Ports_Data} and legacy service
names may not be available.}
\value{A data frame with source information in the \code{pw_provenance}
attribute. A zero-row daily result means no returned observations, not zero
vessel activity. The port catalogue returns names and coordinates.}
\examples{
\dontrun{
# User-initiated network requests; respect provider terms and rate limits.
pw_ports("NLD", "Rotterdam")
x <- pw_fetch("port1114", "2025-01-01", "2025-01-03")
pw_coverage(x, "2025-01-01", "2025-01-03", "port1114", "portcalls")
}
}
