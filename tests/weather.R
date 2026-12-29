library(portActivityR)
db <- pw_open(pw_demo())
x <- pw_panel(db,c("Demo Bay","Demo Harbour"),"2024-02-10","2024-02-12",
              metrics="portcalls")
w <- data.frame(weather_id=c("station001","station001","other"),
                date=c("2024-02-10","2024-02-12","2024-02-11"),
                wind_ms=c(0,12,5),wave_m=c(1,NA,2))
# Direct mapping explicitly shares one weather station with two ports.
m <- data.frame(portid=c("port90001","port90002"),
                weather_id=c("station001","station001"))
u <- c(wind_ms="m/s",wave_m="m")
join <- function(x=x0,weather=w,mapping=m,...) {
  pw_weather(x,weather,c("wind_ms","wave_m"),u,"synthetic weather",
             weather_tz="UTC",port_tz="UTC",mapping=mapping,...)
}
x0 <- x
z <- join()
stopifnot(nrow(z)==nrow(x),identical(z$portid,x$portid),identical(z$date,x$date),
          identical(z$reported,x$reported),all(z$weather_mapped),
          identical(z$weather_reported,c(TRUE,FALSE,TRUE,TRUE,FALSE,TRUE)),
          identical(z$wx_wind_ms,c(0,NA,12,0,NA,12)),
          identical(z$weather_complete,c(TRUE,FALSE,FALSE,TRUE,FALSE,FALSE)),
          !z$reported[5],is.na(z$wx_wind_ms[5]),
          identical(attr(z,"pw_provenance"),attr(x,"pw_provenance")),
          identical(attr(z,"pw_weather_provenance")$units,u))
# Missing mapping keeps every activity row and marks it as unmapped.
q <- join(mapping=m[1L,,drop=FALSE])
stopifnot(nrow(q)==6L,all(!q$weather_mapped[4:6]),all(is.na(q$wx_wind_ms[4:6])))
# Fit same daily keys directly, including case normalization.
d <- data.frame(portid="PORT90001",date="2024-02-10",wind_ms=0,wave_m=1)
q <- join(weather=d,mapping=NULL)
stopifnot(q$weather_reported[1],q$wx_wind_ms[1]==0,
          !any(q$weather_reported[-1]))
# An authorized CSV preserves weather identifier leading zeros and checksum.
f <- tempfile(fileext=".csv")
v <- w[1:2,];v$weather_id <- "0001"
utils::write.csv(v,f,row.names=FALSE)
fm <- m;fm$weather_id <- "0001"
q <- join(weather=f,mapping=fm)
stopifnot(q$weather_reported[1],q$weather_id[1]=="0001",
          identical(attr(q,"pw_weather_provenance")$input$md5,
                    unname(tools::md5sum(f))))
unlink(f)
# Port and weather duplicates, bad dates, invalid values, unknown units,
# output collision and mapping duplicates fail instead of guessing.
invalid <- function(expr) stopifnot(inherits(try(force(expr),silent=TRUE),"try-error"))
invalid(join(weather=rbind(w,w[1,])))
bad <- w;bad$date[1] <- "2024-02-30";invalid(join(weather=bad))
bad <- w;bad$date[1] <- "2024-02-10T00:00:00Z";invalid(join(weather=bad))
bad <- w;bad$wind_ms[1] <- Inf;invalid(join(weather=bad))
bad <- w;bad$wind_ms[1] <- "invalid";invalid(join(weather=bad))
invalid(join(x=rbind(x0,x0[1,])))
invalid(join(x=z))
invalid(join(mapping=rbind(m,m[1,])))
invalid(pw_weather(x,w,c("wind_ms","wave_m"),c(wind_ms="m/s"),
                   "synthetic",weather_tz="UTC",port_tz="UTC",mapping=m))
invalid(pw_weather(x,w,"wind_ms",c(wind_ms="m/s"),"synthetic",
                   weather_tz="Europe/Rome",port_tz="UTC",mapping=m))
got_warning <- FALSE
q <- withCallingHandlers(pw_weather(x,w,"wind_ms",c(wind_ms="m/s"),
                    "synthetic",weather_tz="Europe/Rome",port_tz="UTC",mapping=m,
                    alignment="date_label"), warning=function(w) {
  got_warning <<- TRUE;invokeRestart("muffleWarning")
})
stopifnot(got_warning,attr(q,"pw_weather_provenance")$alignment=="date_label_only")
# The existing snapshot path preserves the joined data and weather metadata.
f <- tempfile(fileext=".rds")
pw_save(z,f)
r <- pw_load(f)
stopifnot(identical(r$wx_wind_ms,z$wx_wind_ms),
          identical(attr(r,"pw_weather_provenance"),attr(z,"pw_weather_provenance")))
unlink(f)
invalid(pw_weather(x,w,"wind_ms",c(wind_ms="m/s"),"synthetic",weather_tz="UTC",mapping=m))
invalid(pw_weather(x,w,"wind_ms",c(wind_ms="m/s"),"synthetic",weather_tz="local_solar",port_tz="local_solar",mapping=m))
# UTC/civil midnight differs and cannot be fixed by matching labels.
t <- as.POSIXct("2024-06-30 22:30:00",tz="UTC")
stopifnot(as.Date(t,tz="UTC")==as.Date("2024-06-30"),as.Date(t,tz="Europe/Rome")==as.Date("2024-07-01"))
