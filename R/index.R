# The index owns a normalized, sorted data frame plus one range per port.
# It is locked to prevent accidental invalidation by direct replacement.
# For repeated local queries no full-table validation or scanning is needed.
pw_open <- function(source, fields = NULL, date_format = NULL) {
  if ((!is.null(fields) || !is.null(date_format)) &&
      (!is.character(source) || length(source)!=1L || is.na(source) ||
       grepl("\\.rds$",source,ignore.case=TRUE)))
    stop("fields and date_format apply only to CSV file imports.",call.=FALSE)
  if (inherits(source, "pw_index")) return(source)
  if (is.character(source) && length(source) == 1L && !is.na(source)) {
    x <- if (grepl("\\.rds$", source, ignore.case = TRUE)) pw_load(source) else pw_read(source, fields=fields,date_format=date_format)
  } else x <- pw_validate(source)
  n <- nrow(x)
  if (!n) stop("Cannot index an empty data set.", call. = FALSE)
  runs <- rle(x$portid)
  last <- cumsum(runs$lengths)
  first <- last - runs$lengths + 1L
  cols <- intersect(c("portid","portname","iso3","country"), names(x))
  # Most metadata remain constant inside each port's daily run. First
  # discard adjacent duplicates, then unique() only the remaining rows.
  # Retain changes in identifiers, names, country labels and missingness.
  different <- rep(FALSE, max(0L,n-1L))
  if (n>1L) for (col in cols) {
    a <- x[[col]][-n]; b <- x[[col]][-1L]
    same <- (is.na(a)&is.na(b)) | (!is.na(a)&!is.na(b)&a==b)
    different <- different | !same
  }
  catalogue <- unique(x[c(TRUE,different),cols,drop=FALSE])
  rownames(catalogue) <- NULL
  db <- new.env(parent = emptyenv())
  db$data <- x
  db$ids <- runs$values
  db$first <- first
  db$last <- last
  db$days <- as.numeric(x$date)
  db$catalogue <- catalogue
  db$start <- min(x$date); db$end <- max(x$date)
  class(db) <- "pw_index"
  lockEnvironment(db, bindings = TRUE)
  db
}

print.pw_index <- function(x, ...) {
  cat("portActivityR local index\n")
  cat(format(nrow(x$data), big.mark = ","), "daily rows;",
      length(x$ids), "identifiers\n")
  cat("Dates:", format(x$start), "to", format(x$end), "\n")
  cat("Use pw_find(), pw_select(), pw_panel() or pw_summarise().\n")
  invisible(x)
}

.pw_text <- function(x) tolower(trimws(as.character(x)))

pw_find <- function(db, query = NULL, country = NULL, exact = FALSE) {
  if(inherits(db,"pw_lake")) .pw_lake_assert(db) else db <- pw_open(db)
  a <- db$catalogue
  keep <- rep(TRUE, nrow(a))
  if (!is.null(country)) {
    if (!"iso3" %in% names(a)) stop("Country filter requires ISO3 in source data.", call. = FALSE)
    if (!length(country) || anyNA(country) || any(!grepl("^[A-Za-z]{3}$", country)))
      stop("country must contain ISO3 country codes.", call. = FALSE)
    keep <- keep & toupper(a$iso3) %in% toupper(country)
  }
  if (!is.logical(exact) || length(exact) != 1L || is.na(exact))
    stop("exact must be TRUE or FALSE.", call. = FALSE)
  if (!is.null(query)) {
    if (!is.character(query) || length(query) != 1L || is.na(query) || !nzchar(trimws(query)))
      stop("query must be one non-empty string.", call. = FALSE)
    q <- .pw_text(query)
    matches <- function(v) {
      v <- .pw_text(v)
      !is.na(v) & if (exact) v == q else grepl(q, v, fixed = TRUE)
    }
    hit <- matches(a$portid)
    if ("portname" %in% names(a)) hit <- hit | matches(a$portname)
    keep <- keep & hit
  }
  a[keep, , drop = FALSE]
}

.pw_resolve <- function(db, ports, country) {
  a <- pw_find(db, country = country)
  if (is.null(ports)) return(unique(a$portid))
  if (!is.character(ports) || !length(ports) || anyNA(ports) ||
      any(!nzchar(trimws(ports)))) stop("ports must contain names or identifiers.", call. = FALSE)
  out <- vapply(ports, function(p) {
    q <- .pw_text(p)
    matched_id <- unique(a$portid[.pw_text(a$portid) == q])
    # Exact canonical ID takes priority over a name.
    hit <- if (length(matched_id)) matched_id else {
      if (!"portname" %in% names(a)) character() else
        unique(a$portid[!is.na(a$portname) & .pw_text(a$portname) == q])
    }
    if (!length(hit)) stop("Port not found: ", p, ". Use pw_find() or an exact ID.", call. = FALSE)
    if (length(hit) > 1L)
      stop("Ambiguous port name: ", p, ". Use a country filter or exact ID: ",
           paste(hit, collapse = ", "), call. = FALSE)
    hit
  }, character(1), USE.NAMES = FALSE)
  unique(out)
}

