library(portActivityR)
# Entirely synthetic data. No provider data or live network requests in tests.
dates <- seq(as.Date("2024-02-01"),as.Date("2024-02-29"),by="day")
x <- data.frame(portid=rep("port90001",29),date=dates,portcalls=c(0,rep(2,28)))
v <- pw_validate(x)
stopifnot(nrow(v)==29, v$portcalls[1]==0,
          pw_coverage(v,"2024-02-01","2024-02-29",metric="portcalls")$complete,
          pw_aggregate(v,"portcalls","2024-02-01","2024-02-29")$total==56)
bad <- v[-2,]
missing <- pw_coverage(bad,"2024-02-01","2024-02-29", c("port90001","port90002"),"portcalls")
stopifnot(identical(missing$reported_days,c(28L,0L)), !any(missing$complete))
a <- pw_aggregate(bad,"portcalls","2024-02-01","2024-02-29")
stopifnot(is.na(a$total), a$observed_sum==54)
v$portcalls[2] <- NA
cv <- pw_coverage(v,"2024-02-01","2024-02-29",metric="portcalls")
stopifnot(cv$missing_days==0,cv$missing_value_days==1,cv$valid_days==28)
a <- pw_aggregate(v,"portcalls","2024-02-01","2024-02-29")
stopifnot(is.na(a$total),a$observed_sum==54)
# Partial month and empty selection must not turn into zero.
stopifnot(is.na(pw_aggregate(x,"portcalls","2024-02-01","2024-02-03")$total))
z <- pw_filter(v,ids="port90002")
stopifnot(nrow(z)==0, pw_coverage(z,"2024-02-01","2024-02-29","port90002","portcalls")$coverage==0,
          is.na(pw_aggregate(z,"portcalls","2024-02-01","2024-02-29","port90002")$observed_sum))
week <- data.frame(portid="port90001",date=seq(as.Date("2024-01-29"),as.Date("2024-02-04"),by="day"),portcalls=1)
stopifnot(pw_aggregate(week,"portcalls","2024-01-29","2024-02-04",period="week")$total==7)
stopifnot(inherits(try(pw_validate(rbind(x,x[1,])),silent=TRUE),"try-error"))
wrong <- x; wrong$portcalls[1] <- -1
stopifnot(inherits(try(pw_validate(wrong),silent=TRUE),"try-error"))
wrong <- x; wrong$date[1] <- NA
stopifnot(inherits(try(pw_validate(wrong),silent=TRUE),"try-error"))
wrong <- x; wrong$portcalls[1] <- 1.5
stopifnot(inherits(try(pw_validate(wrong),silent=TRUE),"try-error"))
# Invalid request rejects without internet.
stopifnot(inherits(try(pw_fetch("port1","2024-01-01","2024-03-01"),silent=TRUE),"try-error"),
          inherits(try(pw_fetch("chokepoint1","2024-01-01","2024-01-02"),silent=TRUE),"try-error"),
          inherits(try(pw_ports("ITA'"),silent=TRUE),"try-error"))
f <- tempfile(fileext=".csv")
utils::write.csv(x,f,row.names=FALSE)
r <- pw_read(f)
stopifnot(identical(r$portcalls,vapply(x$portcalls,as.integer,integer(1))) ||
          all(r$portcalls==x$portcalls), !is.null(attr(r,"pw_provenance")$md5))
s <- tempfile(fileext=".rds")
pw_save(r,s)
stopifnot(identical(r,pw_load(s)), inherits(try(pw_save(r,s),silent=TRUE),"try-error"))
unlink(c(f,s))
# Mock network response decoder: daily dates, nulls, and malformed fields.
parse <- getFromNamespace(".pw_rows","portActivityR")
mock <- jsonlite::fromJSON('{"features":[{"attributes":{"date":"2024-02-01","portid":"port90001","portcalls":0}},{"attributes":{"date":"2024-02-02","portid":"port90001","portcalls":null}}]}',simplifyVector=FALSE)
m <- pw_validate(parse(mock,c("date","portid","portcalls")))
stopifnot(m$portcalls[1]==0,is.na(m$portcalls[2]))
stopifnot(inherits(try(parse(mock,c("date","portid","bad")),silent=TRUE),"try-error"))
