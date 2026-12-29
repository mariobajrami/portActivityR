library(portActivityR)
x <- pw_demo()
db <- pw_open(x)
stopifnot(inherits(db,"pw_index"), identical(db,pw_open(db)),
          nrow(pw_find(db,"demo",country="ITA"))==2L,
          nrow(pw_find(db,"Demo Bay",exact=TRUE))==1L,
          identical(pw_select(db),x))
selected <- pw_select(db,c("Demo Bay","Demo Harbour"),"2024-02-01","2024-02-29")
old <- pw_filter(x,c("port90001","port90002"),"2024-02-01","2024-02-29")
stopifnot(identical(selected,old))
p <- pw_panel(db,"Demo Harbour","2024-02-10","2024-02-12",metrics="portcalls")
stopifnot(nrow(p)==3L,identical(p$reported,c(TRUE,FALSE,TRUE)),is.na(p$portcalls[2]))
z <- pw_panel(db,"Demo Bay","2024-02-12","2024-02-12",metrics="import")
stopifnot(z$reported,is.na(z$import))
m <- pw_summarise(db,metrics=c("portcalls","import"),start="2024-02-01",end="2024-02-29")
stopifnot(nrow(m)==6L, sum(m$complete)==3L,
          all(is.na(m$total[!m$complete])))
# Cross-check old and new sums per period and metric on identical inputs.
for(metric in c("portcalls","import","export")) for(period in c("month","week")) {
  a <- pw_summarise(db,start="2024-01-01",end="2024-03-31",metrics=metric,period=period)
  b <- pw_aggregate(x,metric,"2024-01-01","2024-03-31",period=period)
  c <- merge(a,b,by=c("portid","period_start","period_end"))
  stopifnot(nrow(c)==nrow(a),isTRUE(all.equal(c$total.x,c$total.y)),
            identical(c$valid_days.x,c$valid_days.y),
            identical(c$reported_days.x,c$reported_days.y))
}
# Full leap year, boundary, no values.
y <- data.frame(portid="port90001",date=seq(as.Date("2024-01-01"),as.Date("2024-12-31"),by="day"),portcalls=1)
stopifnot(pw_summarise(y,metrics="portcalls",period="year")$total==366)
q <- pw_summarise(db,"Demo Bay",start="2025-01-01",end="2025-01-31",metrics="portcalls")
stopifnot(q$reported_days==0, is.na(q$observed_sum))
# Exact matching; ambiguous label must require a stable ID.
u <- x; u$portname[u$portid=="port90002"] <- "Demo Bay"
u <- pw_open(u)
stopifnot(inherits(try(pw_select(u,"Demo Bay"),silent=TRUE),"try-error"),
          nrow(pw_select(u,"port90001"))==91L)
stopifnot(inherits(try(pw_panel(db,max_rows=1),silent=TRUE),"try-error"),
          inherits(try(pw_summarise(db,max_rows=1),silent=TRUE),"try-error"))
# CSV projection doesn't load omitted columns; explicit date parsing.
f <- tempfile(fileext=".csv")
utils::write.csv(x,f,row.names=FALSE)
slim <- pw_open(f,fields="portcalls")
stopifnot(!"import" %in% names(pw_select(slim)), nrow(pw_select(slim))==nrow(x))
f2 <- tempfile(fileext=".rds"); pw_save(db, f2)
stopifnot(identical(pw_select(pw_open(f2)),x))
unlink(c(f,f2))
f <- tempfile(fileext=".csv")
utils::write.csv(data.frame(portid="port90001",date="01/02/2024",portcalls=0),f,row.names=FALSE)
stopifnot(pw_read(f,date_format="%d/%m/%Y")$date==as.Date("2024-02-01"))
unlink(f)
# Ensure all 22 examples remain runnable. Source in the test environment.
source(pw_examples(),echo=FALSE,print.eval=FALSE)
hist <- x
hist$country <- "Synthetic country"
hist$country[2] <- NA_character_
hist$portname[3] <- "Historical Demo Bay"
h <- pw_find(pw_open(hist))
ref <- unique(pw_validate(hist)[c("portid","portname","iso3","country")])
rownames(ref) <- NULL
stopifnot(identical(h,ref))
comp <- data.frame(portid="port90001",date="2024-02-29",year=2024L,month=2L,day=29L,portcalls=1L)
stopifnot(nrow(pw_validate(comp))==1L)
comp$day <- 28L
stopifnot(inherits(try(pw_validate(comp),silent=TRUE),"try-error"))