.pw_index_rows <- function(db, ids, d) {
  if (!length(ids)) return(integer())
  pos <- match(ids,db$ids)
  if (anyNA(pos)) stop("Identifier not in local index.", call. = FALSE)
  # Binary search only each requested port's sorted day vector.
  bounds <- lapply(pos, function(i) {
    f <- db$first[i]; last <- db$last[i]; a <- db$days[f:last]
    lo <- findInterval(as.numeric(d[1])-1, a) + 1L
    hi <- findInterval(as.numeric(d[2]), a)
    if (lo > hi) integer() else seq.int(f+lo-1L, f+hi-1L)
  })
  unlist(bounds, use.names = FALSE)
}

pw_select <- function(db, ports = NULL, start = NULL, end = NULL,
                      country = NULL, fields = NULL) {
  if(inherits(db,"pw_lake")) return(pw_lake_select(db,ports,start,end,country,fields))
  db <- pw_open(db)
  d <- .pw_range(if (is.null(start)) db$start else start,
                 if (is.null(end)) db$end else end)
  ids <- .pw_resolve(db, ports, country)
  i <- .pw_index_rows(db, ids, d)
  cols <- if (is.null(fields)) names(db$data) else {
    if (!is.character(fields) || anyNA(fields) ||
        !all(tolower(fields) %in% names(db$data))) stop("Unknown field in local index.", call. = FALSE)
    unique(c("date","portid",intersect("reported",names(db$data)),tolower(fields)))
  }
  out <- db$data[i, cols, drop = FALSE]
  rownames(out) <- NULL
  attr(out,"pw_provenance") <- attr(db$data,"pw_provenance")
  out
}

.pw_metrics <- function(db, metrics) {
  cols <- if(inherits(db,"pw_lake"))db$fields else names(db$data)
  if (is.null(metrics)) metrics <- intersect(cols,
                                        tolower(c(.pw_ports_fields[9:29],.pw_choke_fields[7:20])))
  if (!is.character(metrics) || !length(metrics) || anyNA(metrics) ||
      !all(tolower(metrics) %in% cols)) stop("Select activity metric names.", call. = FALSE)
  metrics <- unique(tolower(metrics))
  allowed <- tolower(c(.pw_ports_fields[9:29],.pw_choke_fields[7:20]))
  if (!all(metrics %in% allowed) || (!inherits(db,"pw_lake") && !all(vapply(db$data[metrics],is.numeric,logical(1)))))
    stop("Metrics must be documented numeric activity fields.", call. = FALSE)
  metrics
}

.pw_grid_limit <- function(n, max_rows) {
  if (!is.numeric(max_rows) || length(max_rows)!=1L || is.na(max_rows) ||
      !is.finite(max_rows) || max_rows < 1 || max_rows != floor(max_rows))
    stop("max_rows must be a positive whole number.", call.=FALSE)
  if (!is.finite(n) || n > max_rows)
    stop("Requested grid exceeds max_rows; narrow the dates or identifiers.", call.=FALSE)
}

pw_panel <- function(db, ports = NULL, start = NULL, end = NULL,
                     country = NULL, metrics = NULL, max_rows = 1000000L) {
  lake <- inherits(db,"pw_lake")
  if(lake) .pw_lake_assert(db) else db <- pw_open(db)
  d <- .pw_range(if (is.null(start)) db$start else start, if (is.null(end)) db$end else end)
  ids <- .pw_resolve(db, ports, country)
  metrics <- .pw_metrics(db, metrics)
  count <- as.double(as.integer(d[2]-d[1])+1L) * length(ids)
  .pw_grid_limit(count, max_rows)
  days <- seq(d[1],d[2],by="day")
  grid <- data.frame(portid = rep(ids, each=length(days)), date = rep(days,times=length(ids)))
  if(lake) {
    v <- pw_lake_select(db,ports=if(length(ids))ids else NULL,start=d[1],end=d[2],
                        country=country,fields=metrics,max_rows=max_rows)
  } else {
    i <- .pw_index_rows(db,ids,d)
    v <- db$data[i,unique(c("portid","date",metrics,intersect("reported",names(db$data)))),drop=FALSE]
  }
  # Map each returned record onto the dense grid by integer coordinates.
  pos <- (match(v$portid,ids)-1)*length(days) + as.integer(v$date-d[1])+1L
  grid$reported <- FALSE
  grid$reported[pos] <- if("reported"%in%names(v))v$reported else TRUE
  for (metric in metrics) {
    grid[[metric]] <- rep(NA_real_,nrow(grid))
    grid[[metric]][pos] <- v[[metric]]
  }
  attr(grid,"pw_provenance") <- if(lake)db$manifest$provenance else attr(db$data,"pw_provenance")
  grid
}

