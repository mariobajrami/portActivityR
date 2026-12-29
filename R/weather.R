# Daily weather joins deliberately do not infer coordinates, nearest stations,
# time zones, daily statistics, or units. A label join is not a time conversion.
.pw_wx_scalar <- function(x, name) {
  if (!is.character(x) || length(x) != 1L || is.na(x) ||
      !nzchar(trimws(x))) stop(name, " must be a non-empty string.", call.=FALSE)
  trimws(x)
}

.pw_wx_tz <- function(x, name) {
  x <- .pw_wx_scalar(x,name)
  if (x %in% c("UTC","Etc/UTC","GMT","Etc/GMT","UCT","Etc/UCT"))
    return("UTC")
  if (x %in% c("unknown","local_solar")) return(x)
  if (!x %in% OlsonNames())
    stop(name, " must be an IANA zone, UTC, local_solar, or unknown.",call.=FALSE)
  x
}

.pw_wx_dates <- function(x, name) {
  if (inherits(x,"Date")) {
    z <- as.numeric(x)
    if (anyNA(z) || any(!is.finite(z)) || any(z!=floor(z)))
      stop("Invalid daily dates in ",name,".",call.=FALSE)
    return(x)
  }
  # Reject timestamps: their day boundary is not established by truncation.
  if (!is.character(x) && !is.factor(x))
    stop("Use Date or ISO YYYY-MM-DD values in ",name,"; aggregate timestamps first.",call.=FALSE)
  v <- trimws(as.character(x))
  if (anyNA(v) || any(!grepl("^[0-9]{4}-[0-9]{2}-[0-9]{2}$",v)))
    stop("Use daily ISO YYYY-MM-DD values in ",name,"; aggregate timestamps first.",call.=FALSE)
  d <- as.Date(v,format="%Y-%m-%d")
  if (anyNA(d) || any(format(d,"%Y-%m-%d")!=v))
    stop("Invalid daily dates in ",name,".",call.=FALSE)
  d
}

.pw_wx_ids <- function(x, name, port=FALSE) {
  if (!is.character(x) && !is.factor(x))
    stop(name, " identifiers must be character strings.",call.=FALSE)
  x <- trimws(as.character(x))
  if (anyNA(x) || any(!nzchar(x)) || any(grepl("[[:cntrl:]]", x)))
    stop("Missing, empty or invalid identifiers in ",name,".",call.=FALSE)
  if (port) {
    if (any(!grepl("^(port|chokepoint)[0-9]+$",unique(x),ignore.case=TRUE)))
      stop("Use exact canonical PortWatch identifiers in ",name,".",call.=FALSE)
    x <- tolower(x)
  }
  x
}

.pw_wx_key <- function(id,d) paste(id,as.integer(d),sep="\t")

