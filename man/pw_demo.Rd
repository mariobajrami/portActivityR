\name{pw_demo}
\alias{pw_demo}
\alias{pw_examples}
\title{Try the Package Offline Using Fictional Data}
\usage{
pw_demo()
pw_examples(section = c("quickstart", "lake", "weather", "anomalies", "all"))
}
\arguments{\item{section}{Example topic. Use all to return paths for all four scripts.}}
\description{Create a small deterministic synthetic data set of fictional
ports and activity, or get the installed path of a runnable example script.}
\details{All ports, identifiers and values are fictional. One missing day and
one missing metric are included intentionally. No third-party data or
network calls are involved. The example script demonstrates import,
filtering, aggregate totals, missing data, plots and snapshots.}
\value{\code{pw_demo()} returns a daily data frame.
\code{pw_examples()} returns the installed R script path, or a vector of paths for all topics.}
\examples{
db <- pw_open(pw_demo())
pw_find(db)
pw_examples(section = c("quickstart", "lake", "weather", "anomalies", "all"))
}
