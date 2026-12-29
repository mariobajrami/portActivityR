# The package deals with daily activity estimates, not individual vessel
# movements, berth schedules, passengers or observed customs trade.
.pw_base <- "https://services9.arcgis.com/weJ1QsnbMYJlCHdG/arcgis/rest/services"
.pw_terms <- "https://www.imf.org/en/about/copyright-and-terms"
.pw_source <- "https://portwatch.imf.org/"
.pw_services <- c(ports = "Daily_Ports_Data", chokepoints = "Daily_Chokepoints_Data",
                  catalogue = "PortWatch_ports_database")
.pw_ports_fields <- c("date", "year", "month", "day", "portid", "portname",
 "country", "ISO3", "portcalls_container", "portcalls_dry_bulk",
 "portcalls_general_cargo", "portcalls_roro", "portcalls_tanker",
 "portcalls_cargo", "portcalls", "import_container", "import_dry_bulk",
 "import_general_cargo", "import_roro", "import_tanker", "import_cargo",
 "import", "export_container", "export_dry_bulk", "export_general_cargo",
 "export_roro", "export_tanker", "export_cargo", "export", "ObjectId")
.pw_choke_fields <- c("date", "year", "month", "day", "portid", "portname",
 "n_container", "n_dry_bulk", "n_general_cargo", "n_roro", "n_tanker",
 "n_cargo", "n_total", "capacity_container", "capacity_dry_bulk",
 "capacity_general_cargo", "capacity_roro", "capacity_tanker",
 "capacity_cargo", "capacity", "ObjectId")

