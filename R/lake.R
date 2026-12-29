# Optional out-of-core archive. One immutable Parquet file, checked manifest.
.pw_lake_require <- function() {
  if (!requireNamespace("DBI",quietly=TRUE) || !requireNamespace("duckdb",quietly=TRUE) ||
      utils::packageVersion("duckdb") < "2.0.1")
    stop("Install DBI and duckdb (>= 2.0.1) to use the optional archive.",call.=FALSE)
}
.pw_size <- function(x) {
  if (!is.character(x)||length(x)!=1L||is.na(x)||
      !grepl("^[0-9]+(\\.[0-9]+)?[[:space:]]*(MB|GB|MiB|GiB)$",x,ignore.case=TRUE) ||
      as.numeric(sub("[[:space:]]*[A-Za-z]+$","",x))<=0)
    stop("Use a positive size such as '512MB' or '2GB'.", call.=FALSE)
  x
}
.pw_lake_conn <- function(memory_limit,threads,dbdir=":memory:",spill=tempdir(),temp_limit="2GB") {
  .pw_lake_require()
  memory_limit <- .pw_size(memory_limit); temp_limit <- .pw_size(temp_limit)
  if (!is.numeric(threads)||length(threads)!=1L||is.na(threads)||
      !is.finite(threads)||threads!=floor(threads)||threads<1L||threads>2L)
    stop("threads must be 1 or 2.", call.=FALSE)
  DBI::dbConnect(duckdb::duckdb(config=list(threads=as.character(threads),
      memory_limit=memory_limit,temp_directory=spill,
      max_temp_directory_size=temp_limit,preserve_insertion_order="false"),shared_home=FALSE),
      dbdir=dbdir)
}
.pw_lake_close_conn <- function(con) {
  if (DBI::dbIsValid(con)) DBI::dbDisconnect(con,shutdown=TRUE)
  invisible(NULL)
}
.pw_quote <- function(con,x) as.character(DBI::dbQuoteString(con,x))
.pw_ident <- function(con,x) as.character(DBI::dbQuoteIdentifier(con,x))
.pw_csv_source <- function(con,source,fields=NULL) {
  # Only an explicit local file. All columns initially parsed as text, so
  # unknown markers cannot silently become numeric NA.
  path <- normalizePath(source,mustWork=TRUE,winslash="/")
  raw <- paste0("read_csv(",.pw_quote(con,path),
    ", header=true, all_varchar=true, auto_detect=true, ignore_errors=false)")
  h <- utils::read.csv(path,nrows=0L,check.names=FALSE,fileEncoding="UTF-8-BOM")
  header <- gsub("[^a-z0-9_]","_",tolower(trimws(names(h))))
  if(anyDuplicated(header))stop("Duplicate CSV names after normalization.",call.=FALSE)
  info <- DBI::dbGetQuery(con,paste0("DESCRIBE SELECT * FROM ",raw))
  old <- info$column_name
  nms <- gsub("[^a-z0-9_]","_",tolower(trimws(old)))
  if (anyDuplicated(nms)||!identical(header,nms)) stop("CSV header and engine schema disagree.",call.=FALSE)
  if (!"portid"%in%nms) stop("Missing portid field.",call.=FALSE)
  if (!"date"%in%nms && !all(c("year","month","day")%in%nms))
    stop("Missing date and year/month/day fields.",call.=FALSE)
  if (!is.null(fields) && (!is.character(fields)||!length(fields)||anyNA(fields)||
      !all(tolower(fields)%in%nms))) stop("Requested field missing in CSV.",call.=FALSE)
  # This is intentionally a projection for large wide CSVs.
  keep <- if (is.null(fields)) nms else nms[nms%in%unique(c("date","portid","portname","country","iso3",
                                      "year","month","day","reported",tolower(fields)))]
  col <- function(k) .pw_ident(con,old[match(k,nms)])
  text <- function(k) paste0("trim(",col(k),")")
  missing <- function(k) paste0("(",col(k)," IS NULL OR ",text(k)," IN ('','NA','N/A','NULL'))")
  numeric_expr <- function(k) paste0("CASE WHEN ",missing(k)," THEN NULL ELSE TRY_CAST(",text(k)," AS DOUBLE) END")
  date_expr <- if ("date"%in%nms) {
    t <- text("date")
    paste0("CASE WHEN regexp_full_match(",t,", '[0-9]{4}-[0-9]{2}-[0-9]{2}([ T].*)?') ",
       "THEN TRY_CAST(substr(",t,",1,10) AS DATE) ",
       "WHEN regexp_full_match(",t,", '[0-9]{12,15}') THEN ",
       "CAST(to_timestamp(TRY_CAST(",t," AS DOUBLE)/1000) AT TIME ZONE 'UTC' AS DATE) ",
       "ELSE NULL END")
  } else {
    # Date components must be exact integers; date checks below reject
    # fractions or mismatches even if a cast rounds them.
    paste0("TRY_CAST(concat(lpad(CAST(TRY_CAST(",text("year")," AS INTEGER) AS VARCHAR),4,'0'), '-', ",
      "lpad(CAST(TRY_CAST(",text("month")," AS INTEGER) AS VARCHAR),2,'0'), '-', ",
      "lpad(CAST(TRY_CAST(",text("day")," AS INTEGER) AS VARCHAR),2,'0')) AS DATE)")
  }
  pid <- paste0("lower(",text("portid"),")")
  metric_names <- intersect(keep,tolower(c(.pw_ports_fields[9:29],.pw_choke_fields[7:20])))
  invalid <- c(paste0("(",date_expr,") IS NULL"),
               paste0(pid," IS NULL OR NOT regexp_full_match(",pid,", '(port|chokepoint)[0-9]+')"))
  if (all(c("year","month","day")%in%nms)) {
    invalid <- c(invalid,vapply(c("year","month","day"),function(k)
       paste0("(",numeric_expr(k)," IS NULL OR ",numeric_expr(k)," <> ",k,"(",date_expr,"))"),character(1)))
  }
  for(k in metric_names) {
    num <- numeric_expr(k)
    invalid <- c(invalid,paste0("(NOT ",missing(k)," AND ((",num,") IS NULL OR NOT isfinite(",num,
                                ") OR (",num,") < 0",
                                if(grepl("^(portcalls|n_)",k))paste0(" OR (",num,") <> floor(",num,")")else"",
                                "))"))
  }
  if("reported"%in%keep) {
    flag <- paste0("TRY_CAST(",text("reported")," AS BOOLEAN)")
    invalid <- c(invalid,paste0(flag," IS NULL"))
    for(k in metric_names)invalid<-c(invalid,paste0("(NOT ",flag," AND NOT ",missing(k),")"))
  }
  if (!"date"%in%keep) keep <- c("date",keep)
  exprs <- vapply(keep,function(k) {
    expr <- if(k=="date") date_expr else if(k=="portid") pid else if(k%in%metric_names) numeric_expr(k)
      else if(k=="reported") paste0("TRY_CAST(",text(k)," AS BOOLEAN)")
      else if(k%in%c("year","month","day")&&all(c("year","month","day")%in%nms))
        paste0("CAST(",numeric_expr(k)," AS INTEGER)") else
        paste0("CASE WHEN ",missing(k)," THEN NULL ELSE ",col(k)," END")
    paste(expr,"AS",.pw_ident(con,k))
  },character(1))
  sql <- paste0("CREATE TABLE pw_stage AS SELECT ",paste(exprs,collapse=","),
                ", CASE WHEN ",paste(paste0("(",invalid,")"),collapse=" OR "),
                " THEN TRUE ELSE FALSE END AS __pw_invalid FROM ",raw)
  DBI::dbExecute(con,sql)
  bad <- DBI::dbGetQuery(con,"SELECT 1 FROM pw_stage WHERE __pw_invalid LIMIT 1")
  if(nrow(bad)) stop("CSV has invalid date, identifier, or activity values. Audit the source with pw_read().",call.=FALSE)
  DBI::dbExecute(con,"ALTER TABLE pw_stage DROP COLUMN __pw_invalid")
  list(columns=keep,provenance=list(source=.pw_source,terms=.pw_terms,kind="local CSV; origin asserted by user",
                                   file=basename(path),fields=fields,md5=unname(tools::md5sum(path)),
                                   imported_utc=format(Sys.time(),tz="UTC",usetz=TRUE)))
}

