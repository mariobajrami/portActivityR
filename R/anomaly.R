# A retrospective, trailing baseline, not a causal model. In particular,
# the historical snapshot may itself contain later source revisions.
pw_anomalies <- function(db, ports = NULL, start = NULL, end = NULL,
                         country = NULL, metric = "portcalls",
                         window = 30L, min_valid = NULL,
                         probs = c(0.05, 0.95), max_rows = 1000000L) {
  whole_days <- function(x) is.numeric(x) && length(x)==1L &&
    !is.na(x) && is.finite(x) && x==floor(x) && x>=2 &&
    x<=.Machine$integer.max
  if (!whole_days(window))
    stop("window must be an integer of at least two calendar days.",call.=FALSE)
  window <- as.integer(window)
  if (is.null(min_valid)) min_valid <- window
  if (!whole_days(min_valid) || min_valid>window)
    stop("min_valid must be an integer between two and window.",call.=FALSE)
  min_valid <- as.integer(min_valid)
  if (!is.numeric(probs) || length(probs)!=2L || anyNA(probs) ||
      any(!is.finite(probs)) || probs[1L]<0 || probs[1L]>=0.5 ||
      probs[2L]<=0.5 || probs[2L]>1)
    stop("probs must have lower and upper probabilities around 0.5.",call.=FALSE)
  if (!is.character(metric) || length(metric)!=1L || is.na(metric))
    stop("metric must be one documented numeric activity field.",call.=FALSE)

  lake <- inherits(db,"pw_lake")
  if(lake).pw_lake_assert(db)else db <- pw_open(db)
  metric <- .pw_metrics(db,metric)
  d <- .pw_range(if (is.null(start)) db$start else start,
                 if (is.null(end)) db$end else end)
  ids <- .pw_resolve(db, ports, country)
  n_out_days <- as.double(d[2]-d[1])+1
  # The limit includes the pre-start lookback as well as requested dates.
  full_days <- n_out_days + window
  .pw_grid_limit(full_days*length(ids),max_rows)
  if (!length(ids)) {
    out <- data.frame(portid=character(),date=as.Date(character()),
                      metric=character(),reported=logical(),actual=numeric(),
                      baseline_start=as.Date(character()),baseline_end=as.Date(character()),
                      baseline_expected_days=integer(),baseline_reported_days=integer(),
                      baseline_valid_days=integer(),baseline_coverage=numeric(),
                      baseline_complete=logical(),baseline_median=numeric(),
                      lower=numeric(),upper=numeric(),zero_band=logical(),
                      difference=numeric(),pct_difference=numeric(),
                      anomaly=logical(),status=character())
    attr(out,"pw_provenance") <- if(lake)db$manifest$provenance else attr(db$data,"pw_provenance")
    return(out)
  }
  if (full_days>.Machine$integer.max)
    stop("Requested time span is too large.",call.=FALSE)

  panel <- pw_panel(db,ports=ids,start=d[1]-window,end=d[2],
                    metrics=metric,max_rows=max_rows)
  days <- as.integer(full_days)
  # If the source itself is a dense panel, honour its explicit reporting
  # flags as well as missing calendar rows. Do not turn placeholders into
  # source observations just because the user passes pw_panel() output.
  if ("reported" %in% (if(lake)db$fields else names(db$data))) {
    raw <- pw_select(db,ports=ids,start=d[1]-window,end=d[2],
                     fields=c(metric,"reported"))
    if (!is.logical(raw$reported) || anyNA(raw$reported) ||
        any(!raw$reported & !is.na(raw[[metric]])))
      stop("reported flags must be TRUE/FALSE; unreported metrics must be NA.",
           call.=FALSE)
    pos <- (match(raw$portid,ids)-1)*as.double(days) +
           as.integer(raw$date-(d[1]-window))+1L
    panel$reported[pos] <- raw$reported
  }
  requested <- seq.int(window+1L,days)
  outputs <- lapply(seq_along(ids),function(i) {
    offset <- (i-1L)*as.double(days)
    p <- panel[offset+seq_len(days),,drop=FALSE]
    good <- is.finite(p[[metric]]) & p$reported
    # Counts computed from cumulative sums; only requested dates can be scored.
    n_reported <- c(0,cumsum(p$reported))
    n_valid <- c(0,cumsum(good))
    reported <- n_reported[requested]-n_reported[requested-window]
    valid <- n_valid[requested]-n_valid[requested-window]
    qmat <- matrix(NA_real_,nrow=length(requested),ncol=3L)
    for (j in which(valid>=min_valid)) {
      t <- requested[j]
      ii <- seq.int(t-window,t-1L)
      h <- p[[metric]][ii[good[ii]]]
      qmat[j,] <- stats::quantile(h,probs=c(probs[1L],0.5,probs[2L]),
                                 type=7,names=FALSE)
    }
    actual <- p[[metric]][requested]
    r <- p$reported[requested]
    usable <- r & is.finite(actual) & valid>=min_valid
    flag <- rep(NA,length(requested))
    flag[usable] <- actual[usable]<qmat[usable,1L] |
                    actual[usable]>qmat[usable,3L]
    status <- rep("insufficient_history",length(requested))
    status[!r] <- "unreported"
    status[r & !is.finite(actual)] <- "missing_value"
    status[usable] <- "within_band"
    status[usable & actual<qmat[,1L]] <- "below_band"
    status[usable & actual>qmat[,3L]] <- "above_band"
    # Difference and percent change are only defined for usable comparisons.
    # An empirical band can collapse to zero width; no division by this width.
    diff <- rep(NA_real_,length(requested))
    diff[usable] <- actual[usable]-qmat[usable,2L]
    pct <- rep(NA_real_,length(requested))
    denom <- usable & qmat[,2L]>0
    pct[denom] <- 100*diff[denom]/qmat[denom,2L]
    dates <- p$date[requested]
    data.frame(portid=rep(ids[i],length(requested)),date=dates,
               metric=rep(metric,length(requested)),reported=r,actual=actual,
               baseline_start=dates-window,baseline_end=dates-1,
               baseline_expected_days=window,baseline_reported_days=as.integer(reported),
               baseline_valid_days=as.integer(valid),baseline_coverage=valid/window,
               baseline_complete=valid==window,baseline_median=qmat[,2L],
               lower=qmat[,1L],upper=qmat[,3L],zero_band=qmat[,1L]==qmat[,3L],
               difference=diff,pct_difference=pct,anomaly=flag,status=status,
               stringsAsFactors=FALSE)
  })
  out <- do.call(rbind,outputs)
  rownames(out) <- NULL
  attr(out,"pw_provenance") <- if(lake)db$manifest$provenance else attr(db$data,"pw_provenance")
  out
}