.pw_dates <- function(x) {
  if (inherits(x, "Date")) return(x)
  if (inherits(x, "POSIXt")) return(as.Date(x, tz = "UTC"))
  if (is.numeric(x)) {
    if (any(!is.na(x) & (abs(x) < 1e11 | abs(x) > 1e15)))
      stop("Numeric dates must be ArcGIS epoch milliseconds.", call. = FALSE)
    return(as.Date(as.POSIXct(x/1000, origin = "1970-01-01", tz = "UTC")))
  }
  x <- trimws(as.character(x))
  # Accept ISO dates or ISO timestamps only; slash dates are ambiguous.
  good <- is.na(x) | grepl("^\\d{4}-\\d{2}-\\d{2}($|[ T])", x)
  if (any(!good)) stop("Use ISO dates (YYYY-MM-DD) or ArcGIS milliseconds.", call. = FALSE)
  as.Date(substr(x, 1, 10), format = "%Y-%m-%d")
}
.pw_range <- function(start, end) {
  a <- .pw_dates(start); b <- .pw_dates(end)
  if (length(a) != 1L || length(b) != 1L || is.na(a) || is.na(b) || a > b)
    stop("Supply valid scalar start/end dates in chronological order.", call. = FALSE)
  c(a, b)
}
.pw_ids <- function(ids, allow_empty = FALSE) {
  ids <- unique(trimws(as.character(ids)))
  if ((!allow_empty && !length(ids)) || anyNA(ids) ||
      any(!nzchar(ids)) || any(!grepl("^(port|chokepoint)[0-9]+$", ids, ignore.case = TRUE)))
    stop("Use exact PortWatch identifiers, e.g. port1114 or chokepoint1.", call. = FALSE)
  tolower(ids)
}
.pw_data <- function(x) {
  if (!is.data.frame(x)) stop("Expected a data frame.", call. = FALSE)
  orig <- attributes(x)
  names(x) <- gsub("[^a-z0-9_]", "_", tolower(trimws(names(x))))
  if (anyDuplicated(names(x))) stop("Duplicate column names after normalization.", call. = FALSE)
  if (!"portid" %in% names(x)) stop("Missing portid field.", call. = FALSE)
  if (!"date" %in% names(x)) {
    if (!all(c("year", "month", "day") %in% names(x))) stop("Missing date field.", call. = FALSE)
    x$date <- sprintf("%04d-%02d-%02d", as.integer(x$year), as.integer(x$month), as.integer(x$day))
  }
  x$date <- .pw_dates(x$date)
  if (anyNA(x$date)) stop("Invalid or missing dates.", call. = FALSE)
  if (anyNA(x$portid) || any(!nzchar(trimws(as.character(x$portid)))))
    stop("Missing or empty portid.", call. = FALSE)
  x$portid <- tolower(trimws(as.character(x$portid)))
  if (any(!grepl("^(port|chokepoint)[0-9]+$", unique(x$portid))))
    stop("Unrecognized identifier format.", call. = FALSE)
  if (all(c("year", "month", "day") %in% names(x))) {
    dt <- as.POSIXlt(x$date,tz="UTC")
    yr <- suppressWarnings(as.numeric(as.character(x$year)))
    mo <- suppressWarnings(as.numeric(as.character(x$month)))
    dy <- suppressWarnings(as.numeric(as.character(x$day)))
    if (anyNA(yr) || anyNA(mo) || anyNA(dy) ||
        any(yr != dt$year+1900L | mo != dt$mon+1L | dy != dt$mday))
      stop("date and year/month/day disagree.", call. = FALSE)
  }
  # Radix-sort scalar keys and check adjacent pairs. Avoid materializing
  # millions of row-lists for duplicated.data.frame().
  ord <- order(x$portid,x$date,method="radix")
  if (!identical(ord,seq_len(nrow(x)))) x <- x[ord,,drop=FALSE]
  n <- nrow(x)
  if (n>1L && any(x$portid[-n] == x$portid[-1L] &
                  x$date[-n] == x$date[-1L]))
    stop("Duplicate portid/date keys; resolve the underlying records before analysis.", call. = FALSE)
  # Convert only documented activity fields. Preserve missing data as NA.
  nms <- intersect(names(x), tolower(c(.pw_ports_fields[9:29], .pw_choke_fields[7:20])))
  for (n in nms) {
    val <- x[[n]]
    if (!is.numeric(val)) {
      raw <- trimws(as.character(val))
      missing <- is.na(raw) | raw %in% c("", "NA", "N/A", "NULL")
      num <- suppressWarnings(as.numeric(raw))
      if (any(is.na(num) & !missing))
        stop(sprintf("Non-numeric value in %s.", n), call. = FALSE)
      num[missing] <- NA_real_
      val <- num
    }
    if (any(is.infinite(val) | (!is.na(val) & val < 0)))
      stop(sprintf("Invalid negative or infinite value in %s.", n), call. = FALSE)
    if (grepl("^(portcalls|n_)", n) && any(!is.na(val) & val != floor(val)))
      stop(sprintf("Non-integer call count in %s.", n), call. = FALSE)
    x[[n]] <- val
  }
  if ("reported" %in% names(x)) {
    if (!is.logical(x$reported)) {
      rr <- toupper(trimws(as.character(x$reported)))
      if (anyNA(rr)||any(!rr%in%c("TRUE","FALSE")))stop("Invalid reported flag.",call.=FALSE)
      x$reported <- rr=="TRUE"
    }
    if(anyNA(x$reported))stop("Missing reported flag.",call.=FALSE)
    if(any(vapply(nms,function(k) any(!x$reported & !is.na(x[[k]])),logical(1))))
      stop("Unreported activity rows must have NA activity values.",call.=FALSE)
  }
  rownames(x) <- NULL
  attr(x, "pw_provenance") <- orig$pw_provenance
  attr(x, "pw_weather_provenance") <- orig$pw_weather_provenance
  x
}
pw_validate <- function(x) .pw_data(x)

pw_read <- function(file, fields = NULL, date_format = NULL) {
  if (!is.character(file) || length(file) != 1L || is.na(file) || !file.exists(file) ||
      dir.exists(file)) stop("Supply an existing local CSV file.", call. = FALSE)
  classes <- NA_character_
  if (!is.null(fields)) {
    if (!is.character(fields) || !length(fields) || anyNA(fields))
      stop("fields must contain CSV column names.", call. = FALSE)
    header <- utils::read.csv(file, nrows = 0L, check.names = FALSE,
                             stringsAsFactors = FALSE, fileEncoding = "UTF-8-BOM")
    nms <- gsub("[^a-z0-9_]", "_", tolower(trimws(names(header))))
    if (anyDuplicated(nms)) stop("Duplicate CSV column names.", call. = FALSE)
    if (!all(tolower(fields) %in% nms)) stop("Requested field missing in CSV.", call. = FALSE)
    keep <- nms %in% unique(c("date","portid","portname","country","iso3","year","month","day","reported",
                             tolower(fields)))
    classes <- ifelse(keep, NA_character_, "NULL")
  }
  x <- utils::read.csv(file, check.names = FALSE, stringsAsFactors = FALSE,
                       na.strings = c("", "NA", "N/A", "NULL"), fileEncoding = "UTF-8-BOM",
                       colClasses = classes)
  if (!is.null(date_format)) {
    if (!is.character(date_format) || length(date_format)!=1L || is.na(date_format))
      stop("date_format must be a single format string.", call.=FALSE)
    date_col <- which(tolower(trimws(names(x)))=="date")
    if (length(date_col)!=1L) stop("Explicit date_format requires one date column.",call.=FALSE)
    x[[date_col]] <- as.Date(as.character(x[[date_col]]),format=date_format)
  }
  x <- pw_validate(x)
  attr(x, "pw_provenance") <- list(source = .pw_source, terms = .pw_terms,
    kind = "local CSV; origin asserted by user", file = basename(file), fields = fields,
    md5 = unname(tools::md5sum(file)), imported_utc = format(Sys.time(), tz = "UTC", usetz = TRUE))
  x
}