pw_lake_build <- function(source,path,fields=NULL,memory_limit="512MB",threads=2L,temp_limit="2GB") {
  .pw_lake_require()
  if(!is.character(path)||length(path)!=1L||is.na(path)||!nzchar(path)||file.exists(path)||
     !dir.exists(dirname(path))) stop("Supply a new archive directory in an existing parent directory.",call.=FALSE)
  work <- tempfile(pattern=".portActivityR-",tmpdir=dirname(path))
  if(!dir.create(work))stop("Cannot create archive staging directory.",call.=FALSE)
  # The only cleanup is our newly created staging directory.
  on.exit(unlink(work,recursive=TRUE,force=TRUE),add=TRUE)
  ready <- file.path(work,"ready"); spill <- file.path(work,"spill")
  dir.create(ready); dir.create(spill)
  con <- .pw_lake_conn(memory_limit,threads,file.path(work,"staging.duckdb"),spill,temp_limit)
  on.exit(.pw_lake_close_conn(con),add=TRUE,after=FALSE)
  if(is.character(source)&&length(source)==1L&&!is.na(source)&&!grepl("\\.rds$",source,ignore.case=TRUE)) {
    if(!file.exists(source)||dir.exists(source))stop("Source must be a local CSV file.",call.=FALSE)
    meta <- .pw_csv_source(con,source,fields)
  } else {
    if(!is.null(fields))stop("fields is supported for CSV source projection only.",call.=FALSE)
    x <- if(inherits(source,"pw_index"))source$data else if(is.character(source))pw_load(source)else pw_validate(source)
    if(!nrow(x))stop("Cannot build an empty archive.",call.=FALSE)
    DBI::dbWriteTable(con,"pw_stage",x)
    meta <- list(columns=names(x),provenance=attr(x,"pw_provenance"),weather_provenance=attr(x,"pw_weather_provenance"))
  }
  # Check key uniqueness at the engine. A duplicate never enters Parquet.
  if(nrow(DBI::dbGetQuery(con,"SELECT portid,date FROM pw_stage GROUP BY portid,date HAVING count(*)>1 LIMIT 1")))
    stop("Duplicate portid/date keys in archive source.",call.=FALSE)
  stat <- DBI::dbGetQuery(con,"SELECT count(*)::DOUBLE AS n, min(date) AS start, max(date) AS end FROM pw_stage")
  if(stat$n[[1]]==0) stop("Cannot build an empty archive.",call.=FALSE)
  catcols <- intersect(c("portid","portname","iso3","country"),meta$columns)
  catalogue <- DBI::dbGetQuery(con,paste0("SELECT DISTINCT ",paste(.pw_ident(con,catcols),collapse=","),
                                        " FROM pw_stage ORDER BY portid"))
  file <- file.path(ready,"activity.parquet")
  DBI::dbExecute(con,paste0("COPY (SELECT * FROM pw_stage ORDER BY portid,date) TO ",
          .pw_quote(con,file.path(normalizePath(ready,winslash="/",mustWork=TRUE),"activity.parquet")),
          " (FORMAT PARQUET, COMPRESSION ZSTD)"))
  manifest <- list(format="portActivityR-lake/1",file="activity.parquet",rows=stat$n[[1]],
                   start=as.Date(stat$start[[1]]),end=as.Date(stat$end[[1]]),
                   fields=meta$columns,catalogue=catalogue,provenance=meta$provenance,weather_provenance=meta$weather_provenance,
                   md5=unname(tools::md5sum(file)),bytes=unname(file.info(file)$size),
                   built_utc=format(Sys.time(),tz="UTC",usetz=TRUE))
  saveRDS(manifest,file.path(ready,"manifest.rds"))
  .pw_lake_close_conn(con)
  if(file.exists(path)||!file.rename(ready,path))stop("Cannot finalize archive; no overwrite.",call.=FALSE)
  invisible(path)
}

