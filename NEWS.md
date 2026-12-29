# portActivityR 0.3.0

- Optional DuckDB/Parquet archive with direct local CSV ingestion,
  immutable snapshots, checksums, projection and on-disk aggregation.
- Weather integration using explicit identifier mapping, daily conventions,
  units, reporting flags and provenance. Unknown day boundaries cannot
  silently pass a strict join.
- Descriptive trailing-calendar anomaly flags with robust median and quantiles,
  coverage diagnostics and no future rows in the baseline.
- Existing find/select/panel/summarise interface works with an open archive.
- New specialist offline examples and parity checks across backends.

# portActivityR 0.2.0

- Reusable in-memory indices, CSV projection, explicit date formats.
- Dense daily panels, strict complete-calendar multi-metric summaries.
- Grid-size guard, compressed snapshots, 22 reproducible offline examples.

# portActivityR 0.1.0

- Initial independent development candidate.
- Local CSV validation, filtering, provenance, coverage and compressed snapshots.
- Explicit bounded network requests for port and chokepoint data.