.pw_json <- function(url, parameters) {
  parts <- paste0(names(parameters), "=", vapply(parameters, function(x)
    utils::URLencode(as.character(x), reserved = TRUE), character(1)))
  target <- paste0(url, "?", paste(parts, collapse = "&"))
  f <- tempfile(fileext = ".json")
  on.exit(unlink(f), add = TRUE)
  # Single request only. Respect server refusal; no retry or backfill loop.
  old_timeout <- getOption("timeout")
  options(timeout = max(1L, min(30L, old_timeout)))
  on.exit(options(timeout = old_timeout), add = TRUE)
  status <- tryCatch(utils::download.file(target, destfile = f, quiet = TRUE,
                    mode = "wb", method = "libcurl"), error = function(e)
                     stop("PortWatch request failed: ", conditionMessage(e),
                          ". No automatic retry.", call. = FALSE))
  if (!identical(as.integer(status), 0L))
    stop("PortWatch download failed; no automatic retry.", call. = FALSE)
  ans <- tryCatch(jsonlite::fromJSON(f, simplifyVector = FALSE),
                  error = function(e) stop("Invalid response from PortWatch.", call. = FALSE))
  if (!is.null(ans$error)) {
    details <- paste(c(ans$error$message, unlist(ans$error$details)), collapse = " ")
    stop("PortWatch API error ", ans$error$code, ": ", details,
         ". Respect the provider's limit; no automatic retry.", call. = FALSE)
  }
  if (isTRUE(ans$exceededTransferLimit))
    stop("PortWatch reports truncated results. Use a smaller permitted query or a local export.", call. = FALSE)
  if (is.null(ans$features) || !is.list(ans$features))
    stop("Unexpected response: missing features.", call. = FALSE)
  ans
}

.pw_rows <- function(ans, fields) {
  if (length(ans$features) == 0L) {
    out <- as.data.frame(setNames(rep(list(character()), length(fields)), fields))
    return(out)
  }
  records <- lapply(ans$features, function(f) {
    if (!is.list(f$attributes)) stop("Feature is missing attributes.", call. = FALSE)
    f$attributes
  })
  keys <- unique(unlist(lapply(records, names), use.names = FALSE))
  if (!all(tolower(fields) %in% tolower(keys))) stop("Requested fields missing in response.", call. = FALSE)
  rows <- lapply(records, function(r) {
    names(r) <- tolower(names(r))
    vals <- lapply(tolower(fields), function(k) {
      if (!k %in% names(r)) stop("A response record is missing a requested field.", call. = FALSE)
      v <- r[[k]]
      if (is.null(v)) return(NA)
      if (!is.atomic(v) || length(v) != 1L) stop("Non-scalar API field.", call. = FALSE)
      v
    })
    setNames(as.data.frame(vals, stringsAsFactors = FALSE), tolower(fields))
  })
  do.call(rbind, rows)
}

.pw_query <- function(dataset, where, fields, limit, order_by) {
  url <- paste0(.pw_base, "/", .pw_services[[dataset]], "/FeatureServer/0/query")
  ans <- .pw_json(url, list(where = where, outFields = paste(fields, collapse = ","),
                           returnGeometry = "false", resultRecordCount = as.character(limit),
                           orderByFields = order_by, f = "json"))
  x <- .pw_rows(ans, fields)
  if (nrow(x) > limit) stop("Provider returned more rows than permitted.", call. = FALSE)
  attr(x, "pw_provenance") <- list(source = .pw_source, terms = .pw_terms,
    service = url, where = where, fields = fields, retrieved_utc = format(Sys.time(), tz = "UTC", usetz = TRUE))
  x
}

