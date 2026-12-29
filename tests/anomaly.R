library(portActivityR)
dates <- seq(as.Date("2024-01-01"),by="day",length.out=15)
x <- data.frame(portid="port90001",date=dates,
                portcalls=c(rep(10,5),0,10,10,10,10,25,10,NA,10,10))
attr(x,"pw_provenance") <- list(kind="synthetic anomaly test")
a <- pw_anomalies(x,window=5)
stopifnot(nrow(a)==15L, all(is.na(a$anomaly[1:5])),
          all(a$status[1:5]=="insufficient_history"),
          a$baseline_median[6]==10, a$lower[6]==10, a$upper[6]==10,
          a$actual[6]==0, identical(a$anomaly[6],TRUE),
          a$status[6]=="below_band", a$zero_band[6],
          a$baseline_valid_days[6]==5, a$baseline_complete[6],
          a$baseline_start[6]==dates[1],a$baseline_end[6]==dates[5],
          a$pct_difference[6]== -100,
          a$status[11]=="above_band", a$status[13]=="missing_value",
          a$status[14]=="insufficient_history",
          identical(attr(a,"pw_provenance"),attr(x,"pw_provenance")))

# Output slicing includes all available lookback prior to requested start.
b <- pw_anomalies(x,start=dates[6],end=dates[11],window=5)
ref <- a[6:11,]; rownames(ref) <- NULL
stopifnot(identical(b,ref))

# A missing calendar row is not zero, and impacts each subsequent
# window containing it. Relaxed coverage is explicitly reported.
y <- x[-2,]
m <- pw_anomalies(y,window=5)
stopifnot(!m$reported[2],m$status[2]=="unreported",
          is.na(m$actual[2]),m$baseline_valid_days[6]==4L,
          m$baseline_reported_days[6]==4L, is.na(m$anomaly[6]))
r <- pw_anomalies(y,window=5,min_valid=4)
stopifnot(r$anomaly[6],r$baseline_coverage[6]==0.8,
          !r$baseline_complete[6],r$status[6]=="below_band")
# Reported row with missing metric differs from an absent calendar row.
r2 <- pw_anomalies(x,window=5,min_valid=4)
stopifnot(r2$baseline_reported_days[14]==5,
          r2$baseline_valid_days[14]==4)

# Changing current and subsequent data must not change its own baseline.
future <- x
future$portcalls[6:15] <- 99
z <- pw_anomalies(future,window=5)
stopifnot(identical(a[1:5,],z[1:5,]),
          a$baseline_median[6]==z$baseline_median[6],
          a$lower[6]==z$lower[6],a$upper[6]==z$upper[6],
          z$status[6]=="above_band")
# All-zero baseline, equality, and an unusual positive value.
zero <- x
zero$portcalls <- c(rep(0,5),0,1,rep(0,8))
w <- pw_anomalies(zero,window=5)
stopifnot(w$baseline_median[6]==0, w$zero_band[6],
          identical(w$anomaly[6],FALSE),is.na(w$pct_difference[6]),
          w$anomaly[7],w$status[7]=="above_band",is.na(w$pct_difference[7]))
# Two ports must never share a baseline.
q <- rbind(x,transform(x,portid="port90002",portcalls=100+portcalls))
multi <- pw_anomalies(q,window=5)
stopifnot(multi$baseline_median[multi$portid=="port90002" &
                                    multi$date==dates[6]]==110)
# Unknown ISO3 is an empty result, not invented data.
none <- pw_anomalies(pw_demo(),country="ZZZ",window=5)
stopifnot(nrow(none)==0L,inherits(none$date,"Date"))
stopifnot(inherits(try(pw_anomalies(x,window=1),silent=TRUE),"try-error"),
          inherits(try(pw_anomalies(x,window=5,min_valid=6),silent=TRUE),"try-error"),
          inherits(try(pw_anomalies(x,window=5,probs=c(0.6,0.9)),silent=TRUE),"try-error"),
          inherits(try(pw_anomalies(x,window=5,max_rows=19),silent=TRUE),"try-error"))

# Densified panel input preserves source-row reporting flags.
dense <- pw_panel(pw_open(y),metrics="portcalls")
dense_result <- pw_anomalies(dense,window=5)
stopifnot(identical(dense_result$reported,m$reported),
          identical(dense_result$baseline_reported_days,m$baseline_reported_days),
          identical(dense_result$status,m$status))
contradictory <- dense
contradictory$portcalls[!contradictory$reported] <- 0
stopifnot(inherits(try(pw_anomalies(contradictory,window=5),silent=TRUE),"try-error"))