pw_summarise <- function(db, ports = NULL, start = NULL, end = NULL,
                         country = NULL, metrics = NULL,
                         period = c("month","week","year"), max_rows = 1000000L) {
  if(inherits(db,"pw_lake")) return(pw_lake_summarise(db,ports,start,end,country,metrics,match.arg(period),max_rows))
  db <- pw_open(db); period <- match.arg(period)
  d <- .pw_range(if (is.null(start)) db$start else start, if (is.null(end)) db$end else end)
  ids <- .pw_resolve(db, ports, country)
  metrics <- .pw_metrics(db,metrics)
  start_fun <- switch(period, month = .pw_month, week = .pw_week,
                      year = function(z) as.Date(format(z,"%Y-01-01")))
  by <- switch(period, month = "month", week = "week", year = "year")
  periods <- seq(start_fun(d[1]), start_fun(d[2]), by=by)
  ends <- seq(periods[1],by=by,length.out=length(periods)+1L)[-1L]-1L
  # Guard the number of metric-period-port rows before allocation.
  .pw_grid_limit(as.double(length(ids))*length(periods)*length(metrics),max_rows)
  base <- data.frame(portid=rep(ids,each=length(periods)),
                     period_start=rep(periods,length(ids)),
                     period_end=rep(ends,length(ids)))
  n <- nrow(base)
  base$expected_days <- as.integer(base$period_end-base$period_start)+1L
  i <- .pw_index_rows(db,ids,d)
  v <- db$data[i,unique(c("portid","date",metrics,intersect("reported",names(db$data)))),drop=FALSE]
  if("reported"%in%names(v))v<-v[v$reported,,drop=FALSE]
  j <- (match(v$portid,ids)-1L)*length(periods) + match(start_fun(v$date),periods)
  base$reported_days <- tabulate(j,nbins=n)
  outputs <- lapply(metrics,function(metric) {
    val <- v[[metric]]
    good <- is.finite(val)
    valid <- tabulate(j[good],nbins=n)
    s <- numeric(n)
    if (any(good)) {
      rr <- rowsum(val[good],j[good],reorder=FALSE)
      s[as.integer(rownames(rr))] <- as.numeric(rr[,1L])
    }
    s[valid==0L] <- NA_real_
    complete <- base$period_start>=d[1] & base$period_end<=d[2] & valid==base$expected_days
    data.frame(base,metric=rep(metric,n),valid_days=valid,
               missing_days=base$expected_days-base$reported_days,
               missing_value_days=base$reported_days-valid,
               observed_sum=s,complete=complete,
               total=ifelse(complete,s,NA_real_),coverage=valid/base$expected_days)
  })
  out <- do.call(rbind,outputs)
  rownames(out) <- NULL
  attr(out,"pw_provenance") <- attr(db$data,"pw_provenance")
  out
}

pw_demo <- function() {
  # Deliberately fictional identifiers, names, and values.
  dates <- seq(as.Date("2024-01-01"),as.Date("2024-03-31"),by="day")
  n <- length(dates)
  x <- data.frame(portid=rep(c("port90001","port90002","port90003"),each=n),
                  portname=rep(c("Demo Bay","Demo Harbour","Demo Cove"),each=n),
                  iso3=rep(c("ITA","ITA","ESP"),each=n),
                  date=rep(dates,3L),
                  portcalls=as.integer((seq_len(3L*n)*17L)%%13L),
                  portcalls_cargo=as.integer((seq_len(3L*n)*17L)%%13L)%/%2L,
                  import=as.numeric((seq_len(3L*n)*113L)%%10000L),
                  export=as.numeric((seq_len(3L*n)*73L)%%8000L))
  x <- x[!(x$portid=="port90002"&x$date==as.Date("2024-02-11")),]
  x$import[x$portid=="port90001"&x$date==as.Date("2024-02-12")] <- NA_real_
  x <- pw_validate(x)
  attr(x,"pw_provenance") <- list(kind="entirely synthetic demo; not provider data")
  x
}

pw_examples <- function(section=c("quickstart","lake","weather","anomalies","all")) {
  section <- match.arg(section)
  items <- if(section=="all")c("quickstart","lake","weather","anomalies")else section
  vapply(items,function(k)system.file("examples",paste0(k,".R"),package="portActivityR",mustWork=TRUE),character(1),USE.NAMES=FALSE)
}