pw_fetch <- function(ids, start, end, dataset = c("ports","chokepoints"),
                     fields = NULL) {
  dataset <- match.arg(dataset)
  ids <- .pw_ids(ids)
  dates <- .pw_range(start, end)
  expected <- (as.integer(dates[2] - dates[1]) + 1L) * length(ids)
  if (as.integer(dates[2] - dates[1]) >= 31L || length(ids) > 5L)
    stop("Live requests are limited to 31 days and five IDs. Use pw_read() for authorized larger exports.", call. = FALSE)
  if (any(!startsWith(ids, if (dataset == "ports") "port" else "chokepoint")))
    stop("Identifier does not match the dataset.", call. = FALSE)
  allowed <- if (dataset == "ports") .pw_ports_fields else .pw_choke_fields
  if (is.null(fields)) fields <- if (dataset == "ports")
    c("date","portid","portname","ISO3","portcalls","import","export") else
    c("date","portid","portname","n_total","n_cargo","capacity")
  if (!is.character(fields) || anyNA(fields) || !all(tolower(fields) %in% tolower(allowed)))
    stop("Unknown field for this dataset.", call. = FALSE)
  fields <- allowed[match(unique(c("date","portid",tolower(fields))), tolower(allowed))]
  where <- sprintf("portid IN (%s) AND date >= DATE '%s' AND date <= DATE '%s'",
      paste0("'", ids, "'", collapse = ","), dates[1], dates[2])
  x <- pw_validate(.pw_query(dataset, where, fields, expected + 1L, "date ASC,ObjectId ASC"))
  if (any(!x$portid %in% ids) || any(x$date < dates[1] | x$date > dates[2]))
    stop("Server response contains rows outside the requested selection.", call. = FALSE)
  if (nrow(x) > expected) stop("More daily keys than expected.", call. = FALSE)
  x
}

pw_ports <- function(iso3, name = NULL) {
  if (!is.character(iso3) || length(iso3) != 1L || is.na(iso3) ||
      !grepl("^[A-Za-z]{3}$", iso3)) stop("Supply a three-letter ISO country code.", call. = FALSE)
  where <- paste0("ISO3 = '", toupper(iso3), "'")
  if (!is.null(name)) {
    if (!is.character(name) || length(name) != 1L || is.na(name) ||
        !nzchar(trimws(name)) || nchar(name) > 80L || grepl("[[:cntrl:]]", name))
      stop("Supply a single valid port name.", call. = FALSE)
    where <- paste0(where, " AND portname = '", gsub("'", "''", trimws(name), fixed = TRUE), "'")
  }
  x <- .pw_query("catalogue", where, c("portid","portname","ISO3","country","LOCODE","lat","lon"),
                 100L, "portid ASC")
  if (nrow(x) >= 100L) stop("Catalogue result may be incomplete; specify a port name.", call. = FALSE)
  x
}

pw_filter <- function(x, ids = NULL, start = NULL, end = NULL) {
  x <- pw_validate(x)
  keep <- rep(TRUE, nrow(x))
  if (!is.null(ids)) keep <- keep & x$portid %in% .pw_ids(ids)
  if (!is.null(start) || !is.null(end)) {
    if (is.null(start) || is.null(end)) stop("Supply both start and end.", call. = FALSE)
    d <- .pw_range(start, end)
    keep <- keep & x$date >= d[1] & x$date <= d[2]
  }
  y <- x[keep, , drop = FALSE]
  attr(y,"pw_provenance") <- attr(x,"pw_provenance")
  rownames(y) <- NULL
  y
}