pw_lake_open <- function(path,memory_limit="512MB",threads=2L,temp_limit="2GB",verify=TRUE) {
  .pw_lake_require()
  if(!is.logical(verify)||length(verify)!=1L||is.na(verify))stop("verify must be TRUE or FALSE.",call.=FALSE)
  if(!is.character(path)||length(path)!=1L||is.na(path)||!dir.exists(path))stop("Supply a local archive directory.",call.=FALSE)
  path <- normalizePath(path,mustWork=TRUE,winslash="/")
  m <- readRDS(file.path(path,"manifest.rds"))
  if(!is.list(m)||!identical(m$format,"portActivityR-lake/1")||!identical(m$file,"activity.parquet")||
     !all(c("portid","date")%in%m$fields)||!is.data.frame(m$catalogue)||
     !all(c("portid")%in%names(m$catalogue)))
    stop("Invalid local archive manifest.",call.=FALSE)
  file <- file.path(path,m$file)
  if(!file.exists(file)||is.na(file.info(file)$size)||file.info(file)$size!=m$bytes)
    stop("Parquet file missing or size differs from manifest.",call.=FALSE)
  if(verify&&!identical(unname(tools::md5sum(file)),m$md5))stop("Parquet checksum mismatch.",call.=FALSE)
  con <- .pw_lake_conn(memory_limit,threads,temp_limit=temp_limit)
  ok <- FALSE
  on.exit(if(!ok).pw_lake_close_conn(con),add=TRUE)
  # View reads only user-selected local Parquet file; later queries use
  # explicit predicates and never allow arbitrary external SQL.
  DBI::dbExecute(con,paste0("CREATE VIEW pw_archive AS SELECT * FROM read_parquet(",.pw_quote(con,file),")"))
  if(!identical(DBI::dbListFields(con,"pw_archive"),m$fields))
    stop("Archive schema differs from manifest.",call.=FALSE)
  lake <- new.env(parent=emptyenv())
  lake$con <- con;lake$manifest <- m;lake$fields <- m$fields;lake$catalogue <- m$catalogue
  lake$start <- m$start;lake$end <- m$end
  class(lake)<-"pw_lake"
  lockEnvironment(lake,bindings=TRUE)
  reg.finalizer(lake,function(e)try(.pw_lake_close_conn(e$con),silent=TRUE),onexit=TRUE)
  ok <- TRUE
  lake
}
.pw_lake_assert <- function(x) {
  if(!inherits(x,"pw_lake")||!DBI::dbIsValid(x$con))stop("Open archive with pw_lake_open() first.",call.=FALSE)
  invisible(x)
}
pw_lake_close <- function(x) {if(!inherits(x,"pw_lake"))stop("Expected a pw_lake archive.",call.=FALSE);.pw_lake_close_conn(x$con)}
print.pw_lake <- function(x,...) {
  .pw_lake_assert(x)
  cat("portActivityR local Parquet archive\n",format(x$manifest$rows,big.mark=",")," daily rows; ",
      length(unique(x$catalogue$portid))," identifiers\n",sep="")
  cat("Dates:",format(x$start),"to",format(x$end),"\n")
  cat("Use pw_find(), pw_select(), pw_summarise(); close with pw_lake_close().\n")
  invisible(x)
}
.pw_lake_where <- function(x,ids,d) {
  if(!length(ids))return("FALSE")
  paste0("portid IN (",paste(.pw_quote(x$con,ids),collapse=","),") AND date >= DATE ",
         .pw_quote(x$con,as.character(d[1]))," AND date <= DATE ",.pw_quote(x$con,as.character(d[2])))
}
pw_lake_select <- function(db,ports=NULL,start=NULL,end=NULL,country=NULL,fields=NULL,max_rows=1000000L) {
  .pw_lake_assert(db)
  d <- .pw_range(if(is.null(start))db$start else start,if(is.null(end))db$end else end)
  ids <- .pw_resolve(db,ports,country)
  .pw_grid_limit(1,max_rows)
  if(max_rows>.Machine$integer.max-1)stop("max_rows is too large.",call.=FALSE)
  cols <- if(is.null(fields))db$fields else {
    if(!is.character(fields)||anyNA(fields)||!all(tolower(fields)%in%db$fields))
       stop("Unknown field in local archive.",call.=FALSE)
    unique(c("date","portid",intersect("reported",db$fields),tolower(fields)))
  }
  q <- paste0("SELECT ",paste(.pw_ident(db$con,cols),collapse=","),
              " FROM pw_archive WHERE ",.pw_lake_where(db,ids,d),
              " ORDER BY portid,date LIMIT ",format(max_rows+1,scientific=FALSE))
  out <- DBI::dbGetQuery(db$con,q)
  if(nrow(out)>max_rows)stop("Selection exceeds max_rows; narrow the query or summarise on disk.",call.=FALSE)
  # Preserve selection order as in pw_select() (and date within IDs).
  if(nrow(out))out<-out[order(match(out$portid,ids),out$date),,drop=FALSE]
  rownames(out)<-NULL
  attr(out,"pw_provenance")<-db$manifest$provenance
  attr(out,"pw_weather_provenance")<-db$manifest$weather_provenance
  out
}
pw_lake_summarise <- function(db,ports=NULL,start=NULL,end=NULL,country=NULL,metrics=NULL,
                              period=c("month","week","year"),max_rows=1000000L) {
  .pw_lake_assert(db);period<-match.arg(period)
  d <- .pw_range(if(is.null(start))db$start else start,if(is.null(end))db$end else end)
  ids <- .pw_resolve(db,ports,country)
  allowed <- intersect(db$fields,tolower(c(.pw_ports_fields[9:29],.pw_choke_fields[7:20])))
  if(is.null(metrics))metrics<-allowed
  if(!is.character(metrics)||!length(metrics)||anyNA(metrics)||!all(tolower(metrics)%in%allowed))
    stop("Select documented numeric activity metric names.",call.=FALSE)
  metrics<-unique(tolower(metrics))
  start_fun<-switch(period,month=.pw_month,week=.pw_week,year=function(z)as.Date(format(z,"%Y-01-01")))
  by<-switch(period,month="month",week="week",year="year")
  periods<-seq(start_fun(d[1]),start_fun(d[2]),by=by)
  ends<-seq(periods[1],by=by,length.out=length(periods)+1L)[-1L]-1L
  .pw_grid_limit(as.double(length(ids))*length(periods)*length(metrics),max_rows)
  base<-data.frame(portid=rep(ids,each=length(periods)),period_start=rep(periods,length(ids)),
                   period_end=rep(ends,length(ids)))
  n<-nrow(base);base$expected_days<-as.integer(base$period_end-base$period_start)+1L
  reported_sql <- if("reported"%in%db$fields) "count(*) FILTER (WHERE reported)::INTEGER" else "count(*)::INTEGER"
  mcols<-vapply(seq_along(metrics),function(k){
    met<-.pw_ident(db$con,metrics[k])
    paste0("count(",met,")::INTEGER AS n",k,", sum(",met,")::DOUBLE AS s",k)
  },character(1))
  q<-paste0("SELECT portid, CAST(date_trunc('",period,"',date) AS DATE) AS period_start, ",
    reported_sql," AS reported_days,",paste(mcols,collapse=",")," FROM pw_archive WHERE ",
    .pw_lake_where(db,ids,d)," GROUP BY portid,period_start")
  got<-DBI::dbGetQuery(db$con,q)
  pos<-(match(got$portid,ids)-1L)*length(periods)+match(got$period_start,periods)
  base$reported_days<-integer(n);base$reported_days[pos]<-got$reported_days
  outputs<-lapply(seq_along(metrics),function(k) {
    valid<-integer(n);valid[pos]<-got[[paste0("n",k)]]
    s<-rep(NA_real_,n);s[pos]<-got[[paste0("s",k)]]
    complete<-base$period_start>=d[1]&base$period_end<=d[2]&valid==base$expected_days
    data.frame(base,metric=rep(metrics[k],n),valid_days=valid,missing_days=base$expected_days-base$reported_days,
      missing_value_days=base$reported_days-valid,observed_sum=s,complete=complete,
      total=ifelse(complete,s,NA_real_),coverage=valid/base$expected_days)
  })
  out<-do.call(rbind,outputs);rownames(out)<-NULL
  attr(out,"pw_provenance")<-db$manifest$provenance
  attr(out,"pw_weather_provenance")<-db$manifest$weather_provenance
  out
}