pw_weather <- function(x, weather, variables, units, source,
                       weather_tz, port_tz="unknown", mapping=NULL,
                       alignment=c("strict","date_label"),
                       weather_kind=c("unspecified","observation","reanalysis","forecast")) {
  alignment <- match.arg(alignment)
  weather_kind <- match.arg(weather_kind)
  if (weather_kind=="forecast") warning("Daily forecast labels are not issued-time proof; preserve and verify forecast issuance separately.",call.=FALSE)
  source <- .pw_wx_scalar(source,"source")
  weather_tz <- .pw_wx_tz(weather_tz,"weather_tz")
  port_tz <- .pw_wx_tz(port_tz,"port_tz")
  mismatch <- !identical(weather_tz,port_tz) || weather_tz %in% c("unknown","local_solar") || port_tz %in% c("unknown","local_solar")
  if (mismatch && alignment=="strict")
    stop("Weather and activity day boundaries differ or are unverified (",weather_tz," vs ",port_tz,"). ",
         "Re-aggregate to matching daily intervals or explicitly request alignment='date_label' for exploratory comparison.",
         call.=FALSE)

  if (!is.data.frame(x) || !all(c("portid","date") %in% names(x)) ||
      anyDuplicated(names(x)))
    stop("x must be a daily data frame with unique column names and portid/date keys.",call.=FALSE)
  pid <- .pw_wx_ids(x$portid,"x",port=TRUE)
  pday <- .pw_wx_dates(x$date,"x")
  if (anyDuplicated(.pw_wx_key(pid,pday)))
    stop("Duplicate activity portid/date keys in x.",call.=FALSE)

  wx_input <- list(kind="user-supplied data frame")
  if (is.character(weather) && length(weather)==1L && !is.na(weather)) {
    if (!file.exists(weather) || dir.exists(weather))
      stop("Supply an existing local weather CSV, not a URL.",call.=FALSE)
    wx_input <- list(kind="local CSV",file=basename(weather),
                     md5=unname(tools::md5sum(weather)))
    # Force character columns so identifiers such as '0001' are not altered.
    weather <- utils::read.csv(weather,check.names=FALSE,colClasses="character",
                               stringsAsFactors=FALSE,na.strings=c("","NA","N/A","NULL"),
                               fileEncoding="UTF-8-BOM")
  }
  key_name <- if (is.null(mapping)) "portid" else "weather_id"
  if (!is.data.frame(weather) || anyDuplicated(names(weather)) ||
      !all(c(key_name,"date") %in% names(weather)))
    stop("weather must have unique column names and ",key_name,"/date keys.",call.=FALSE)
  if (!is.character(variables) || !length(variables) || anyNA(variables) ||
      anyDuplicated(variables) || any(!grepl("^[A-Za-z][A-Za-z0-9_]*$",variables)) ||
      !all(variables %in% names(weather)) ||
      any(variables %in% c("portid","weather_id","date")))
    stop("variables must contain distinct, valid numeric weather field names (not keys).",call.=FALSE)
  if (!is.character(units) || is.null(names(units)) || length(units)!=length(variables) ||
      anyDuplicated(names(units)) || !setequal(names(units),variables) ||
      anyNA(units) || any(!nzchar(trimws(units))))
    stop("Supply a named unit for every weather variable.",call.=FALSE)
  units <- trimws(units[variables])
  names(units) <- variables
  vals <- lapply(variables,function(v) {
    z <- weather[[v]]
    if (!is.numeric(z)) {
      if (!is.character(z) && !is.factor(z) && !is.logical(z))
        stop("Invalid weather variable type: ",v,call.=FALSE)
      raw <- trimws(as.character(z))
      na <- is.na(raw) | raw %in% c("","NA","N/A","NULL")
      num <- suppressWarnings(as.numeric(raw))
      if (any(is.na(num)&!na))
        stop("Non-numeric weather values in ",v,".",call.=FALSE)
      num[na] <- NA_real_
      z <- num
    }
    if (any(!is.finite(z)&!is.na(z)))
      stop("Non-finite weather values in ",v,".",call.=FALSE)
    z[is.nan(z)] <- NA_real_
    z
  })
  wid <- .pw_wx_ids(weather[[key_name]],"weather",port=is.null(mapping))
  wday <- .pw_wx_dates(weather$date,"weather")
  wk <- .pw_wx_key(wid,wday)
  if (anyDuplicated(wk)) stop("Duplicate weather identifier/date keys.",call.=FALSE)

  if (is.null(mapping)) {
    mid <- pid  # declaration that weather uses canonical PortWatch keys
    map_record <- "canonical PortWatch identifiers (identity mapping)"
  } else {
    if (!is.data.frame(mapping) || anyDuplicated(names(mapping)) ||
        !all(c("portid","weather_id") %in% names(mapping)))
      stop("mapping must contain portid and weather_id columns.",call.=FALSE)
    mport <- .pw_wx_ids(mapping$portid,"mapping portid",port=TRUE)
    mweather <- .pw_wx_ids(mapping$weather_id,"mapping weather_id")
    if (anyDuplicated(mport))
      stop("Each port must map to at most one weather identifier.",call.=FALSE)
    mid <- mweather[match(pid,mport)]
    map_record <- data.frame(portid=mport,weather_id=mweather)
  }

  added <- c("weather_id","weather_mapped","weather_reported",
             "weather_complete",paste0("wx_",variables))
  if (any(added %in% names(x)))
    stop("Weather output columns already exist in x; join to the original daily data.",call.=FALSE)
  hit <- match(.pw_wx_key(mid,pday),wk)
  hit[is.na(mid)] <- NA_integer_
  out <- x
  out$portid <- pid
  out$date <- pday
  out$weather_id <- mid
  out$weather_mapped <- !is.na(mid)
  out$weather_reported <- !is.na(hit)
  complete <- out$weather_reported
  for (j in seq_along(variables)) {
    v <- vals[[j]][hit]
    out[[paste0("wx_",variables[j])]] <- v
    complete <- complete & !is.na(v)
  }
  out$weather_complete <- complete
  rownames(out) <- NULL
  attr(out,"pw_provenance") <- attr(x,"pw_provenance")
  attr(out,"pw_weather_provenance") <- list(
    source=source,input=wx_input,units=units,
    weather_tz=weather_tz,port_tz=port_tz,weather_kind=weather_kind,
    alignment=if (mismatch) "date_label_only" else "matching_day_time_zone",
    mapping=map_record,joined_utc=format(Sys.time(),tz="UTC",usetz=TRUE))
  if (mismatch)
    warning("Weather and activity have different or unverified day boundaries. Joined by calendar label only; not matching time intervals.",call.=FALSE)
  out
}