pw_coverage <- function(x, start, end, ids = NULL, metric = NULL) {
  x <- pw_validate(x)
  d <- .pw_range(start,end)
  if (is.null(ids)) ids <- sort(unique(x$portid)) else ids <- .pw_ids(ids)
  if (!length(ids)) stop("Supply identifiers when the data are empty.", call. = FALSE)
  if (!is.null(metric) && (!is.character(metric) || length(metric) != 1L || is.na(metric) ||
                           !metric %in% names(x) || !is.numeric(x[[metric]])))
    stop("metric must name a numeric field in x.", call. = FALSE)
  x <- x[x$date >= d[1] & x$date <= d[2] & x$portid %in% ids, , drop = FALSE]
  expected <- as.integer(d[2]-d[1])+1L
  if("reported"%in%names(x))x<-x[x$reported,,drop=FALSE]
  observed <- tabulate(match(x$portid,ids), nbins=length(ids))
  valid <- if (is.null(metric)) observed else
    tabulate(match(x$portid[is.finite(x[[metric]])],ids), nbins=length(ids))
  data.frame(portid = ids, start = rep(d[1],length(ids)), end = rep(d[2],length(ids)),
             expected_days = expected, reported_days = observed,
             missing_days = expected-observed, valid_days = valid,
             missing_value_days = observed-valid, coverage = valid/expected,
             complete = valid == expected)
}

.pw_month <- function(x) as.Date(format(x,"%Y-%m-01"))
.pw_week <- function(x) x - ((as.POSIXlt(x, tz = "UTC")$wday + 6L) %% 7L)
pw_aggregate <- function(x, metric, start, end, ids = NULL,
                         period = c("month","week")) {
  x <- pw_validate(x); period <- match.arg(period)
  d <- .pw_range(start,end)
  if (is.null(ids)) ids <- sort(unique(x$portid)) else ids <- .pw_ids(ids)
  if (!length(ids)) stop("Supply identifiers when the data are empty.", call. = FALSE)
  if (!is.character(metric) || length(metric)!=1L || is.na(metric) ||
      !metric %in% names(x) || !is.numeric(x[[metric]]) ||
      !metric %in% tolower(c(.pw_ports_fields[9:29],.pw_choke_fields[7:20])))
    stop("metric must name a documented numeric activity field.", call. = FALSE)
  start_fun <- if (period == "month") .pw_month else .pw_week
  step <- if (period == "month") "month" else "week"
  periods <- seq(start_fun(d[1]), start_fun(d[2]), by = step)
  next_start <- seq(periods[1], by = step, length.out = length(periods)+1L)[-1L]
  x <- x[x$portid %in% ids & x$date >= d[1] & x$date <= d[2],,drop=FALSE]
  if("reported"%in%names(x))x<-x[x$reported,,drop=FALSE]
  grp <- paste(x$portid, start_fun(x$date), sep = "|")
  split_v <- split(x[[metric]], grp)
  out <- expand.grid(portid = ids, period_index = seq_along(periods), stringsAsFactors = FALSE)
  out$period_start <- periods[out$period_index]
  out$period_end <- next_start[out$period_index]-1L
  out$expected_days <- as.integer(out$period_end-out$period_start)+1L
  key <- paste(out$portid, out$period_start, sep="|")
  vals <- split_v[key]; out$reported_days <- lengths(vals)
  out$valid_days <- vapply(vals, function(v) sum(is.finite(v)), integer(1))
  out$observed_sum <- vapply(vals, function(v) if(any(is.finite(v))) sum(v[is.finite(v)]) else NA_real_, numeric(1))
  out$complete <- out$period_start >= d[1] & out$period_end <= d[2] &
                    out$valid_days == out$expected_days
  out$total <- ifelse(out$complete,out$observed_sum,NA_real_)
  out$coverage <- out$valid_days/out$expected_days
  out$period_index <- NULL
  out$metric <- metric
  attr(out,"pw_provenance") <- attr(x,"pw_provenance")
  out
}

pw_save <- function(x, file) {
  if (inherits(x, "pw_index")) x <- x$data
  x <- pw_validate(x)
  if (!is.character(file) || length(file)!=1L || is.na(file) || file.exists(file) ||
      !dir.exists(dirname(file))) stop("Supply a new snapshot path in an existing directory.", call.=FALSE)
  tmp <- tempfile(tmpdir=dirname(file))
  on.exit(unlink(tmp),add=TRUE)
  saveRDS(list(format="portActivityR/1",saved_utc=format(Sys.time(),tz="UTC",usetz=TRUE),
               data=x),tmp,compress="xz")
  if (file.exists(file) || !file.rename(tmp,file)) stop("Cannot install snapshot; no overwrite.",call.=FALSE)
  invisible(file)
}
pw_load <- function(file) {
  obj <- readRDS(file)
  if (!is.list(obj) || !identical(obj$format,"portActivityR/1"))
    stop("Not a portActivityR snapshot.", call.=FALSE)
  pw_validate(obj$data)
}
